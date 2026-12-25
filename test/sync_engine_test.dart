import 'dart:convert';

import 'package:caisse_stock_express/core/constants/app_constants.dart';
import 'package:caisse_stock_express/core/network/sync_backend.dart';
import 'package:caisse_stock_express/core/utils/date_ranges.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

class FakeSyncBackend implements SyncBackend {
  bool failRetryable = false;
  bool failPermanent = false;
  bool conflictNext = false;
  Map<String, dynamic>? conflictRecord;

  int pushCalls = 0;
  final List<
      ({
        String entityType,
        String entityId,
        String operation,
        Map<String, dynamic> payload,
        String? shopId,
      })> pushes = [];
  final List<({String entityType, String? shopId, DateTime since})> pulls = [];
  final Map<String, List<Map<String, dynamic>>> remote = {};

  @override
  Future<PushOutcome> pushRecord({
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
    String? shopId,
  }) async {
    pushCalls++;
    if (failRetryable) {
      throw const SyncBackendException('Connexion au serveur impossible.', retryable: true);
    }
    if (failPermanent) {
      throw const SyncBackendException(
        'Accès refusé par les règles de sécurité du serveur (RLS).',
        retryable: false,
      );
    }
    if (conflictNext) {
      conflictNext = false;
      return PushConflict(conflictRecord!);
    }
    pushes.add((
      entityType: entityType,
      entityId: entityId,
      operation: operation,
      payload: Map<String, dynamic>.from(payload),
      shopId: shopId,
    ));
    return PushApplied(payload);
  }

  @override
  Future<List<Map<String, dynamic>>> pullChanges({
    required String entityType,
    String? shopId,
    required DateTime since,
    int limit = 500,
  }) async {
    pulls.add((entityType: entityType, shopId: shopId, since: since));
    final rows = remote[entityType] ?? const <Map<String, dynamic>>[];
    return rows.where((row) {
      if (shopId != null && row['shop_id'] != shopId) return false;
      final updated = DateTime.tryParse(row['updated_at'] as String? ?? '');
      return updated != null && updated.isAfter(since);
    }).map((row) => Map<String, dynamic>.from(row)).toList();
  }
}

Future<void> _clearQueue(TestEnv env) async {
  await env.db.customStatement('DELETE FROM sync_queue');
}

Future<Map<String, dynamic>> _productJson(
  TestEnv env,
  dynamic product, {
  String? name,
  int? salePrice,
  required String updatedAt,
}) async {
  final json = Map<String, dynamic>.from(product.toJson() as Map);
  if (name != null) json['name'] = name;
  if (salePrice != null) json['sale_price'] = salePrice;
  json['updated_at'] = updatedAt;
  return json;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Moteur de synchronisation offline-first', () {
    late FakeSyncBackend backend;
    late DateTime now;

    Future<TestEnv> buildEnv({bool online = true}) async {
      backend = FakeSyncBackend();
      now = DateTime.utc(2026, 5, 1, 10, 0, 0);
      return createTestEnv(
        enqueuerEnabled: true,
        backend: backend,
        online: online,
        clock: () => now,
      );
    }

    test('les écritures locales alimentent l’outbox puis sont poussées', () async {
      final env = await buildEnv();
      addTearDown(env.dispose);
      final seeded = await seedAccountAndShop(env.services);
      await _clearQueue(env);

      final product = await env.services.products.createProduct(
        shopId: seeded.shop.id,
        name: 'Savon',
        purchasePrice: 600,
        salePrice: 1000,
        initialStock: 10,
        alertThreshold: 3,
      );

      final queued = await readQueue(env.db);
      expect(queued, hasLength(2), reason: 'Produit + mouvement de stock initial.');
      expect(queued.every((q) => q.status == 'pending'), isTrue);
      expect(queued.map((q) => q.entityType), containsAll(['product', 'stock_movement']));
      expect(queued.every((q) => q.payload.isNotEmpty), isTrue);

      final result = await env.services.sync.syncNow();
      expect(result.pushed, 2);
      expect(result.errors, 0);
      expect(result.conflicts, 0);
      expect(result.interrupted, isFalse);
      expect(backend.pushes, hasLength(2));
      expect(backend.pushes.first.payload['name'], 'Savon');
      expect(backend.pushes.first.payload['sale_price'], 1000);

      final after = await readQueue(env.db);
      expect(after.every((q) => q.status == 'synced'), isTrue);

      final status = env.services.sync.currentStatus;
      expect(status.backendConfigured, isTrue);
      expect(status.online, isTrue);
      expect(status.pendingCount, 0);
      expect(status.failedCount, 0);
      expect(status.lastSyncAt, now);
      expect(status.label, 'À jour');

      // Deuxième passage : rien de nouveau, aucune opération rejouée.
      final second = await env.services.sync.syncNow();
      expect(second.pushed, 0);
      expect(backend.pushCalls, 2);
      expect(product.id, isNotEmpty);
    });

    test('hors ligne : rien n’est supprimé, la file repart au retour du réseau',
        () async {
      final env = await buildEnv(online: false);
      addTearDown(env.dispose);
      final seeded = await seedAccountAndShop(env.services);
      await _clearQueue(env);
      await env.services.sync.refreshStatus();
      expect(env.services.sync.currentStatus.label, 'Hors ligne');

      await env.services.products.createProduct(
        shopId: seeded.shop.id,
        name: 'Huile',
        purchasePrice: 900,
        salePrice: 1400,
        initialStock: 4,
        alertThreshold: 1,
      );

      final offlineResult = await env.services.sync.syncNow();
      expect(offlineResult.interrupted, isTrue);
      expect(offlineResult.message, contains('Hors ligne'));
      expect(backend.pushCalls, 0);
      final queued = await readQueue(env.db);
      expect(queued, hasLength(2));
      expect(queued.every((q) => q.status == 'pending'), isTrue);
      expect(queued.every((q) => q.payload.isNotEmpty), isTrue);

      env.connectivity.setOnline(true);
      final onlineResult = await env.services.sync.syncNow();
      expect(onlineResult.pushed, 2);
      expect(backend.pushes, hasLength(2));
      expect((await readQueue(env.db)).every((q) => q.status == 'synced'), isTrue);
    });

    test('erreur passagère : backoff exponentiel 5 s, 10 s, 20 s puis reprise',
        () async {
      final env = await buildEnv();
      addTearDown(env.dispose);
      final seeded = await seedAccountAndShop(env.services);
      await _clearQueue(env);
      final product = await env.services.products.createProduct(
        shopId: seeded.shop.id,
        name: 'Sucre',
        purchasePrice: 500,
        salePrice: 700,
        initialStock: 8,
        alertThreshold: 2,
      );
      await _clearQueue(env);
      // Une seule opération en attente pour isoler le scénario.
      await env.services.enqueuer.enqueueUpsert(
        entityType: EntityTypes.product,
        entityId: product.id,
        shopId: seeded.shop.id,
        payload: product.toJson(),
      );

      backend.failRetryable = true;
      final first = await env.services.sync.syncNow();
      expect(first.errors, 1);
      expect(first.interrupted, isTrue);
      var row = (await readQueue(env.db)).single;
      expect(row.status, 'pending');
      expect(row.attempts, 1);
      expect(row.payload, isNotEmpty);
      expect(row.lastError, contains('Connexion'));
      expect(row.nextRetryAt, now.add(const Duration(seconds: 5)));
      expect(env.services.sync.currentStatus.pendingCount, 1);

      // Tant que le délai n'est pas écoulé, l'opération n'est pas rejouée.
      final callsBefore = backend.pushCalls;
      final skipped = await env.services.sync.syncNow();
      expect(skipped.pushed, 0);
      expect(backend.pushCalls, callsBefore);
      row = (await readQueue(env.db)).single;
      expect(row.attempts, 1);

      now = now.add(const Duration(seconds: 5));
      final second = await env.services.sync.syncNow();
      expect(second.errors, 1);
      row = (await readQueue(env.db)).single;
      expect(row.status, 'pending');
      expect(row.attempts, 2);
      expect(row.nextRetryAt, now.add(const Duration(seconds: 10)));

      now = now.add(const Duration(seconds: 10));
      final third = await env.services.sync.syncNow();
      expect(third.errors, 1);
      row = (await readQueue(env.db)).single;
      expect(row.attempts, 3);
      expect(row.nextRetryAt, now.add(const Duration(seconds: 20)));

      backend.failRetryable = false;
      now = now.add(const Duration(seconds: 20));
      final recovered = await env.services.sync.syncNow();
      expect(recovered.pushed, 1);
      row = (await readQueue(env.db)).single;
      expect(row.status, 'synced');
      expect(backend.pushes, hasLength(1));
      expect(backend.pushes.single.entityId, product.id);

      final logs = await env.db.select(env.db.syncLogs).get();
      expect(logs.where((l) => l.level == 'error'), hasLength(3));
    });

    test('erreur définitive (RLS) : statut failed puis retryFailed', () async {
      final env = await buildEnv();
      addTearDown(env.dispose);
      final seeded = await seedAccountAndShop(env.services);
      await _clearQueue(env);
      final product = await env.services.products.createProduct(
        shopId: seeded.shop.id,
        name: 'Lait',
        purchasePrice: 400,
        salePrice: 650,
        initialStock: 6,
        alertThreshold: 2,
      );
      await _clearQueue(env);
      await env.services.enqueuer.enqueueUpsert(
        entityType: EntityTypes.product,
        entityId: product.id,
        shopId: seeded.shop.id,
        payload: product.toJson(),
      );

      backend.failPermanent = true;
      final failedRun = await env.services.sync.syncNow();
      expect(failedRun.errors, 1);
      expect(failedRun.interrupted, isFalse);
      var row = (await readQueue(env.db)).single;
      expect(row.status, 'failed');
      expect(row.attempts, 1);
      expect(row.lastError, contains('RLS'));
      var status = env.services.sync.currentStatus;
      expect(status.failedCount, 1);
      expect(status.pendingCount, 0);
      expect(status.label, '1 erreur(s)');

      // Pas de nouvelle tentative automatique pour une erreur définitive.
      final noRetry = await env.services.sync.syncNow();
      expect(noRetry.pushed, 0);
      expect(backend.pushCalls, 1);
      // L'opération en échec reste dans la file, jamais supprimée.
      expect(row.payload, isNotEmpty);

      backend.failPermanent = false;
      await env.services.sync.retryFailed();
      row = (await readQueue(env.db)).single;
      expect(row.status, 'pending');
      expect(row.attempts, 0);
      final retried = await env.services.sync.syncNow();
      expect(retried.pushed, 1);
      row = (await readQueue(env.db)).single;
      expect(row.status, 'synced');
      status = env.services.sync.currentStatus;
      expect(status.failedCount, 0);
      expect(status.pendingCount, 0);
    });

    test('conflit à l’envoi : le serveur gagne, l’historique est conservé',
        () async {
      final env = await buildEnv();
      addTearDown(env.dispose);
      final seeded = await seedAccountAndShop(env.services);
      final product = await env.services.products.createProduct(
        shopId: seeded.shop.id,
        name: 'Café',
        purchasePrice: 1000,
        salePrice: 1500,
        initialStock: 5,
        alertThreshold: 1,
      );
      await _clearQueue(env);

      final localUpdate = await env.services.products.updateProduct(
        product: product,
        name: 'Café version locale',
        purchasePrice: 1000,
        salePrice: 1600,
        alertThreshold: 1,
      );
      expect(localUpdate.name, 'Café version locale');

      final remote = await _productJson(
        env,
        localUpdate,
        name: 'Café version serveur',
        salePrice: 1700,
        updatedAt: '2030-01-01T00:00:00.000Z',
      );
      backend
        ..conflictNext = true
        ..conflictRecord = remote;

      final result = await env.services.sync.syncNow();
      expect(result.conflicts, 1);
      expect(result.pushed, 0);
      expect(result.errors, 0);

      final row = (await readQueue(env.db)).single;
      expect(row.status, 'conflict');
      expect(row.lastError, contains('Conflit'));
      expect(env.services.sync.currentStatus.conflictCount, 1);

      // Version serveur appliquée localement.
      final localAfter = (await env.services.products.getProduct(product.id))!;
      expect(localAfter.name, 'Café version serveur');
      expect(localAfter.salePrice, 1700);

      final conflicts = await env.db.select(env.db.syncConflicts).get();
      expect(conflicts, hasLength(1));
      expect(conflicts.single.resolution, 'server_wins');
      expect(conflicts.single.entityId, product.id);
      expect(conflicts.single.localPayload, contains('Café version locale'));
      expect(conflicts.single.remotePayload, contains('Café version serveur'));

      final logs = await env.db.select(env.db.syncLogs).get();
      expect(logs.any((l) => l.level == 'warning' && l.message.contains('Conflit')),
          isTrue);
      expect(backend.pushes, isEmpty);
    });

    test('pull incrémental : applique les nouveautés et mémorise les curseurs',
        () async {
      final env = await buildEnv();
      addTearDown(env.dispose);
      final seeded = await seedAccountAndShop(env.services);
      await _clearQueue(env);

      const remoteUpdated = '2026-12-20T10:00:00.000Z';
      backend.remote['product'] = [
        {
          'id': 'remote-product-1',
          'shop_id': seeded.shop.id,
          'category_id': null,
          'name': 'Produit distant',
          'reference': 'DIST-01',
          'description': null,
          'image_path': null,
          'purchase_price': 800,
          'sale_price': 1200,
          'stock_qty': 7,
          'alert_threshold': 2,
          'archived': false,
          'created_at': '2026-12-19T08:00:00.000Z',
          'updated_at': remoteUpdated,
          'deleted_at': null,
        },
      ];
      backend.remote['expense_category'] = [
        {
          'id': 'remote-cat-1',
          'shop_id': seeded.shop.id,
          'name': 'Frais divers',
          'created_at': '2026-12-19T08:00:00.000Z',
          'updated_at': remoteUpdated,
          'deleted_at': null,
        },
      ];

      final first = await env.services.sync.syncNow();
      expect(first.pulled, 2);
      expect(first.pushed, 0);

      final pulledProduct =
          await env.services.products.getProduct('remote-product-1');
      expect(pulledProduct, isNotNull);
      expect(pulledProduct!.name, 'Produit distant');
      expect(pulledProduct.stockQty, 7);
      expect(pulledProduct.purchasePrice, 800);
      expect(pulledProduct.archived, isFalse);

      final categories =
          await env.services.expenses.watchCategories(seeded.shop.id).first;
      expect(categories.map((c) => c.name), contains('Frais divers'));

      final metaRows = await env.db.select(env.db.syncMetadata).get();
      final productCursor = metaRows
          .firstWhere((m) => m.key == 'last_pull:product:${seeded.shop.id}');
      expect(productCursor.value, remoteUpdated);
      final syncMeta =
          metaRows.firstWhere((m) => m.key == 'last_sync_at');
      expect(syncMeta.value, toIsoUtc(now));

      // Deuxième passage : le curseur évite de réappliquer les mêmes lignes.
      backend.pulls.clear();
      final second = await env.services.sync.syncNow();
      expect(second.pulled, 0);
      final productPull = backend.pulls
          .firstWhere((p) => p.entityType == 'product' && p.shopId == seeded.shop.id);
      expect(productPull.since, DateTime.parse(remoteUpdated));
    });

    test('pull : locale en attente plus récente conservée, serveur plus récent gagne',
        () async {
      final env = await buildEnv();
      addTearDown(env.dispose);
      final seeded = await seedAccountAndShop(env.services);
      await _clearQueue(env);
      final product = await env.services.products.createProduct(
        shopId: seeded.shop.id,
        name: 'Produit local',
        purchasePrice: 500,
        salePrice: 800,
        initialStock: 3,
        alertThreshold: 1,
      );
      // On simule une opération locale non poussée (échec définitif) : elle ne
      // doit ni être supprimée ni écrasée par une version distante plus ancienne.
      await env.db.customStatement(
        "UPDATE sync_queue SET status = 'failed' WHERE entity_type = 'product'",
      );

      backend.remote['product'] = [
        await _productJson(
          env,
          product,
          name: 'Serveur ancien',
          updatedAt: '2020-01-01T00:00:00.000Z',
        ),
      ];
      final keepLocal = await env.services.sync.syncNow();
      expect(keepLocal.pulled, 0);
      expect(keepLocal.conflicts, 0);
      var local = (await env.services.products.getProduct(product.id))!;
      expect(local.name, 'Produit local');
      expect(await env.db.select(env.db.syncConflicts).get(), isEmpty);
      var queue = await readQueue(env.db);
      expect(queue.where((q) => q.entityType == 'product').single.status, 'failed');

      // Version serveur plus récente que la locale en attente : le serveur gagne.
      final remoteNewer = await _productJson(
        env,
        product,
        name: 'Serveur récent',
        salePrice: 950,
        updatedAt: '2030-01-01T00:00:00.000Z',
      );
      backend.remote['product'] = [remoteNewer];
      final serverWins = await env.services.sync.syncNow();
      expect(serverWins.pulled, 1);
      local = (await env.services.products.getProduct(product.id))!;
      expect(local.name, 'Serveur récent');
      expect(local.salePrice, 950);

      final conflicts = await env.db.select(env.db.syncConflicts).get();
      expect(conflicts, hasLength(1));
      expect(conflicts.single.resolution, 'server_wins');
      queue = await readQueue(env.db);
      final productOps = queue.where((q) => q.entityType == 'product').toList();
      expect(productOps.every((q) => q.status == 'conflict'), isTrue);
      // Aucune opération supprimée de la file.
      expect(productOps, isNotEmpty);

      // Une fois le curseur à jour, le serveur n'est plus réappliqué.
      backend.remote['product'] = [remoteNewer];
      final stable = await env.services.sync.syncNow();
      expect(stable.pulled, 0);
      expect((await env.db.select(env.db.syncConflicts).get()), hasLength(1));
    });

    test('reprise : une opération restée en statut syncing est rejouée', () async {
      final env = await buildEnv();
      addTearDown(env.dispose);
      final seeded = await seedAccountAndShop(env.services);
      await _clearQueue(env);
      final product = await env.services.products.createProduct(
        shopId: seeded.shop.id,
        name: 'Thé',
        purchasePrice: 300,
        salePrice: 500,
        initialStock: 2,
        alertThreshold: 1,
      );
      await env.db.customStatement(
        "UPDATE sync_queue SET status = 'syncing' WHERE entity_type = 'product'",
      );
      expect((await readQueue(env.db)).where((q) => q.status == 'syncing'), hasLength(1));
      await env.services.sync.refreshStatus();
      expect(env.services.sync.currentStatus.pendingCount, greaterThanOrEqualTo(1));

      final result = await env.services.sync.syncNow();
      expect(result.pushed, 2);
      expect(result.interrupted, isFalse);
      expect(
        backend.pushes.any((p) => p.entityType == 'product' && p.entityId == product.id),
        isTrue,
      );
      expect((await readQueue(env.db)).every((q) => q.status == 'synced'), isTrue);
    });

    test('mode local : syncNow explique que la synchronisation n’est pas configurée',
        () async {
      final env = await createTestEnv();
      addTearDown(env.dispose);
      await seedAccountAndShop(env.services);
      final result = await env.services.sync.syncNow();
      expect(result.message, contains('mode local'));
      final status = env.services.sync.currentStatus;
      expect(status.backendConfigured, isFalse);
      expect(status.isLocalOnly, isTrue);
      expect(status.label, 'Mode local');
    });

    test('sync_push_record : payloads sérialisés en JSON cohérent', () async {
      final env = await buildEnv();
      addTearDown(env.dispose);
      final seeded = await seedAccountAndShop(env.services);
      final product = await env.services.products.createProduct(
        shopId: seeded.shop.id,
        name: 'Beurre',
        purchasePrice: 700,
        salePrice: 1000,
        initialStock: 3,
        alertThreshold: 1,
      );
      final row = (await readQueue(env.db))
          .firstWhere((q) => q.entityType == 'product' && q.entityId == product.id);
      final decoded = jsonDecode(row.payload) as Map<String, dynamic>;
      expect(decoded['id'], product.id);
      expect(decoded['shop_id'], seeded.shop.id);
      expect(decoded['purchase_price'], 700);
      expect(decoded['stock_qty'], 3);
      expect(decoded['deleted_at'], isNull);
      expect(row.shopId, seeded.shop.id);
    });
  });
}

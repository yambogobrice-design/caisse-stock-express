import 'dart:async';

import 'package:caisse_stock_express/core/app_services.dart';
import 'package:caisse_stock_express/core/database/app_database.dart' hide Shop;
import 'package:caisse_stock_express/core/network/connectivity_service.dart';
import 'package:caisse_stock_express/core/network/sync_backend.dart';
import 'package:caisse_stock_express/core/services/key_value_store.dart';
import 'package:caisse_stock_express/features/assistant/domain/assistant_backend.dart';
import 'package:caisse_stock_express/features/assistant/domain/quick_entry.dart';
import 'package:caisse_stock_express/features/auth/domain/entities.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';

/// Environnement de test complet : base SQLite en mémoire + services locaux.
class TestEnv {
  final AppServices services;
  final MemoryKeyValueStore store;
  final FixedConnectivityService connectivity;

  TestEnv({
    required this.services,
    required this.store,
    required this.connectivity,
  });

  AppDatabase get db => services.db;

  Future<void> dispose() => services.dispose();
}

Future<TestEnv> createTestEnv({
  bool enqueuerEnabled = false,
  SyncBackend? backend,
  bool online = true,
  DateTime Function()? clock,
  AssistantBackend? assistant,
}) async {
  // Plusieurs bases en mémoire sont créées successivement dans une même suite
  // de tests : le message d'avertissement de Drift n'est pas utile ici.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final store = MemoryKeyValueStore();
  final connectivity = FixedConnectivityService(online: online);
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final services = AppServices.forTesting(
    db: db,
    store: store,
    connectivity: connectivity,
    backend: backend,
    enqueuerEnabled: enqueuerEnabled,
    clock: clock,
    assistant: assistant,
  );
  return TestEnv(
    services: services,
    store: store,
    connectivity: connectivity,
  );
}

class SeededShop {
  final AppUser user;
  final Shop shop;

  const SeededShop({required this.user, required this.shop});
}

Future<SeededShop> seedAccountAndShop(
  AppServices services, {
  String email = 'test@caisse.local',
  String password = 'secret123',
  String fullName = 'Awa Test',
  String shopName = 'Boutique Test',
  bool allowNegativeStock = false,
}) async {
  final result = await services.auth.signUp(
    email: email,
    password: password,
    fullName: fullName,
  );
  var shop = await services.shops.createShop(
    ownerId: result.user.id,
    name: shopName,
    address: 'Quartier Test',
    phone: '+226 00 00 00 00',
  );
  if (allowNegativeStock) {
    shop = await services.shops.updateShop(
      shop: shop,
      name: shop.name,
      address: shop.address,
      phone: shop.phone,
      allowNegativeStock: true,
    );
  }
  await services.shops.setActiveShopId(shop.id);
  return SeededShop(user: result.user, shop: shop);
}

/// Lecture pratique de la file de synchronisation.
Future<List<SyncQueueRow>> readQueue(AppDatabase db) async {
  final rows = await db.select(db.syncQueue).get();
  return rows.map((r) => SyncQueueRow(r)).toList();
}

class SyncQueueRow {
  final dynamic row;
  SyncQueueRow(this.row);

  String get entityType => row.entityType as String;
  String get entityId => row.entityId as String;
  String get status => row.status as String;
  int get attempts => row.attempts as int;
  DateTime? get nextRetryAt => row.nextRetryAt == null
      ? null
      : DateTime.tryParse(row.nextRetryAt as String);
  String? get lastError => row.lastError as String?;
  String? get shopId => row.shopId as String?;
  String get payload => row.payload as String;
  int get id => row.id as int;
}

/// Petit utilitaire pour les tests nécessitant une Value Drift.
Value<T> value<T>(T v) => Value<T>(v);


/// Backend d'IA local simulé pour les tests (aucun modèle réel n'est chargé).
class FakeAssistantBackend implements AssistantBackend {
  @override
  bool isDeviceSupported;

  bool installed;
  bool failDownload;
  QuickEntryDraft Function(String sentence) interpreter;

  void Function(int percent)? _onProgress;
  Completer<void>? _downloadGate;
  Completer<void>? _cancelGate;
  int downloadCalls = 0;
  int deleteCalls = 0;

  FakeAssistantBackend({
    this.isDeviceSupported = true,
    this.installed = false,
    this.failDownload = false,
    QuickEntryDraft Function(String sentence)? interpreter,
  }) : interpreter = interpreter ??
            ((_) => const QuickEntryDraft(
                  intent: QuickEntryIntent.unknown,
                ));

  /// Suspend le prochain téléchargement pour observer la progression.
  void prepareDownloadGate() {
    _downloadGate = Completer<void>();
    _cancelGate = Completer<void>();
  }

  void emitProgress(int percent) => _onProgress?.call(percent);

  void completeDownload() {
    final gate = _downloadGate;
    if (gate != null && !gate.isCompleted) gate.complete();
  }

  @override
  Future<bool> isModelInstalled() async => isDeviceSupported && installed;

  @override
  Future<void> downloadModel({
    required void Function(int percent) onProgress,
  }) async {
    downloadCalls++;
    _onProgress = onProgress;
    onProgress(5);
    if (failDownload) {
      throw const QuickEntryException(
        'Téléchargement du modèle impossible (test).',
      );
    }
    final gate = _downloadGate;
    if (gate != null) {
      final cancel = _cancelGate!;
      await Future.any([gate.future, cancel.future]);
      _downloadGate = null;
      _cancelGate = null;
      if (cancel.isCompleted) throw const AssistantCancelled();
    }
    onProgress(100);
    installed = true;
  }

  @override
  void cancelDownload() {
    final cancel = _cancelGate;
    if (cancel != null && !cancel.isCompleted) cancel.complete();
  }

  @override
  Future<void> deleteModel() async {
    deleteCalls++;
    installed = false;
  }

  @override
  Future<QuickEntryDraft> interpret(String sentence) async {
    return interpreter(sentence);
  }
}

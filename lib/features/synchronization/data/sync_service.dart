import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/sync_writer.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/network/sync_backend.dart';
import '../../../core/utils/date_ranges.dart';
import '../domain/entities.dart';
import 'local_applier.dart';

/// Moteur de synchronisation offline-first (outbox + pull incrémental).
///
/// Garanties :
/// - les opérations locales sont poussées dans l'ordre de création ;
/// - chaque opération est idempotente (UUID côté client, RPC upsert) ;
/// - une opération n'est jamais supprimée avant confirmation du serveur ;
/// - les erreurs réseau sont réessayées avec un backoff exponentiel ;
/// - les conflits sont enregistrés puis résolus (dernière écriture gagnante) ;
/// - un envoi interrompu (application tuée) est repris au démarrage suivant.
class SyncService {
  final AppDatabase db;
  final SyncBackend? backend;
  final SyncEnqueuer enqueuer;
  final ConnectivityService connectivity;
  final LocalApplier applier;
  final DateTime Function() clock;
  final Duration Function(int attempts) backoff;
  final Duration debounce;
  final Duration periodicInterval;

  final StreamController<SyncStatus> _controller = StreamController<SyncStatus>.broadcast();
  SyncStatus _status = SyncStatus.initial;

  StreamSubscription<void>? _enqueueSub;
  StreamSubscription<bool>? _connectivitySub;
  Timer? _debounceTimer;
  Timer? _periodicTimer;

  bool _started = false;
  bool _running = false;
  bool _online = false;
  String? _lastError;

  SyncService({
    required this.db,
    this.backend,
    required this.enqueuer,
    required this.connectivity,
    LocalApplier? applier,
    DateTime Function()? clock,
    Duration Function(int attempts)? backoff,
    this.debounce = const Duration(milliseconds: 800),
    this.periodicInterval = const Duration(seconds: 60),
  })  : applier = applier ?? LocalApplier(db),
        clock = clock ?? DateTime.now,
        backoff = backoff ?? defaultBackoff;

  static Duration defaultBackoff(int attempts) {
    final seconds = 5 * pow(2, min(attempts - 1, 8)).toInt();
    return Duration(seconds: min(seconds, 900));
  }

  SyncStatus get currentStatus => _status;
  Stream<SyncStatus> get statusStream => _controller.stream;
  bool get isRunning => _running;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    _online = await connectivity.isOnline();
    await refreshStatus();

    _connectivitySub = connectivity.onStatusChange.listen((online) {
      _online = online;
      unawaited(refreshStatus());
      if (online) _scheduleSync(const Duration(milliseconds: 300));
    });
    if (backend != null && enqueuer.enabled) {
      _enqueueSub = enqueuer.changes.listen((_) => _scheduleSync(debounce));
      // Reprise d'une synchronisation interrompue (statut `syncing` orphelin).
      await db.customStatement(
        "UPDATE sync_queue SET status = 'pending' WHERE status = 'syncing'",
      );
      if (periodicInterval > Duration.zero) {
        _periodicTimer = Timer.periodic(periodicInterval, (_) {
          if (!_running) syncNow();
        });
      }
      _scheduleSync(const Duration(milliseconds: 400));
    }
  }

  void _scheduleSync(Duration delay) {
    if (backend == null || !enqueuer.enabled) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(delay, () {
      if (!_running) syncNow();
    });
  }

  Future<void> refreshStatus() async {
    if (_controller.isClosed) return;
    final counts = await _queueCounts();
    DateTime? lastSync;
    final meta = await (db.select(db.syncMetadata)
          ..where((t) => t.key.equals('last_sync_at')))
        .getSingleOrNull();
    if (meta != null) lastSync = DateTime.tryParse(meta.value);
    _status = _status.copyWith(
      backendConfigured: backend != null && enqueuer.enabled,
      online: _online,
      isSyncing: _running,
      pendingCount: counts.pending,
      failedCount: counts.failed,
      conflictCount: counts.conflict,
      lastSyncAt: lastSync,
      lastError: _lastError,
      clearLastError: _lastError == null,
      clearLastSyncAt: lastSync == null,
    );
    if (!_controller.isClosed) _controller.add(_status);
  }

  Future<({int pending, int failed, int conflict})> _queueCounts() async {
    final row = await db.customSelect('''
SELECT
  COALESCE(SUM(CASE WHEN status IN ('pending', 'syncing') THEN 1 ELSE 0 END), 0) AS pending,
  COALESCE(SUM(CASE WHEN status = 'failed' THEN 1 ELSE 0 END), 0) AS failed,
  COALESCE(SUM(CASE WHEN status = 'conflict' THEN 1 ELSE 0 END), 0) AS conflict
FROM sync_queue
''').getSingle();
    return (
      pending: row.read<int>('pending'),
      failed: row.read<int>('failed'),
      conflict: row.read<int>('conflict'),
    );
  }

  /// Exécute un cycle complet : envoi des opérations en attente puis récupération
  /// des nouveautés distantes.
  Future<SyncRunResult> syncNow({bool manual = false}) async {
    if (backend == null || !enqueuer.enabled) {
      await refreshStatus();
      return const SyncRunResult(message: 'Synchronisation non configurée (mode local).');
    }
    if (_running) {
      return const SyncRunResult(message: 'Synchronisation déjà en cours.');
    }
    _running = true;
    _lastError = null;
    await refreshStatus();
    try {
      _online = await connectivity.isOnline();
      if (!_online) {
        return const SyncRunResult(
          interrupted: true,
          message: 'Hors ligne : la synchronisation reprendra automatiquement.',
        );
      }
      await db.customStatement(
        "UPDATE sync_queue SET status = 'pending' WHERE status = 'syncing'",
      );
      final push = await _processPush();
      var pulled = 0;
      if (!push.interrupted) {
        pulled = await _processPull();
      }
      if (!push.interrupted) {
        await _setMeta('last_sync_at', toIsoUtc(clock()));
        await _pruneSynced();
      }
      return SyncRunResult(
        pushed: push.pushed,
        conflicts: push.conflicts,
        errors: push.errors,
        pulled: pulled,
        interrupted: push.interrupted,
      );
    } catch (error) {
      _lastError = failureMessage(error);
      await _log('error', 'Synchronisation interrompue : $_lastError');
      return SyncRunResult(errors: 1, interrupted: true, message: _lastError);
    } finally {
      _running = false;
      await refreshStatus();
    }
  }

  Future<({int pushed, int conflicts, int errors, bool interrupted})> _processPush() async {
    var pushed = 0;
    var conflicts = 0;
    var errors = 0;
    var interrupted = false;

    for (var batch = 0; batch < 200; batch++) {
      final nowIso = toIsoUtc(clock());
      final dueRows = await db.customSelect(
        "SELECT * FROM sync_queue WHERE status = 'pending' AND (next_retry_at IS NULL OR next_retry_at <= ?) ORDER BY id ASC LIMIT 50",
        variables: [Variable.withString(nowIso)],
      ).get();
      if (dueRows.isEmpty) break;
      final ops = dueRows.map((r) => db.syncQueue.map(r.data)).toList();

      for (final op in ops) {
        final startedAt = toIsoUtc(clock());
        await (db.update(db.syncQueue)..where((t) => t.id.equals(op.id))).write(
          SyncQueueCompanion(status: const Value('syncing'), updatedAt: Value(startedAt)),
        );
        Map<String, dynamic> payload;
        try {
          payload = Map<String, dynamic>.from(jsonDecode(op.payload) as Map);
        } catch (_) {
          await _markFailed(op, 'Payload local illisible.', logError: true);
          errors++;
          continue;
        }
        try {
          final outcome = await backend!.pushRecord(
            entityType: op.entityType,
            entityId: op.entityId,
            operation: op.operation,
            payload: payload,
            shopId: op.shopId,
          );
          if (outcome is PushApplied) {
            await (db.update(db.syncQueue)..where((t) => t.id.equals(op.id))).write(
              SyncQueueCompanion(
                status: const Value(SyncQueueStatus.synced),
                nextRetryAt: const Value(null),
                lastError: const Value(null),
                updatedAt: Value(toIsoUtc(clock())),
              ),
            );
            pushed++;
          } else if (outcome is PushConflict) {
            final now = toIsoUtc(clock());
            await db.into(db.syncConflicts).insert(SyncConflictsCompanion.insert(
                  entityType: op.entityType,
                  entityId: op.entityId,
                  shopId: Value(op.shopId),
                  localPayload: op.payload,
                  remotePayload: jsonEncode(outcome.remoteRecord),
                  resolution: 'server_wins',
                  createdAt: now,
                ));
            try {
              await applier.applyRemoteRecord(op.entityType, outcome.remoteRecord);
            } catch (applyError) {
              await _log('error',
                  'Conflit sur ${op.entityType}/${op.entityId} : version serveur non appliquée (${failureMessage(applyError)}).',
                  entityType: op.entityType, entityId: op.entityId);
            }
            await (db.update(db.syncQueue)..where((t) => t.id.equals(op.id))).write(
              SyncQueueCompanion(
                status: const Value(SyncQueueStatus.conflict),
                nextRetryAt: const Value(null),
                lastError: const Value('Conflit résolu : version serveur conservée.'),
                updatedAt: Value(now),
              ),
            );
            await _log(
              'warning',
              'Conflit sur ${op.entityType}/${op.entityId} : la version du serveur (plus récente) a été conservée.',
              entityType: op.entityType,
              entityId: op.entityId,
            );
            conflicts++;
          }
        } on SyncBackendException catch (error) {
          if (error.retryable) {
            final attempts = op.attempts + 1;
            final delay = backoff(attempts);
            final nextRetry = toIsoUtc(clock().add(delay));
            await (db.update(db.syncQueue)..where((t) => t.id.equals(op.id))).write(
              SyncQueueCompanion(
                status: const Value('pending'),
                attempts: Value(attempts),
                nextRetryAt: Value(nextRetry),
                lastError: Value(error.message),
                updatedAt: Value(toIsoUtc(clock())),
              ),
            );
            await _log(
              'error',
              '${op.entityType}/${op.entityId} : ${error.message} '
                  'Nouvelle tentative dans ${_humanDelay(delay)}.',
              entityType: op.entityType,
              entityId: op.entityId,
            );
            errors++;
            interrupted = true;
            break;
          } else {
            await _markFailed(op, error.message, logError: true);
            errors++;
          }
        } catch (error) {
          final message = failureMessage(error);
          final attempts = op.attempts + 1;
          final delay = backoff(attempts);
          await (db.update(db.syncQueue)..where((t) => t.id.equals(op.id))).write(
            SyncQueueCompanion(
              status: const Value('pending'),
              attempts: Value(attempts),
              nextRetryAt: Value(toIsoUtc(clock().add(delay))),
              lastError: Value(message),
              updatedAt: Value(toIsoUtc(clock())),
            ),
          );
          await _log('error', '${op.entityType}/${op.entityId} : $message',
              entityType: op.entityType, entityId: op.entityId);
          errors++;
          interrupted = true;
          break;
        }
      }
      if (interrupted) break;
    }
    return (pushed: pushed, conflicts: conflicts, errors: errors, interrupted: interrupted);
  }

  Future<void> _markFailed(SyncQueueData op, String message, {required bool logError}) async {
    if (logError) {
      await _log('error', '${op.entityType}/${op.entityId} : $message',
          entityType: op.entityType, entityId: op.entityId);
    }
    await (db.update(db.syncQueue)..where((t) => t.id.equals(op.id))).write(
      SyncQueueCompanion(
        status: const Value(SyncQueueStatus.failed),
        nextRetryAt: const Value(null),
        lastError: Value(message),
        attempts: Value(op.attempts + 1),
        updatedAt: Value(toIsoUtc(clock())),
      ),
    );
  }

  Future<int> _processPull() async {
    var total = 0;
    final shopRows = await (db.select(db.shops)
          ..where((t) => t.deletedAt.isNull()))
        .get();
    final shopIds = shopRows.map((s) => s.id).toList();

    for (final entityType in syncPullOrder) {
      final isUserScoped = entityType == EntityTypes.profile ||
          entityType == EntityTypes.shop ||
          entityType == EntityTypes.shopMember;
      if (isUserScoped) {
        final key = 'last_pull:$entityType:user';
        total += await _pullEntity(entityType, null, key);
      } else {
        for (final shopId in shopIds) {
          final key = 'last_pull:$entityType:$shopId';
          total += await _pullEntity(entityType, shopId, key);
        }
      }
    }
    return total;
  }

  Future<int> _pullEntity(String entityType, String? shopId, String metaKey) async {
    var applied = 0;
    final metaRow = await (db.select(db.syncMetadata)
          ..where((t) => t.key.equals(metaKey)))
        .getSingleOrNull();
    var since = metaRow == null
        ? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
        : (DateTime.tryParse(metaRow.value) ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true));

    for (var page = 0; page < 40; page++) {
      final rows = await backend!.pullChanges(
        entityType: entityType,
        shopId: shopId,
        since: since,
        limit: 200,
      );
      if (rows.isEmpty) break;
      rows.sort((a, b) => _updatedAt(a).compareTo(_updatedAt(b)));
      var maxUpdated = since;
      for (final record in rows) {
        final updated = _updatedAt(record);
        if (updated.isAfter(maxUpdated)) maxUpdated = updated;
        final id = record['id'];
        if (id is! String) continue;
        final wasApplied = await _applyPulledRecord(entityType, id, record, updated, shopId);
        if (wasApplied) applied++;
      }
      since = maxUpdated;
      final now = toIsoUtc(clock());
      await db.into(db.syncMetadata).insertOnConflictUpdate(
            SyncMetadataCompanion(
              key: Value(metaKey),
              value: Value(toIsoUtc(since)),
              updatedAt: Value(now),
            ),
          );
      if (rows.length < 200) break;
    }
    return applied;
  }

  DateTime _updatedAt(Map<String, dynamic> record) {
    final raw = record['updated_at'];
    if (raw is String) {
      return DateTime.tryParse(raw)?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    }
    return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }

  Future<bool> _applyPulledRecord(
    String entityType,
    String entityId,
    Map<String, dynamic> record,
    DateTime remoteUpdatedAt,
    String? shopId,
  ) async {
    final localRaw = await applier.getLocalUpdatedAt(entityType, entityId);
    final localUpdated = localRaw == null ? null : DateTime.tryParse(localRaw)?.toUtc();
    final pending = await _hasPendingOperation(entityType, entityId);

    if (pending) {
      if (localUpdated != null && !remoteUpdatedAt.isAfter(localUpdated)) {
        // La version locale (en attente d'envoi) est au moins aussi récente.
        return false;
      }
      // Le serveur est plus récent qu'une modification locale non poussée :
      // conflit résolu en faveur du serveur, journalisé.
      final now = toIsoUtc(clock());
      await db.into(db.syncConflicts).insert(SyncConflictsCompanion.insert(
            entityType: entityType,
            entityId: entityId,
            shopId: Value(shopId),
            localPayload: localRaw ?? '{}',
            remotePayload: jsonEncode(record),
            resolution: 'server_wins',
            createdAt: now,
          ));
      await (db.update(db.syncQueue)
            ..where((t) =>
                t.entityType.equals(entityType) &
                t.entityId.equals(entityId) &
                t.status.isIn(const ['pending', 'syncing', 'failed'])))
          .write(SyncQueueCompanion(
        status: const Value(SyncQueueStatus.conflict),
        nextRetryAt: const Value(null),
        lastError: const Value('Conflit résolu : version serveur conservée.'),
        updatedAt: Value(now),
      ));
      await _log(
        'warning',
        'Conflit sur $entityType/$entityId : une modification locale plus ancienne a été remplacée par la version serveur.',
        entityType: entityType,
        entityId: entityId,
      );
      return applier.applyRemoteRecord(entityType, record);
    }

    if (entityType == EntityTypes.profile) {
      // Le profil serveur est dérivé de Supabase Auth (source de vérité) :
      // sans opération locale en attente, on l'applique directement.
      return applier.applyRemoteRecord(entityType, record);
    }

    if (localUpdated != null && localUpdated.isAfter(remoteUpdatedAt)) {
      // Aucune opération en attente mais la version locale est plus récente :
      // on conserve la version locale et on trace le conflit.
      await db.into(db.syncConflicts).insert(SyncConflictsCompanion.insert(
            entityType: entityType,
            entityId: entityId,
            shopId: Value(shopId),
            localPayload: localRaw ?? '{}',
            remotePayload: jsonEncode(record),
            resolution: 'local_kept',
            createdAt: toIsoUtc(clock()),
          ));
      await _log(
        'warning',
        'Conflit sur $entityType/$entityId : version locale plus récente conservée.',
        entityType: entityType,
        entityId: entityId,
      );
      return false;
    }

    return applier.applyRemoteRecord(entityType, record);
  }

  Future<bool> _hasPendingOperation(String entityType, String entityId) async {
    final row = await db.customSelect(
      "SELECT COUNT(*) AS c FROM sync_queue WHERE entity_type = ? AND entity_id = ? AND status IN ('pending', 'syncing', 'failed')",
      variables: [Variable.withString(entityType), Variable.withString(entityId)],
    ).getSingle();
    return row.read<int>('c') > 0;
  }

  Future<void> _setMeta(String key, String value) async {
    await db.into(db.syncMetadata).insertOnConflictUpdate(
          SyncMetadataCompanion(
            key: Value(key),
            value: Value(value),
            updatedAt: Value(toIsoUtc(clock())),
          ),
        );
  }

  /// Relance les opérations en échec non récupérables (après correction de la
  /// configuration Supabase ou des droits RLS par exemple).
  Future<void> retryFailed() async {
    await db.customStatement(
      "UPDATE sync_queue SET status = 'pending', attempts = 0, next_retry_at = NULL, last_error = NULL WHERE status = 'failed'",
    );
    await refreshStatus();
    if (backend != null) _scheduleSync(const Duration(milliseconds: 50));
  }

  Future<void> _pruneSynced() async {
    final cutoff = toIsoUtc(clock().subtract(const Duration(days: 7)));
    await db.customStatement(
      "DELETE FROM sync_queue WHERE status = 'synced' AND updated_at < ?",
      [cutoff],
    );
  }

  Future<void> _log(
    String level,
    String message, {
    String? entityType,
    String? entityId,
  }) async {
    try {
      await db.into(db.syncLogs).insert(SyncLogsCompanion.insert(
            level: level,
            message: message,
            entityType: Value(entityType),
            entityId: Value(entityId),
            createdAt: toIsoUtc(clock()),
          ));
      await db.customStatement(
        'DELETE FROM sync_logs WHERE id NOT IN (SELECT id FROM sync_logs ORDER BY id DESC LIMIT 300)',
      );
    } catch (_) {
      // Le journal ne doit jamais faire échouer la synchronisation.
    }
  }

  String _humanDelay(Duration delay) {
    if (delay.inSeconds < 60) return '${delay.inSeconds} s';
    return '${delay.inMinutes} min';
  }

  Future<void> dispose() async {
    _debounceTimer?.cancel();
    _periodicTimer?.cancel();
    await _enqueueSub?.cancel();
    await _connectivitySub?.cancel();
    await _controller.close();
  }
}

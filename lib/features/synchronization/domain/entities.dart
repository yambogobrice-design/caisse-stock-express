/// État du moteur de synchronisation exposé à l'interface.
class SyncStatus {
  final bool backendConfigured;
  final bool online;
  final bool isSyncing;
  final int pendingCount;
  final int failedCount;
  final int conflictCount;
  final DateTime? lastSyncAt;
  final String? lastError;

  const SyncStatus({
    required this.backendConfigured,
    required this.online,
    this.isSyncing = false,
    this.pendingCount = 0,
    this.failedCount = 0,
    this.conflictCount = 0,
    this.lastSyncAt,
    this.lastError,
  });

  static const initial = SyncStatus(
    backendConfigured: false,
    online: false,
  );

  bool get hasPending => pendingCount > 0 || failedCount > 0;
  bool get isLocalOnly => !backendConfigured;

  String get label {
    if (!backendConfigured) return 'Mode local';
    if (!online) return 'Hors ligne';
    if (isSyncing) return 'Synchronisation…';
    if (failedCount > 0) return '$failedCount erreur(s)';
    if (pendingCount > 0) return '$pendingCount en attente';
    return 'À jour';
  }

  SyncStatus copyWith({
    bool? backendConfigured,
    bool? online,
    bool? isSyncing,
    int? pendingCount,
    int? failedCount,
    int? conflictCount,
    DateTime? lastSyncAt,
    String? lastError,
    bool clearLastError = false,
    bool clearLastSyncAt = false,
  }) =>
      SyncStatus(
        backendConfigured: backendConfigured ?? this.backendConfigured,
        online: online ?? this.online,
        isSyncing: isSyncing ?? this.isSyncing,
        pendingCount: pendingCount ?? this.pendingCount,
        failedCount: failedCount ?? this.failedCount,
        conflictCount: conflictCount ?? this.conflictCount,
        lastSyncAt: clearLastSyncAt ? null : (lastSyncAt ?? this.lastSyncAt),
        lastError: clearLastError ? null : (lastError ?? this.lastError),
      );
}

class SyncOperationInfo {
  final int id;
  final String entityType;
  final String entityId;
  final String? shopId;
  final String operation;
  final String status;
  final int attempts;
  final String? lastError;
  final String createdAt;

  const SyncOperationInfo({
    required this.id,
    required this.entityType,
    required this.entityId,
    this.shopId,
    required this.operation,
    required this.status,
    required this.attempts,
    this.lastError,
    required this.createdAt,
  });
}

class SyncLogInfo {
  final int id;
  final String level;
  final String message;
  final String? entityType;
  final String? entityId;
  final String createdAt;

  const SyncLogInfo({
    required this.id,
    required this.level,
    required this.message,
    this.entityType,
    this.entityId,
    required this.createdAt,
  });
}

class SyncConflictInfo {
  final int id;
  final String entityType;
  final String entityId;
  final String? shopId;
  final String resolution;
  final String createdAt;

  const SyncConflictInfo({
    required this.id,
    required this.entityType,
    required this.entityId,
    this.shopId,
    required this.resolution,
    required this.createdAt,
  });
}

class SyncRunResult {
  final int pushed;
  final int conflicts;
  final int errors;
  final int pulled;
  final bool interrupted;
  final String? message;

  const SyncRunResult({
    this.pushed = 0,
    this.conflicts = 0,
    this.errors = 0,
    this.pulled = 0,
    this.interrupted = false,
    this.message,
  });
}

/// Résultat d'une tentative d'envoi d'une opération vers le backend.
sealed class PushOutcome {
  const PushOutcome();
}

/// L'opération a été appliquée sur le serveur.
class PushApplied extends PushOutcome {
  final Map<String, dynamic>? record;
  const PushApplied([this.record]);
}

/// Le serveur possède une version plus récente de l'enregistrement.
class PushConflict extends PushOutcome {
  final Map<String, dynamic> remoteRecord;
  const PushConflict(this.remoteRecord);
}

/// Erreur de synchronisation. [retryable] indique si une nouvelle tentative
/// automatique est pertinente (réseau, 5xx...) ou non (RLS, validation...).
class SyncBackendException implements Exception {
  final String message;
  final bool retryable;
  final Object? cause;

  const SyncBackendException(this.message, {this.retryable = true, this.cause});

  @override
  String toString() => message;
}

/// Contrat du backend de synchronisation.
abstract class SyncBackend {
  Future<PushOutcome> pushRecord({
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
    String? shopId,
  });

  Future<List<Map<String, dynamic>>> pullChanges({
    required String entityType,
    String? shopId,
    required DateTime since,
    int limit = 500,
  });
}

import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/app_constants.dart';
import '../database/sync_writer.dart';
import 'sync_backend.dart';

/// Backend de synchronisation Supabase.
///
/// L'envoi passe par la fonction RPC `sync_push_record` (SECURITY INVOKER) :
/// les politiques RLS s'appliquent avec le JWT de l'utilisateur. La lecture
/// utilise PostgREST et les politiques RLS de chaque table.
class SupabaseSyncBackend implements SyncBackend {
  final SupabaseClient client;

  SupabaseSyncBackend(this.client);

  static const _userScopedEntities = {
    EntityTypes.profile,
    EntityTypes.shop,
    EntityTypes.shopMember,
  };

  @override
  Future<PushOutcome> pushRecord({
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
    String? shopId,
  }) async {
    final table = syncTableNames[entityType];
    if (table == null) {
      throw SyncBackendException(
        'Type d’entité inconnu : $entityType',
        retryable: false,
      );
    }
    try {
      final response = await client.rpc(
        'sync_push_record',
        params: {
          'p_table': table,
          'p_shop_id': shopId,
          'p_record': payload,
        },
      );
      if (response is Map) {
        final map = Map<String, dynamic>.from(response);
        final status = map['status'];
        if (status == 'applied') {
          final record = map['record'];
          return PushApplied(record is Map ? Map<String, dynamic>.from(record) : null);
        }
        if (status == 'conflict') {
          final record = map['record'];
          if (record is Map) {
            return PushConflict(Map<String, dynamic>.from(record));
          }
        }
      }
      throw const SyncBackendException(
        'Réponse inattendue du serveur de synchronisation.',
        retryable: true,
      );
    } on PostgrestException catch (error) {
      throw _translatePostgrest(error);
    } on SyncBackendException {
      rethrow;
    } catch (error) {
      throw SyncBackendException(
        'Connexion au serveur impossible. Nouvelle tentative planifiée.',
        retryable: true,
        cause: error,
      );
    }
  }

  @override
  Future<List<Map<String, dynamic>>> pullChanges({
    required String entityType,
    String? shopId,
    required DateTime since,
    int limit = 500,
  }) async {
    final table = syncTableNames[entityType];
    if (table == null) {
      throw SyncBackendException(
        'Type d’entité inconnu : $entityType',
        retryable: false,
      );
    }
    try {
      var query = client.from(table).select();
      if (entityType == EntityTypes.profile) {
        final userId = client.auth.currentUser?.id;
        if (userId == null) {
          throw const SyncBackendException(
            'Session expirée. Reconnectez-vous pour synchroniser.',
            retryable: false,
          );
        }
        query = query.eq('id', userId);
      } else if (_userScopedEntities.contains(entityType)) {
        if (entityType == EntityTypes.shopMember) {
          final userId = client.auth.currentUser?.id;
          if (userId != null) query = query.eq('user_id', userId);
        }
      } else {
        if (shopId == null) {
          throw SyncBackendException(
            'Boutique manquante pour $entityType.',
            retryable: false,
          );
        }
        query = query.eq('shop_id', shopId);
      }
      final rows = await query
          .gt('updated_at', since.toUtc().toIso8601String())
          .order('updated_at', ascending: true)
          .limit(limit);
      return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
    } on PostgrestException catch (error) {
      throw _translatePostgrest(error);
    } on SyncBackendException {
      rethrow;
    } catch (error) {
      throw SyncBackendException(
        'Lecture des données distantes impossible.',
        retryable: true,
        cause: error,
      );
    }
  }

  SyncBackendException _translatePostgrest(PostgrestException error) {
    final code = error.code ?? '';
    switch (code) {
      case '42501':
        return SyncBackendException(
          'Accès refusé par les règles de sécurité du serveur (RLS).',
          retryable: false,
          cause: error,
        );
      case '23503':
        return SyncBackendException(
          'Élément lié introuvable sur le serveur. Réessayez après la synchronisation des éléments parents.',
          retryable: true,
          cause: error,
        );
      case '23505':
        return SyncBackendException(
          'Doublon détecté sur le serveur.',
          retryable: false,
          cause: error,
        );
      case '23514':
      case '23502':
      case '22P02':
        return SyncBackendException(
          'Données refusées par le serveur (validation).',
          retryable: false,
          cause: error,
        );
      case 'PGRST301':
      case 'PGRST303':
        return SyncBackendException(
          'Session expirée. Reconnectez-vous pour synchroniser.',
          retryable: false,
          cause: error,
        );
      default:
        final message = error.message.toLowerCase();
        if (message.contains('jwt') || message.contains('not authenticated')) {
          return SyncBackendException(
            'Session expirée. Reconnectez-vous pour synchroniser.',
            retryable: false,
            cause: error,
          );
        }
        return SyncBackendException(
          'Erreur serveur (${code.isEmpty ? 'inconnue' : code}). Nouvelle tentative planifiée.',
          retryable: true,
          cause: error,
        );
    }
  }
}

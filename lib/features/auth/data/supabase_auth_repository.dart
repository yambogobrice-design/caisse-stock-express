import 'dart:async';

import 'package:drift/drift.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/key_value_store.dart';
import '../../../core/utils/date_ranges.dart';
import '../domain/auth_repository.dart';
import '../domain/entities.dart';

/// Persistance sécurisée de la session Supabase (Keychain / Keystore).
class SecureSupabaseStorage extends LocalStorage {
  final KeyValueStore _store;
  static const _key = 'supabase_session';

  SecureSupabaseStorage(this._store);

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => (await _store.read(_key)) != null;

  @override
  Future<String?> accessToken() => _store.read(_key);

  @override
  Future<void> removePersistedSession() => _store.delete(_key);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _store.write(_key, persistSessionString);
}

/// Authentification via Supabase Auth. La session est conservée localement, ce
/// qui permet de continuer à utiliser l'application hors ligne après la
/// première connexion réussie.
class SupabaseAuthRepository implements AuthRepository {
  final SupabaseClient _client;
  final AppDatabase _db;

  SupabaseAuthRepository(this._client, this._db);

  @override
  AuthMode get mode => AuthMode.supabase;

  AppUser _fromUser(User user) {
    final metadata = user.userMetadata ?? const {};
    final fullName = (metadata['full_name'] as String?)?.trim();
    final phone = (metadata['phone'] as String?)?.trim();
    return AppUser(
      id: user.id,
      email: user.email ?? '',
      fullName: (fullName == null || fullName.isEmpty) ? (user.email ?? 'Utilisateur') : fullName,
      phone: phone,
    );
  }

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield await currentUser();
    yield* _client.auth.onAuthStateChange.map((state) {
      final user = state.session?.user;
      return user == null ? null : _fromUser(user);
    });
  }

  @override
  Future<AppUser?> currentUser() async {
    final user = _client.auth.currentUser;
    return user == null ? null : _fromUser(user);
  }

  @override
  Future<AuthResult> signUp({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async {
    try {
      final response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': fullName.trim(), 'phone': phone?.trim()},
      );
      final user = response.user;
      if (user == null) {
        throw const AuthFailure("Impossible de créer le compte. Veuillez réessayer.");
      }
      final appUser = _fromUser(user);
      if (response.session == null) {
        return AuthResult(user: appUser, requiresEmailConfirmation: true);
      }
      await _cacheProfile(appUser, user);
      return AuthResult(user: appUser);
    } on AuthException catch (error) {
      throw AuthFailure(_translateAuthError(error));
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthFailure(
        'Connexion au serveur impossible. Vérifiez votre connexion Internet.',
      );
    }
  }

  @override
  Future<AuthResult> signIn({required String email, required String password}) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = response.user;
      if (user == null) {
        throw const AuthFailure('Adresse e-mail ou mot de passe incorrect.');
      }
      final appUser = _fromUser(user);
      await _cacheProfile(appUser, user);
      return AuthResult(user: appUser);
    } on AuthException catch (error) {
      throw AuthFailure(_translateAuthError(error));
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthFailure(
        'Connexion au serveur impossible. Vérifiez votre connexion Internet.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // La session locale est supprimée même si le serveur est injoignable.
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(email.trim());
    } on AuthException catch (error) {
      throw AuthFailure(_translateAuthError(error));
    } catch (_) {
      throw const AuthFailure(
        'Envoi impossible. Vérifiez votre connexion Internet.',
      );
    }
  }

  @override
  Future<void> resetLocalPassword({
    required String email,
    required String newPassword,
  }) async {
    throw const AuthFailure(
      'La réinitialisation se fait par e-mail lorsque Supabase est configuré.',
    );
  }

  @override
  Future<void> updateProfile({
    required String userId,
    required String fullName,
    String? phone,
  }) async {
    final trimmedName = fullName.trim();
    final cleanPhone = (phone?.trim().isEmpty ?? true) ? null : phone!.trim();
    try {
      // En mode Supabase, le profil serveur est la source de vérité (Auth +
      // trigger `profiles`) : la modification doit donc être confirmée par le
      // serveur avant d'être reflétée localement.
      final response = await _client.auth.updateUser(
        UserAttributes(data: {'full_name': trimmedName, 'phone': cleanPhone}),
      );
      final user = response.user;
      final fallback = toIsoUtc(DateTime.now());
      final existing = await (_db.select(_db.profiles)
            ..where((t) => t.id.equals(userId)))
          .getSingleOrNull();
      final serverUpdated = user?.updatedAt ?? fallback;
      final updatedAt =
          existing != null && existing.updatedAt.compareTo(serverUpdated) > 0
              ? existing.updatedAt
              : serverUpdated;
      await _db.into(_db.profiles).insertOnConflictUpdate(ProfilesCompanion(
            id: Value(userId),
            fullName: Value(trimmedName),
            phone: Value(cleanPhone),
            email: Value(user?.email ?? existing?.email),
            createdAt: Value(existing?.createdAt ?? user?.createdAt ?? fallback),
            updatedAt: Value(updatedAt),
          ));
    } on AuthException catch (error) {
      throw AuthFailure(_translateAuthError(error));
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthFailure(
        'Modification impossible hors ligne. Connectez-vous à Internet pour modifier votre profil.',
      );
    }
  }

  Future<void> _cacheProfile(AppUser user, User source) async {
    final fallback = toIsoUtc(DateTime.now());
    final existing = await (_db.select(_db.profiles)
          ..where((t) => t.id.equals(user.id)))
        .getSingleOrNull();
    final serverUpdated = source.updatedAt ?? existing?.updatedAt ?? fallback;
    // Ne jamais faire reculer l'horodatage local d'un profil déjà synchronisé.
    final updatedAt =
        existing != null && existing.updatedAt.compareTo(serverUpdated) > 0
            ? existing.updatedAt
            : serverUpdated;
    await _db.into(_db.profiles).insertOnConflictUpdate(ProfilesCompanion(
          id: Value(user.id),
          fullName: Value(user.fullName),
          phone: Value(user.phone),
          email: Value(user.email),
          createdAt: Value(existing?.createdAt ?? source.createdAt),
          updatedAt: Value(updatedAt),
        ));
  }

  String _translateAuthError(AuthException error) {
    final code = error.code ?? '';
    final message = error.message.toLowerCase();
    if (code == 'invalid_credentials' || message.contains('invalid login credentials')) {
      return 'Adresse e-mail ou mot de passe incorrect.';
    }
    if (code == 'email_exists' || message.contains('already registered')) {
      return 'Un compte existe déjà avec cette adresse e-mail.';
    }
    if (code == 'email_not_confirmed' || message.contains('email not confirmed')) {
      return 'Veuillez confirmer votre adresse e-mail avant de vous connecter.';
    }
    if (code == 'weak_password' || message.contains('password')) {
      return 'Le mot de passe est trop faible (6 caractères minimum).';
    }
    if (message.contains('socket') || message.contains('network') || message.contains('failed host lookup')) {
      return 'Connexion au serveur impossible. Vérifiez votre connexion Internet.';
    }
    return 'Authentification impossible : ${error.message}';
  }
}

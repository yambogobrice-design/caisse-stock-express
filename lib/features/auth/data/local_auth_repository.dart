import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/id_generator.dart';
import '../../../core/services/key_value_store.dart';
import '../../../core/utils/date_ranges.dart';
import '../domain/auth_repository.dart';
import '../domain/entities.dart';

/// Authentification locale (sans Supabase) : compte stocké sur l'appareil,
/// mot de passe salé et haché avec PBKDF2-HMAC-SHA256, session persistée dans
/// le stockage sécurisé.
class LocalAuthRepository implements AuthRepository {
  final AppDatabase _db;
  final KeyValueStore _store;
  final _controller = StreamController<AppUser?>.broadcast();

  static const _sessionKey = 'local_session_user_id';
  static const _iterations = 12000;

  LocalAuthRepository(this._db, this._store);

  @override
  AuthMode get mode => AuthMode.local;

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield await currentUser();
    yield* _controller.stream;
  }

  @override
  Future<AppUser?> currentUser() async {
    final userId = await _store.read(_sessionKey);
    if (userId == null) return null;
    final account = await (_db.select(_db.localAccounts)
          ..where((t) => t.id.equals(userId)))
        .getSingleOrNull();
    if (account == null) {
      await _store.delete(_sessionKey);
      return null;
    }
    return _accountToUser(account);
  }

  AppUser _accountToUser(LocalAccount account) => AppUser(
        id: account.id,
        email: account.email,
        fullName: account.fullName,
        phone: account.phone,
      );

  String _normalizeEmail(String email) => email.trim().toLowerCase();

  @override
  Future<AuthResult> signUp({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async {
    final normalized = _normalizeEmail(email);
    if (fullName.trim().isEmpty) {
      throw const AuthFailure('Le nom complet est obligatoire.');
    }
    if (password.length < 6) {
      throw const AuthFailure('Le mot de passe doit contenir au moins 6 caractères.');
    }
    final existing = await (_db.select(_db.localAccounts)
          ..where((t) => t.email.equals(normalized)))
        .getSingleOrNull();
    if (existing != null) {
      throw const AuthFailure('Un compte existe déjà avec cette adresse e-mail.');
    }

    final now = toIsoUtc(DateTime.now());
    final id = IdGenerator.newId();
    final salt = _generateSalt();
    final hash = _hashPassword(password, salt);
    await _db.transaction(() async {
      await _db.into(_db.localAccounts).insert(LocalAccountsCompanion.insert(
            id: id,
            email: normalized,
            passwordHash: hash,
            salt: salt,
            fullName: fullName.trim(),
            phone: Value(_emptyToNull(phone)),
            createdAt: now,
            updatedAt: now,
          ));
      await _db.into(_db.profiles).insertOnConflictUpdate(ProfilesCompanion(
            id: Value(id),
            fullName: Value(fullName.trim()),
            phone: Value(_emptyToNull(phone)),
            email: Value(normalized),
            createdAt: Value(now),
            updatedAt: Value(now),
          ));
    });
    await _store.write(_sessionKey, id);
    final user = AppUser(
      id: id,
      email: normalized,
      fullName: fullName.trim(),
      phone: _emptyToNull(phone),
    );
    _controller.add(user);
    return AuthResult(user: user);
  }

  @override
  Future<AuthResult> signIn({required String email, required String password}) async {
    final normalized = _normalizeEmail(email);
    final account = await (_db.select(_db.localAccounts)
          ..where((t) => t.email.equals(normalized)))
        .getSingleOrNull();
    if (account == null) {
      throw const AuthFailure('Adresse e-mail ou mot de passe incorrect.');
    }
    final hash = _hashPassword(password, account.salt);
    if (!_constantTimeEquals(hash, account.passwordHash)) {
      throw const AuthFailure('Adresse e-mail ou mot de passe incorrect.');
    }
    await _store.write(_sessionKey, account.id);
    final user = _accountToUser(account);
    _controller.add(user);
    return AuthResult(user: user);
  }

  @override
  Future<void> signOut() async {
    await _store.delete(_sessionKey);
    _controller.add(null);
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    final normalized = _normalizeEmail(email);
    final account = await (_db.select(_db.localAccounts)
          ..where((t) => t.email.equals(normalized)))
        .getSingleOrNull();
    if (account == null) {
      throw const AuthFailure('Aucun compte local ne correspond à cette adresse e-mail.');
    }
    // En mode local il n'y a pas d'e-mail : la réinitialisation se fait
    // directement depuis l'écran « Mot de passe oublié ».
  }

  @override
  Future<void> resetLocalPassword({
    required String email,
    required String newPassword,
  }) async {
    final normalized = _normalizeEmail(email);
    if (newPassword.length < 6) {
      throw const AuthFailure('Le mot de passe doit contenir au moins 6 caractères.');
    }
    final account = await (_db.select(_db.localAccounts)
          ..where((t) => t.email.equals(normalized)))
        .getSingleOrNull();
    if (account == null) {
      throw const AuthFailure('Aucun compte local ne correspond à cette adresse e-mail.');
    }
    final salt = _generateSalt();
    final hash = _hashPassword(newPassword, salt);
    await (_db.update(_db.localAccounts)..where((t) => t.id.equals(account.id))).write(
      LocalAccountsCompanion(
        passwordHash: Value(hash),
        salt: Value(salt),
        updatedAt: Value(toIsoUtc(DateTime.now())),
      ),
    );
  }

  @override
  Future<void> updateProfile({
    required String userId,
    required String fullName,
    String? phone,
  }) async {
    if (fullName.trim().isEmpty) {
      throw const AuthFailure('Le nom complet est obligatoire.');
    }
    final now = toIsoUtc(DateTime.now());
    await _db.transaction(() async {
      await (_db.update(_db.localAccounts)..where((t) => t.id.equals(userId))).write(
        LocalAccountsCompanion(
          fullName: Value(fullName.trim()),
          phone: Value(_emptyToNull(phone)),
          updatedAt: Value(now),
        ),
      );
      final existing = await (_db.select(_db.profiles)
            ..where((t) => t.id.equals(userId)))
          .getSingleOrNull();
      if (existing != null) {
        await (_db.update(_db.profiles)..where((t) => t.id.equals(userId))).write(
          ProfilesCompanion(
            fullName: Value(fullName.trim()),
            phone: Value(_emptyToNull(phone)),
            updatedAt: Value(now),
          ),
        );
      }
    });
    final account = await (_db.select(_db.localAccounts)
          ..where((t) => t.id.equals(userId)))
        .getSingleOrNull();
    if (account != null) _controller.add(_accountToUser(account));
  }

  String? _emptyToNull(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static String _generateSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64UrlEncode(bytes);
  }

  static String _hashPassword(String password, String salt) {
    final saltBytes = base64Url.decode(salt);
    final hmac = Hmac(sha256, utf8.encode(password));
    // PBKDF2-HMAC-SHA256, un seul bloc de 32 octets.
    var block = Uint8List.fromList([...saltBytes, 0, 0, 0, 1]);
    var u = hmac.convert(block).bytes;
    final result = Uint8List.fromList(u);
    for (var i = 1; i < _iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < result.length; j++) {
        result[j] ^= u[j];
      }
    }
    return base64UrlEncode(result);
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  Future<void> dispose() => _controller.close();
}

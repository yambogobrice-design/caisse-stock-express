import 'entities.dart';

/// Contrat d'authentification. Deux implémentations :
/// - [SupabaseAuthRepository] lorsque Supabase est configuré ;
/// - [LocalAuthRepository] en mode local autonome (aucun backend requis).
abstract class AuthRepository {
  AuthMode get mode;

  /// Émet l'utilisateur courant à chaque changement de session.
  Stream<AppUser?> authStateChanges();

  Future<AppUser?> currentUser();

  Future<AuthResult> signUp({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  });

  Future<AuthResult> signIn({required String email, required String password});

  Future<void> signOut();

  /// Envoie un e-mail de réinitialisation (mode Supabase) ou indique comment
  /// procéder localement.
  Future<void> sendPasswordReset(String email);

  /// Mode local uniquement : définit un nouveau mot de passe pour le compte.
  Future<void> resetLocalPassword({required String email, required String newPassword});

  Future<void> updateProfile({required String userId, required String fullName, String? phone});
}

/// Contrat de gestion des boutiques (multi-boutiques).
abstract class ShopRepository {
  Stream<List<Shop>> watchShops(String userId);
  Future<List<Shop>> getShops(String userId);
  Future<Shop?> getById(String shopId);

  Future<Shop> createShop({
    required String ownerId,
    required String name,
    String? address,
    String? phone,
  });

  Future<Shop> updateShop({
    required Shop shop,
    required String name,
    String? address,
    String? phone,
    required bool allowNegativeStock,
  });

  Future<String?> getActiveShopId();
  Future<void> setActiveShopId(String? shopId);
}

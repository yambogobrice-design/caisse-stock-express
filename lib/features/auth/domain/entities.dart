// Entités du domaine liées à l'identité, aux boutiques et à l'authentification.

class AppUser {
  final String id;
  final String email;
  final String fullName;
  final String? phone;

  const AppUser({
    required this.id,
    required this.email,
    required this.fullName,
    this.phone,
  });

  AppUser copyWith({String? fullName, String? phone}) => AppUser(
        id: id,
        email: email,
        fullName: fullName ?? this.fullName,
        phone: phone ?? this.phone,
      );
}

class Shop {
  final String id;
  final String ownerId;
  final String name;
  final String? address;
  final String? phone;
  final String currency;
  final bool allowNegativeStock;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const Shop({
    required this.id,
    required this.ownerId,
    required this.name,
    this.address,
    this.phone,
    this.currency = 'FCFA',
    this.allowNegativeStock = false,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  Shop copyWith({
    String? name,
    String? address,
    String? phone,
    String? currency,
    bool? allowNegativeStock,
    String? updatedAt,
    String? deletedAt,
  }) =>
      Shop(
        id: id,
        ownerId: ownerId,
        name: name ?? this.name,
        address: address ?? this.address,
        phone: phone ?? this.phone,
        currency: currency ?? this.currency,
        allowNegativeStock: allowNegativeStock ?? this.allowNegativeStock,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt ?? this.deletedAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'owner_id': ownerId,
        'name': name,
        'address': address,
        'phone': phone,
        'currency': currency,
        'allow_negative_stock': allowNegativeStock,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class ShopMember {
  final String id;
  final String shopId;
  final String userId;
  final String role;
  final String createdAt;
  final String updatedAt;

  const ShopMember({
    required this.id,
    required this.shopId,
    required this.userId,
    required this.role,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'user_id': userId,
        'role': role,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

enum AuthMode { local, supabase }

class AuthResult {
  final AppUser user;
  final bool requiresEmailConfirmation;

  const AuthResult({required this.user, this.requiresEmailConfirmation = false});
}

import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart'
    hide Shop, ShopMember, ExpenseCategory;
import '../../../core/database/mappers.dart';
import '../../../core/database/sync_writer.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/id_generator.dart';
import '../../../core/services/key_value_store.dart';
import '../../../core/utils/date_ranges.dart';
import '../../expenses/domain/entities.dart' show ExpenseCategory;
import '../domain/auth_repository.dart';
import '../domain/entities.dart';

class ShopRepositoryImpl implements ShopRepository {
  final AppDatabase _db;
  final SyncEnqueuer _sync;
  final KeyValueStore _store;

  static const _activeShopKey = 'active_shop_id';

  static const defaultProductCategories = [
    'Général',
    'Alimentation',
    'Boissons',
    'Cosmétiques',
    'Vêtements',
    'Électronique',
  ];

  static const defaultExpenseCategories = [
    'Marchandises',
    'Loyer',
    'Transport',
    'Électricité',
    'Eau',
    'Salaires',
    'Autres',
  ];

  ShopRepositoryImpl(this._db, this._sync, this._store);

  @override
  Stream<List<Shop>> watchShops(String userId) {
    return (_db.select(_db.shops)
          ..where((t) => t.ownerId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .watch()
        .map((rows) => rows.map((row) => row.toEntity()).toList());
  }

  @override
  Future<List<Shop>> getShops(String userId) async {
    final rows = await (_db.select(_db.shops)
          ..where((t) => t.ownerId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
    return rows.map((row) => row.toEntity()).toList();
  }

  @override
  Future<Shop?> getById(String shopId) async {
    final row = await (_db.select(_db.shops)..where((t) => t.id.equals(shopId)))
        .getSingleOrNull();
    return row?.toEntity();
  }

  @override
  Future<Shop> createShop({
    required String ownerId,
    required String name,
    String? address,
    String? phone,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw const ValidationFailure('Le nom de la boutique est obligatoire.');
    }
    final now = DateTime.now();
    final iso = toIsoUtc(now);
    final shopId = IdGenerator.newId();
    final shop = Shop(
      id: shopId,
      ownerId: ownerId,
      name: trimmedName,
      address: _clean(address),
      phone: _clean(phone),
      createdAt: iso,
      updatedAt: iso,
    );
    final member = ShopMember(
      id: IdGenerator.newId(),
      shopId: shopId,
      userId: ownerId,
      role: ShopRoles.owner,
      createdAt: iso,
      updatedAt: iso,
    );

    await _db.transaction(() async {
      await _db.into(_db.shops).insert(ShopsCompanion.insert(
            id: shop.id,
            ownerId: shop.ownerId,
            name: shop.name,
            address: Value(shop.address),
            phone: Value(shop.phone),
            createdAt: iso,
            updatedAt: iso,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.shop,
        entityId: shop.id,
        shopId: shop.id,
        payload: shop.toJson(),
      );
      await _db.into(_db.shopMembers).insert(ShopMembersCompanion.insert(
            id: member.id,
            shopId: member.shopId,
            userId: member.userId,
            role: member.role,
            createdAt: iso,
            updatedAt: iso,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.shopMember,
        entityId: member.id,
        shopId: shop.id,
        payload: member.toJson(),
      );
      for (final categoryName in defaultProductCategories) {
        final category = Category(
          id: IdGenerator.newId(),
          shopId: shopId,
          name: categoryName,
          createdAt: iso,
          updatedAt: iso,
        );
        await _db.into(_db.categories).insert(CategoriesCompanion.insert(
              id: category.id,
              shopId: shopId,
              name: category.name,
              createdAt: iso,
              updatedAt: iso,
            ));
        await _sync.enqueueUpsert(
          entityType: EntityTypes.category,
          entityId: category.id,
          shopId: shopId,
          payload: category.toJson(),
        );
      }
      for (final categoryName in defaultExpenseCategories) {
        final category = ExpenseCategory(
          id: IdGenerator.newId(),
          shopId: shopId,
          name: categoryName,
          createdAt: iso,
          updatedAt: iso,
        );
        await _db.into(_db.expenseCategories).insert(ExpenseCategoriesCompanion.insert(
              id: category.id,
              shopId: shopId,
              name: category.name,
              createdAt: iso,
              updatedAt: iso,
            ));
        await _sync.enqueueUpsert(
          entityType: EntityTypes.expenseCategory,
          entityId: category.id,
          shopId: shopId,
          payload: category.toJson(),
        );
      }
    });
    return shop;
  }

  @override
  Future<Shop> updateShop({
    required Shop shop,
    required String name,
    String? address,
    String? phone,
    required bool allowNegativeStock,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw const ValidationFailure('Le nom de la boutique est obligatoire.');
    }
    final updated = shop.copyWith(
      name: trimmedName,
      address: _clean(address),
      phone: _clean(phone),
      allowNegativeStock: allowNegativeStock,
      updatedAt: toIsoUtc(DateTime.now()),
    );
    await _db.transaction(() async {
      await (_db.update(_db.shops)..where((t) => t.id.equals(shop.id))).write(
        ShopsCompanion(
          name: Value(updated.name),
          address: Value(updated.address),
          phone: Value(updated.phone),
          allowNegativeStock: Value(updated.allowNegativeStock),
          updatedAt: Value(updated.updatedAt),
        ),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.shop,
        entityId: updated.id,
        shopId: updated.id,
        payload: updated.toJson(),
      );
    });
    return updated;
  }

  @override
  Future<String?> getActiveShopId() => _store.read(_activeShopKey);

  @override
  Future<void> setActiveShopId(String? shopId) async {
    if (shopId == null) {
      await _store.delete(_activeShopKey);
    } else {
      await _store.write(_activeShopKey, shopId);
    }
  }

  String? _clean(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}

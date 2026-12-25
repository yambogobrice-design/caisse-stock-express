import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart' hide Product, Category;
import '../../../core/database/mappers.dart';
import '../../../core/database/sync_writer.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/id_generator.dart';
import '../../../core/utils/date_ranges.dart';
import '../domain/entities.dart';
import '../domain/product_repository.dart';

class ProductRepositoryImpl implements ProductRepository {
  final AppDatabase _db;
  final SyncEnqueuer _sync;

  ProductRepositoryImpl(this._db, this._sync);

  @override
  Stream<List<Product>> watchProducts(
    String shopId, {
    String? categoryId,
    String query = '',
    bool includeArchived = false,
  }) {
    final where = StringBuffer('shop_id = ? AND deleted_at IS NULL');
    final variables = <Variable<Object>>[Variable.withString(shopId)];
    if (!includeArchived) {
      where.write(' AND archived = 0');
    }
    if (categoryId != null) {
      where.write(' AND category_id = ?');
      variables.add(Variable.withString(categoryId));
    }
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      where.write(
          " AND (lower(name) LIKE ? ESCAPE '\\' OR lower(COALESCE(reference, '')) LIKE ? ESCAPE '\\')");
      final pattern = '%${q.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
      variables..add(Variable.withString(pattern))..add(Variable.withString(pattern));
    }
    return _db
        .customSelect(
          'SELECT * FROM products WHERE $where ORDER BY name COLLATE NOCASE',
          variables: variables,
          readsFrom: {_db.products},
        )
        .watch()
        .map((rows) => rows.map((row) => _db.products.map(row.data).toEntity()).toList());
  }

  @override
  Stream<List<Category>> watchCategories(String shopId) {
    return (_db.select(_db.categories)
          ..where((t) => t.shopId.equals(shopId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch()
        .map((rows) => rows.map((row) => row.toEntity()).toList());
  }

  @override
  Future<Product?> getProduct(String id) async {
    final row = await (_db.select(_db.products)
          ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .getSingleOrNull();
    return row?.toEntity();
  }

  @override
  Future<List<Product>> getProducts(String shopId, {bool includeArchived = false}) async {
    final rows = await (_db.select(_db.products)
          ..where((t) =>
              t.shopId.equals(shopId) &
              t.deletedAt.isNull() &
              (includeArchived ? const Constant(true) : t.archived.equals(false)))
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
    return rows.map((row) => row.toEntity()).toList();
  }

  @override
  Future<Product> createProduct({
    required String shopId,
    String? categoryId,
    required String name,
    String? reference,
    String? description,
    String? imagePath,
    required int purchasePrice,
    required int salePrice,
    required int initialStock,
    required int alertThreshold,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const ValidationFailure('Le nom du produit est obligatoire.');
    }
    if (purchasePrice < 0 || salePrice < 0) {
      throw const ValidationFailure('Les prix ne peuvent pas être négatifs.');
    }
    if (initialStock < 0) {
      throw const ValidationFailure('La quantité initiale ne peut pas être négative.');
    }
    if (alertThreshold < 0) {
      throw const ValidationFailure("Le seuil d'alerte ne peut pas être négatif.");
    }
    final cleanRef = _clean(reference);
    if (cleanRef != null) {
      await _ensureUniqueReference(shopId, cleanRef);
    }
    final now = toIsoUtc(DateTime.now());
    final product = Product(
      id: IdGenerator.newId(),
      shopId: shopId,
      categoryId: categoryId,
      name: cleanName,
      reference: cleanRef,
      description: _clean(description),
      imagePath: _clean(imagePath),
      purchasePrice: purchasePrice,
      salePrice: salePrice,
      stockQty: initialStock,
      alertThreshold: alertThreshold,
      archived: false,
      createdAt: now,
      updatedAt: now,
    );

    await _db.transaction(() async {
      await _db.into(_db.products).insert(ProductsCompanion.insert(
            id: product.id,
            shopId: product.shopId,
            categoryId: Value(product.categoryId),
            name: product.name,
            reference: Value(product.reference),
            description: Value(product.description),
            imagePath: Value(product.imagePath),
            purchasePrice: Value(product.purchasePrice),
            salePrice: Value(product.salePrice),
            stockQty: Value(product.stockQty),
            alertThreshold: Value(product.alertThreshold),
            archived: const Value(false),
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.product,
        entityId: product.id,
        shopId: shopId,
        payload: product.toJson(),
      );
      if (initialStock > 0) {
        await _insertMovement(
          shopId: shopId,
          productId: product.id,
          type: StockMovementTypes.initial,
          quantityChange: initialStock,
          note: 'Stock initial',
          now: now,
        );
      }
    });
    return product;
  }

  @override
  Future<Product> updateProduct({
    required Product product,
    String? categoryId,
    required String name,
    String? reference,
    String? description,
    String? imagePath,
    required int purchasePrice,
    required int salePrice,
    required int alertThreshold,
  }) async {
    final existing = await getProduct(product.id);
    if (existing == null) {
      throw const NotFoundFailure('Produit introuvable.');
    }
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const ValidationFailure('Le nom du produit est obligatoire.');
    }
    if (purchasePrice < 0 || salePrice < 0) {
      throw const ValidationFailure('Les prix ne peuvent pas être négatifs.');
    }
    if (alertThreshold < 0) {
      throw const ValidationFailure("Le seuil d'alerte ne peut pas être négatif.");
    }
    final cleanRef = _clean(reference);
    if (cleanRef != null) {
      await _ensureUniqueReference(product.shopId, cleanRef, excludeId: product.id);
    }
    final updated = existing.copyWith(
      categoryId: categoryId,
      clearCategory: categoryId == null,
      name: cleanName,
      reference: cleanRef,
      clearReference: cleanRef == null,
      description: _clean(description),
      imagePath: _clean(imagePath) ?? existing.imagePath,
      purchasePrice: purchasePrice,
      salePrice: salePrice,
      alertThreshold: alertThreshold,
      updatedAt: toIsoUtc(DateTime.now()),
    );
    await _db.transaction(() async {
      await (_db.update(_db.products)..where((t) => t.id.equals(product.id))).write(
        ProductsCompanion(
          categoryId: Value(updated.categoryId),
          name: Value(updated.name),
          reference: Value(updated.reference),
          description: Value(updated.description),
          imagePath: Value(updated.imagePath),
          purchasePrice: Value(updated.purchasePrice),
          salePrice: Value(updated.salePrice),
          alertThreshold: Value(updated.alertThreshold),
          updatedAt: Value(updated.updatedAt),
        ),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.product,
        entityId: updated.id,
        shopId: updated.shopId,
        payload: updated.toJson(),
      );
    });
    return updated;
  }

  @override
  Future<void> setArchived(String productId, bool archived) async {
    final product = await getProduct(productId);
    if (product == null) throw const NotFoundFailure('Produit introuvable.');
    final updated = product.copyWith(
      archived: archived,
      updatedAt: toIsoUtc(DateTime.now()),
    );
    await _db.transaction(() async {
      await (_db.update(_db.products)..where((t) => t.id.equals(productId))).write(
        ProductsCompanion(
          archived: Value(archived),
          updatedAt: Value(updated.updatedAt),
        ),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.product,
        entityId: updated.id,
        shopId: updated.shopId,
        payload: updated.toJson(),
      );
    });
  }

  @override
  Future<void> deleteProduct(String productId) async {
    final product = await getProduct(productId);
    if (product == null) throw const NotFoundFailure('Produit introuvable.');
    final now = toIsoUtc(DateTime.now());
    final deleted = product.copyWith(updatedAt: now, deletedAt: now);
    await _db.transaction(() async {
      await (_db.update(_db.products)..where((t) => t.id.equals(productId))).write(
        ProductsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.product,
        entityId: deleted.id,
        shopId: deleted.shopId,
        payload: deleted.toJson(),
      );
    });
  }

  @override
  Future<Category> createCategory(String shopId, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) {
      throw const ValidationFailure('Le nom de la catégorie est obligatoire.');
    }
    final existing = await (_db.select(_db.categories)
          ..where((t) =>
              t.shopId.equals(shopId) &
              t.deletedAt.isNull() &
              t.name.lower().equals(clean.toLowerCase())))
        .getSingleOrNull();
    if (existing != null) {
      throw const ValidationFailure('Cette catégorie existe déjà.');
    }
    final now = toIsoUtc(DateTime.now());
    final category = Category(
      id: IdGenerator.newId(),
      shopId: shopId,
      name: clean,
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await _db.into(_db.categories).insert(CategoriesCompanion.insert(
            id: category.id,
            shopId: shopId,
            name: category.name,
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.category,
        entityId: category.id,
        shopId: shopId,
        payload: category.toJson(),
      );
    });
    return category;
  }

  @override
  Future<Category> renameCategory(String categoryId, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) {
      throw const ValidationFailure('Le nom de la catégorie est obligatoire.');
    }
    final row = await (_db.select(_db.categories)
          ..where((t) => t.id.equals(categoryId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) throw const NotFoundFailure('Catégorie introuvable.');
    final duplicate = await (_db.select(_db.categories)
          ..where((t) =>
              t.shopId.equals(row.shopId) &
              t.deletedAt.isNull() &
              t.id.equals(categoryId).not() &
              t.name.lower().equals(clean.toLowerCase())))
        .getSingleOrNull();
    if (duplicate != null) {
      throw const ValidationFailure('Cette catégorie existe déjà.');
    }
    final updated = row.toEntity().copyWith(
          name: clean,
          updatedAt: toIsoUtc(DateTime.now()),
        );
    await _db.transaction(() async {
      await (_db.update(_db.categories)..where((t) => t.id.equals(categoryId))).write(
        CategoriesCompanion(
          name: Value(updated.name),
          updatedAt: Value(updated.updatedAt),
        ),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.category,
        entityId: updated.id,
        shopId: updated.shopId,
        payload: updated.toJson(),
      );
    });
    return updated;
  }

  @override
  Future<void> deleteCategory(String categoryId) async {
    final row = await (_db.select(_db.categories)
          ..where((t) => t.id.equals(categoryId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) throw const NotFoundFailure('Catégorie introuvable.');
    final now = toIsoUtc(DateTime.now());
    final updated = Category(
      id: row.id,
      shopId: row.shopId,
      name: row.name,
      createdAt: row.createdAt,
      updatedAt: now,
      deletedAt: now,
    );
    await _db.transaction(() async {
      await (_db.update(_db.categories)..where((t) => t.id.equals(categoryId))).write(
        CategoriesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.category,
        entityId: updated.id,
        shopId: updated.shopId,
        payload: updated.toJson(),
      );
    });
  }

  Future<void> _ensureUniqueReference(String shopId, String reference, {String? excludeId}) async {
    final rows = await (_db.select(_db.products)
          ..where((t) =>
              t.shopId.equals(shopId) &
              t.deletedAt.isNull() &
              t.reference.isNotNull()))
        .get();
    final lower = reference.toLowerCase();
    final duplicate = rows.any((row) =>
        row.id != excludeId && (row.reference ?? '').trim().toLowerCase() == lower);
    if (duplicate) {
      throw const ValidationFailure(
        'Un autre produit utilise déjà cette référence ou ce code-barres.',
      );
    }
  }

  Future<void> _insertMovement({
    required String shopId,
    required String productId,
    required String type,
    required int quantityChange,
    String? note,
    required String now,
  }) async {
    final movement = StockMovement(
      id: IdGenerator.newId(),
      shopId: shopId,
      productId: productId,
      type: type,
      quantityChange: quantityChange,
      referenceType: 'product',
      referenceId: productId,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
    await _db.into(_db.stockMovements).insert(StockMovementsCompanion.insert(
          id: movement.id,
          shopId: shopId,
          productId: productId,
          type: type,
          quantityChange: quantityChange,
          referenceType: Value(movement.referenceType),
          referenceId: Value(movement.referenceId),
          note: Value(movement.note),
          createdAt: now,
          updatedAt: now,
        ));
    await _sync.enqueueUpsert(
      entityType: EntityTypes.stockMovement,
      entityId: movement.id,
      shopId: shopId,
      payload: movement.toJson(),
    );
  }

  String? _clean(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}

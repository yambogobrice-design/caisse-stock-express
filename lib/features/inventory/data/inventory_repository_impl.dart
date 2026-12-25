import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/mappers.dart';
import '../../../core/database/sync_writer.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/id_generator.dart';
import '../../../core/utils/date_ranges.dart';
import '../domain/entities.dart' as d;
import '../domain/inventory_repository.dart';

class InventoryRepositoryImpl implements InventoryRepository {
  final AppDatabase _db;
  final SyncEnqueuer _sync;

  InventoryRepositoryImpl(this._db, this._sync);

  @override
  Stream<List<d.StockMovement>> watchMovements(
    String shopId, {
    String? productId,
    int limit = 200,
  }) {
    final query = _db.select(_db.stockMovements)
      ..where((t) => t.shopId.equals(shopId))
      ..orderBy([
        (t) => OrderingTerm.desc(t.createdAt),
        (t) => OrderingTerm.desc(t.id),
      ])
      ..limit(limit);
    if (productId != null) {
      query.where((t) => t.productId.equals(productId));
    }
    return query.watch().map((rows) => rows.map((row) => row.toEntity()).toList());
  }

  @override
  Future<void> recordEntry({
    required String shopId,
    required String productId,
    required int quantity,
    String? note,
  }) async {
    if (quantity <= 0) {
      throw const ValidationFailure("La quantité d'entrée doit être supérieure à 0.");
    }
    await _applyMovement(
      shopId: shopId,
      productId: productId,
      type: StockMovementTypes.entry,
      quantityChange: quantity,
      note: _clean(note) ?? 'Réapprovisionnement',
    );
  }

  @override
  Future<void> recordExit({
    required String shopId,
    required String productId,
    required int quantity,
    String? note,
  }) async {
    if (quantity <= 0) {
      throw const ValidationFailure('La quantité de sortie doit être supérieure à 0.');
    }
    await _applyMovement(
      shopId: shopId,
      productId: productId,
      type: StockMovementTypes.exit,
      quantityChange: -quantity,
      note: _clean(note) ?? 'Sortie manuelle',
    );
  }

  @override
  Future<void> adjustStock({
    required String shopId,
    required String productId,
    required int newQuantity,
    String? note,
  }) async {
    if (newQuantity < 0) {
      throw const ValidationFailure('La quantité ajustée ne peut pas être négative.');
    }
    final product = await _getProductRow(productId);
    if (product == null) throw const NotFoundFailure('Produit introuvable.');
    final delta = newQuantity - product.stockQty;
    if (delta == 0) {
      throw ValidationFailure(
        'Le stock de « ${product.name} » est déjà de ${product.stockQty}.',
      );
    }
    await _applyMovement(
      shopId: shopId,
      productId: productId,
      type: StockMovementTypes.adjustment,
      quantityChange: delta,
      note: _clean(note) ?? 'Ajustement inventaire',
    );
  }

  Future<void> _applyMovement({
    required String shopId,
    required String productId,
    required String type,
    required int quantityChange,
    required String note,
  }) async {
    await _db.transaction(() async {
      final product = await _getProductRow(productId);
      if (product == null || product.shopId != shopId) {
        throw const NotFoundFailure('Produit introuvable.');
      }
      final newStock = product.stockQty + quantityChange;
      if (newStock < 0) {
        final shop = await (_db.select(_db.shops)..where((t) => t.id.equals(shopId)))
            .getSingleOrNull();
        final allowNegative = shop?.allowNegativeStock ?? false;
        if (!allowNegative) {
          throw InsufficientStockFailure(
            productName: product.name,
            available: product.stockQty,
            requested: quantityChange.abs(),
          );
        }
      }
      final now = toIsoUtc(DateTime.now());
      final updatedProduct = product.toEntity().copyWith(
            stockQty: newStock,
            updatedAt: now,
          );
      await (_db.update(_db.products)..where((t) => t.id.equals(productId))).write(
        ProductsCompanion(
          stockQty: Value(newStock),
          updatedAt: Value(now),
        ),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.product,
        entityId: productId,
        shopId: shopId,
        payload: updatedProduct.toJson(),
      );
      final movement = d.StockMovement(
        id: IdGenerator.newId(),
        shopId: shopId,
        productId: productId,
        type: type,
        quantityChange: quantityChange,
        referenceType: 'manual',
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
            referenceType: const Value('manual'),
            note: Value(note),
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.stockMovement,
        entityId: movement.id,
        shopId: shopId,
        payload: movement.toJson(),
      );
    });
  }

  Future<Product?> _getProductRow(String productId) {
    return (_db.select(_db.products)
          ..where((t) => t.id.equals(productId) & t.deletedAt.isNull()))
        .getSingleOrNull();
  }

  String? _clean(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}


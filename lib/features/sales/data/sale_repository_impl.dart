import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart' hide StockMovement, Debt;
import '../../../core/database/mappers.dart';
import '../../../core/database/sync_writer.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/id_generator.dart';
import '../../../core/utils/date_ranges.dart';
import '../../customers/domain/entities.dart' show Debt;
import '../../inventory/domain/entities.dart' show StockMovement;
import '../domain/entities.dart' as d;
import '../domain/sale_repository.dart';

class SaleRepositoryImpl implements SaleRepository {
  final AppDatabase _db;
  final SyncEnqueuer _sync;

  SaleRepositoryImpl(this._db, this._sync);

  @override
  Future<d.Sale> createSale(d.CreateSaleRequest request) async {
    if (request.lines.isEmpty) {
      throw const ValidationFailure('Le panier est vide.');
    }
    return _db.transaction(() async {
      final now = DateTime.now();
      final iso = toIsoUtc(now);
      final shop = await (_db.select(_db.shops)
            ..where((t) => t.id.equals(request.shopId) & t.deletedAt.isNull()))
          .getSingleOrNull();
      if (shop == null) throw const NotFoundFailure('Boutique introuvable.');

      final seen = <String>{};
      final computed = <_ComputedLine>[];
      var subtotal = 0;
      for (final line in request.lines) {
        if (!seen.add(line.productId)) {
          throw const ValidationFailure(
            'Un même produit apparaît plusieurs fois dans le panier.',
          );
        }
        final product = await (_db.select(_db.products)
              ..where((t) => t.id.equals(line.productId) & t.deletedAt.isNull()))
            .getSingleOrNull();
        if (product == null) {
          throw const NotFoundFailure('Un produit du panier est introuvable.');
        }
        if (product.archived) {
          throw ValidationFailure(
            '« ${product.name} » est archivé et ne peut plus être vendu.',
          );
        }
        if (line.quantity <= 0) {
          throw ValidationFailure('Quantité invalide pour « ${product.name} ».');
        }
        final gross = product.salePrice * line.quantity;
        if (line.discount < 0 || line.discount > gross) {
          throw ValidationFailure('Réduction invalide pour « ${product.name} ».');
        }
        final lineTotal = gross - line.discount;
        subtotal += lineTotal;
        computed.add(_ComputedLine(product, line.quantity, line.discount, lineTotal));
      }

      if (request.globalDiscount < 0 || request.globalDiscount > subtotal) {
        throw const ValidationFailure('La réduction globale est invalide.');
      }
      final total = subtotal - request.globalDiscount;

      // Contrôle du stock avant toute écriture.
      for (final line in computed) {
        if (line.product.stockQty < line.quantity && !shop.allowNegativeStock) {
          throw InsufficientStockFailure(
            productName: line.product.name,
            available: line.product.stockQty,
            requested: line.quantity,
          );
        }
      }

      var tendered = 0;
      final validPayments = <d.SalePaymentInput>[];
      for (final payment in request.payments) {
        if (payment.amount <= 0) continue;
        if (payment.method != PaymentMethods.cash &&
            payment.method != PaymentMethods.mobileMoney) {
          throw const ValidationFailure('Moyen de paiement non pris en charge.');
        }
        tendered += payment.amount;
        validPayments.add(payment);
      }
      if (total == 0 && tendered > 0) {
        throw const ValidationFailure('Le total est nul : aucun paiement n’est requis.');
      }
      if (total > 0 && tendered == 0 && request.customerId == null) {
        throw const ValidationFailure(
          'Aucun paiement reçu : sélectionnez un client pour une vente à crédit.',
        );
      }
      final change = tendered > total ? tendered - total : 0;
      final amountPaid = tendered - change;
      final credit = total - amountPaid;

      if (credit > 0) {
        final customer = await (_db.select(_db.customers)
              ..where((t) =>
                  t.id.equals(request.customerId ?? '') & t.deletedAt.isNull()))
            .getSingleOrNull();
        if (customer == null) {
          throw const ValidationFailure(
            'Sélectionnez un client pour une vente à crédit.',
          );
        }
      }

      final methods = validPayments.map((p) => p.method).toSet();
      final String paymentMethod;
      if (credit > 0 && amountPaid == 0) {
        paymentMethod = SalePaymentMethods.credit;
      } else if (credit > 0) {
        paymentMethod = SalePaymentMethods.mixed;
      } else if (methods.length > 1) {
        paymentMethod = SalePaymentMethods.mixed;
      } else if (methods.length == 1) {
        paymentMethod = methods.first;
      } else {
        paymentMethod = SalePaymentMethods.cash;
      }

      // Numéro de reçu séquentiel par boutique et par jour.
      final dayKey =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
      final seqKey = 'receipt:${request.shopId}:$dayKey';
      final seqRow = await (_db.select(_db.sequences)
            ..where((t) => t.id.equals(seqKey)))
          .getSingleOrNull();
      final nextSeq = (seqRow?.value ?? 0) + 1;
      await _db.into(_db.sequences).insertOnConflictUpdate(
            SequencesCompanion(id: Value(seqKey), value: Value(nextSeq)),
          );
      final receiptNumber = 'V-$dayKey-${nextSeq.toString().padLeft(4, '0')}';

      final sale = d.Sale(
        id: IdGenerator.newId(),
        shopId: request.shopId,
        receiptNumber: receiptNumber,
        customerId: request.customerId,
        userId: request.userId,
        subtotal: subtotal,
        discount: request.globalDiscount,
        total: total,
        amountPaid: amountPaid,
        changeGiven: change,
        paymentMethod: paymentMethod,
        status: SaleStatus.completed,
        note: _clean(request.note),
        saleDate: iso,
        createdAt: iso,
        updatedAt: iso,
      );
      await _db.into(_db.sales).insert(SalesCompanion.insert(
            id: sale.id,
            shopId: sale.shopId,
            receiptNumber: sale.receiptNumber,
            customerId: Value(sale.customerId),
            userId: Value(sale.userId),
            subtotal: sale.subtotal,
            discount: Value(sale.discount),
            total: sale.total,
            amountPaid: Value(sale.amountPaid),
            changeGiven: Value(sale.changeGiven),
            paymentMethod: sale.paymentMethod,
            status: sale.status,
            note: Value(sale.note),
            saleDate: sale.saleDate,
            createdAt: iso,
            updatedAt: iso,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.sale,
        entityId: sale.id,
        shopId: sale.shopId,
        payload: sale.toJson(),
      );

      for (final line in computed) {
        final item = d.SaleItem(
          id: IdGenerator.newId(),
          shopId: request.shopId,
          saleId: sale.id,
          productId: line.product.id,
          productName: line.product.name,
          quantity: line.quantity,
          unitPrice: line.product.salePrice,
          purchasePrice: line.product.purchasePrice,
          discount: line.discount,
          lineTotal: line.lineTotal,
          createdAt: iso,
          updatedAt: iso,
        );
        await _db.into(_db.saleItems).insert(SaleItemsCompanion.insert(
              id: item.id,
              shopId: item.shopId,
              saleId: item.saleId,
              productId: item.productId,
              productName: item.productName,
              quantity: item.quantity,
              unitPrice: item.unitPrice,
              purchasePrice: item.purchasePrice,
              discount: Value(item.discount),
              lineTotal: item.lineTotal,
              createdAt: iso,
              updatedAt: iso,
            ));
        await _sync.enqueueUpsert(
          entityType: EntityTypes.saleItem,
          entityId: item.id,
          shopId: sale.shopId,
          payload: item.toJson(),
        );

        final newStock = line.product.stockQty - line.quantity;
        final updatedProduct = line.product.toEntity().copyWith(
              stockQty: newStock,
              updatedAt: iso,
            );
        await (_db.update(_db.products)
              ..where((t) => t.id.equals(line.product.id)))
            .write(ProductsCompanion(
          stockQty: Value(newStock),
          updatedAt: Value(iso),
        ));
        await _sync.enqueueUpsert(
          entityType: EntityTypes.product,
          entityId: line.product.id,
          shopId: sale.shopId,
          payload: updatedProduct.toJson(),
        );

        final movement = StockMovement(
          id: IdGenerator.newId(),
          shopId: sale.shopId,
          productId: line.product.id,
          type: StockMovementTypes.sale,
          quantityChange: -line.quantity,
          referenceType: 'sale',
          referenceId: sale.id,
          note: 'Vente ${sale.receiptNumber}',
          createdAt: iso,
          updatedAt: iso,
        );
        await _db.into(_db.stockMovements).insert(StockMovementsCompanion.insert(
              id: movement.id,
              shopId: movement.shopId,
              productId: movement.productId,
              type: movement.type,
              quantityChange: movement.quantityChange,
              referenceType: Value(movement.referenceType),
              referenceId: Value(movement.referenceId),
              note: Value(movement.note),
              createdAt: iso,
              updatedAt: iso,
            ));
        await _sync.enqueueUpsert(
          entityType: EntityTypes.stockMovement,
          entityId: movement.id,
          shopId: sale.shopId,
          payload: movement.toJson(),
        );
      }

      for (final input in validPayments) {
        final payment = d.Payment(
          id: IdGenerator.newId(),
          shopId: sale.shopId,
          saleId: sale.id,
          method: input.method,
          amount: input.amount,
          reference: _clean(input.reference),
          paidAt: iso,
          createdAt: iso,
          updatedAt: iso,
        );
        await _db.into(_db.payments).insert(PaymentsCompanion.insert(
              id: payment.id,
              shopId: payment.shopId,
              saleId: payment.saleId,
              method: payment.method,
              amount: payment.amount,
              reference: Value(payment.reference),
              paidAt: iso,
              createdAt: iso,
              updatedAt: iso,
            ));
        await _sync.enqueueUpsert(
          entityType: EntityTypes.payment,
          entityId: payment.id,
          shopId: sale.shopId,
          payload: payment.toJson(),
        );
      }

      if (credit > 0) {
        final debt = Debt(
          id: IdGenerator.newId(),
          shopId: sale.shopId,
          customerId: request.customerId!,
          saleId: sale.id,
          principal: credit,
          remaining: credit,
          status: DebtStatus.open,
          note: 'Crédit vente ${sale.receiptNumber}',
          createdAt: iso,
          updatedAt: iso,
        );
        await _db.into(_db.debts).insert(DebtsCompanion.insert(
              id: debt.id,
              shopId: debt.shopId,
              customerId: debt.customerId,
              saleId: Value(debt.saleId),
              principal: debt.principal,
              remaining: debt.remaining,
              status: debt.status,
              note: Value(debt.note),
              createdAt: iso,
              updatedAt: iso,
            ));
        await _sync.enqueueUpsert(
          entityType: EntityTypes.debt,
          entityId: debt.id,
          shopId: sale.shopId,
          payload: debt.toJson(),
        );
      }

      return sale;
    });
  }

  @override
  Future<void> cancelSale(String saleId, {String? reason}) async {
    await _db.transaction(() async {
      final saleRow = await (_db.select(_db.sales)
            ..where((t) => t.id.equals(saleId) & t.deletedAt.isNull()))
          .getSingleOrNull();
      if (saleRow == null) throw const NotFoundFailure('Vente introuvable.');
      if (saleRow.status == SaleStatus.cancelled) {
        throw const ValidationFailure('Cette vente est déjà annulée.');
      }
      final iso = toIsoUtc(DateTime.now());

      final debtRows = await (_db.select(_db.debts)
            ..where((t) => t.saleId.equals(saleId) & t.deletedAt.isNull()))
          .get();
      for (final debtRow in debtRows) {
        if (debtRow.status == DebtStatus.cancelled) continue;
        if (debtRow.remaining != debtRow.principal) {
          throw const ValidationFailure(
            'Cette vente à crédit a déjà reçu des remboursements. '
            'Remboursez ou ajustez le crédit avant de l’annuler.',
          );
        }
        final cancelledDebt = debtRow.toEntity().copyWith(
              status: DebtStatus.cancelled,
              updatedAt: iso,
            );
        await (_db.update(_db.debts)..where((t) => t.id.equals(debtRow.id))).write(
          DebtsCompanion(status: Value(DebtStatus.cancelled), updatedAt: Value(iso)),
        );
        await _sync.enqueueUpsert(
          entityType: EntityTypes.debt,
          entityId: debtRow.id,
          shopId: saleRow.shopId,
          payload: cancelledDebt.toJson(),
        );
      }

      final cancelledSale = saleRow.toEntity().copyWith(
            status: SaleStatus.cancelled,
            updatedAt: iso,
            note: _clean(reason) == null
                ? saleRow.note
                : '${saleRow.note ?? ''}${saleRow.note == null ? '' : ' • '}Annulée : ${reason!.trim()}',
          );
      await (_db.update(_db.sales)..where((t) => t.id.equals(saleId))).write(
        SalesCompanion(
          status: const Value(SaleStatus.cancelled),
          note: Value(cancelledSale.note),
          updatedAt: Value(iso),
        ),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.sale,
        entityId: saleId,
        shopId: saleRow.shopId,
        payload: cancelledSale.toJson(),
      );

      final itemRows = await (_db.select(_db.saleItems)
            ..where((t) => t.saleId.equals(saleId)))
          .get();
      for (final item in itemRows) {
        final productRow = await (_db.select(_db.products)
              ..where((t) => t.id.equals(item.productId) & t.deletedAt.isNull()))
            .getSingleOrNull();
        if (productRow != null) {
          final restoredStock = productRow.stockQty + item.quantity;
          final restoredProduct = productRow.toEntity().copyWith(
                stockQty: restoredStock,
                updatedAt: iso,
              );
          await (_db.update(_db.products)
                ..where((t) => t.id.equals(item.productId)))
              .write(ProductsCompanion(
            stockQty: Value(restoredStock),
            updatedAt: Value(iso),
          ));
          await _sync.enqueueUpsert(
            entityType: EntityTypes.product,
            entityId: item.productId,
            shopId: saleRow.shopId,
            payload: restoredProduct.toJson(),
          );
        }
        final movement = StockMovement(
          id: IdGenerator.newId(),
          shopId: saleRow.shopId,
          productId: item.productId,
          type: StockMovementTypes.saleCancel,
          quantityChange: item.quantity,
          referenceType: 'sale',
          referenceId: saleId,
          note: 'Annulation vente ${saleRow.receiptNumber}',
          createdAt: iso,
          updatedAt: iso,
        );
        await _db.into(_db.stockMovements).insert(StockMovementsCompanion.insert(
              id: movement.id,
              shopId: movement.shopId,
              productId: movement.productId,
              type: movement.type,
              quantityChange: movement.quantityChange,
              referenceType: Value(movement.referenceType),
              referenceId: Value(movement.referenceId),
              note: Value(movement.note),
              createdAt: iso,
              updatedAt: iso,
            ));
        await _sync.enqueueUpsert(
          entityType: EntityTypes.stockMovement,
          entityId: movement.id,
          shopId: saleRow.shopId,
          payload: movement.toJson(),
        );
      }
    });
  }

  @override
  Stream<List<d.Sale>> watchSales(
    String shopId, {
    DatePeriod? period,
    String query = '',
  }) {
    final where = StringBuffer('shop_id = ? AND deleted_at IS NULL');
    final variables = <Variable<Object>>[Variable.withString(shopId)];
    if (period != null) {
      where.write(' AND sale_date >= ? AND sale_date < ?');
      variables
        ..add(Variable.withString(period.startIso))
        ..add(Variable.withString(period.endIso));
    }
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      where.write(
          " AND (lower(receipt_number) LIKE ? ESCAPE '\\' OR lower(COALESCE(note, '')) LIKE ? ESCAPE '\\')");
      final pattern = '%${q.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
      variables..add(Variable.withString(pattern))..add(Variable.withString(pattern));
    }
    return _db
        .customSelect(
          'SELECT * FROM sales WHERE $where ORDER BY sale_date DESC',
          variables: variables,
          readsFrom: {_db.sales},
        )
        .watch()
        .map((rows) => rows.map((row) => _db.sales.map(row.data).toEntity()).toList());
  }

  @override
  Future<d.Sale?> getSale(String saleId) async {
    final row = await (_db.select(_db.sales)
          ..where((t) => t.id.equals(saleId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    return row?.toEntity();
  }

  @override
  Future<d.SaleDetails?> getSaleDetails(String saleId) async {
    final row = await (_db.select(_db.sales)
          ..where((t) => t.id.equals(saleId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) return null;
    final itemRows = await (_db.select(_db.saleItems)
          ..where((t) => t.saleId.equals(saleId)))
        .get();
    final paymentRows = await (_db.select(_db.payments)
          ..where((t) => t.saleId.equals(saleId)))
        .get();
    return d.SaleDetails(
      sale: row.toEntity(),
      items: itemRows.map((r) => r.toEntity()).toList(),
      payments: paymentRows.map((r) => r.toEntity()).toList(),
    );
  }

  @override
  Future<List<d.SaleDetails>> getSalesDetails(String shopId, {DatePeriod? period}) async {
    final saleWhere = StringBuffer('shop_id = ? AND deleted_at IS NULL');
    final saleVars = <Variable<Object>>[Variable.withString(shopId)];
    if (period != null) {
      saleWhere.write(' AND sale_date >= ? AND sale_date < ?');
      saleVars
        ..add(Variable.withString(period.startIso))
        ..add(Variable.withString(period.endIso));
    }
    final saleRows = await _db.customSelect(
      'SELECT * FROM sales WHERE $saleWhere ORDER BY sale_date ASC',
      variables: saleVars,
      readsFrom: {_db.sales},
    ).get();
    if (saleRows.isEmpty) return const [];

    final itemWhere = StringBuffer('s.shop_id = ? AND s.deleted_at IS NULL');
    final itemVars = <Variable<Object>>[Variable.withString(shopId)];
    if (period != null) {
      itemWhere.write(' AND s.sale_date >= ? AND s.sale_date < ?');
      itemVars
        ..add(Variable.withString(period.startIso))
        ..add(Variable.withString(period.endIso));
    }
    final itemRows = await _db.customSelect(
      'SELECT si.* FROM sale_items si INNER JOIN sales s ON s.id = si.sale_id WHERE $itemWhere ORDER BY s.sale_date ASC',
      variables: itemVars,
      readsFrom: {_db.saleItems, _db.sales},
    ).get();
    final paymentRows = await _db.customSelect(
      'SELECT p.* FROM payments p INNER JOIN sales s ON s.id = p.sale_id WHERE $itemWhere ORDER BY s.sale_date ASC',
      variables: itemVars,
      readsFrom: {_db.payments, _db.sales},
    ).get();

    final itemsBySale = <String, List<d.SaleItem>>{};
    for (final row in itemRows) {
      final item = _db.saleItems.map(row.data).toEntity();
      itemsBySale.putIfAbsent(item.saleId, () => []).add(item);
    }
    final paymentsBySale = <String, List<d.Payment>>{};
    for (final row in paymentRows) {
      final payment = _db.payments.map(row.data).toEntity();
      paymentsBySale.putIfAbsent(payment.saleId, () => []).add(payment);
    }

    return saleRows.map((row) {
      final sale = _db.sales.map(row.data).toEntity();
      return d.SaleDetails(
        sale: sale,
        items: itemsBySale[sale.id] ?? const [],
        payments: paymentsBySale[sale.id] ?? const [],
      );
    }).toList();
  }

  String? _clean(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}

class _ComputedLine {
  final Product product;
  final int quantity;
  final int discount;
  final int lineTotal;

  const _ComputedLine(this.product, this.quantity, this.discount, this.lineTotal);
}

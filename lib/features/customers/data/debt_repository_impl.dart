import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/mappers.dart';
import '../../../core/database/sync_writer.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/id_generator.dart';
import '../../../core/utils/date_ranges.dart';
import '../../../core/utils/formatters.dart';
import '../domain/customer_repository.dart';
import '../domain/entities.dart' as d;

class DebtRepositoryImpl implements DebtRepository {
  final AppDatabase _db;
  final SyncEnqueuer _sync;

  DebtRepositoryImpl(this._db, this._sync);

  @override
  Stream<List<d.Debt>> watchDebts(
    String shopId, {
    String? customerId,
    bool onlyOpen = false,
  }) {
    final where = StringBuffer('shop_id = ? AND deleted_at IS NULL');
    final variables = <Variable<Object>>[Variable.withString(shopId)];
    if (customerId != null) {
      where.write(' AND customer_id = ?');
      variables.add(Variable.withString(customerId));
    }
    if (onlyOpen) {
      where.write(" AND status = 'open' AND remaining > 0");
    }
    return _db
        .customSelect(
          'SELECT * FROM debts WHERE $where ORDER BY created_at DESC',
          variables: variables,
          readsFrom: {_db.debts},
        )
        .watch()
        .map((rows) => rows.map((row) => _db.debts.map(row.data).toEntity()).toList());
  }

  @override
  Future<d.Debt?> getDebt(String debtId) async {
    final row = await (_db.select(_db.debts)
          ..where((t) => t.id.equals(debtId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    return row?.toEntity();
  }

  @override
  Stream<List<d.DebtPayment>> watchPayments(String debtId) {
    return (_db.select(_db.debtPayments)
          ..where((t) => t.debtId.equals(debtId))
          ..orderBy([(t) => OrderingTerm.desc(t.paidAt)]))
        .watch()
        .map((rows) =>
            rows.map((row) => row.toEntity()).toList());
  }

  @override
  Future<d.Debt> createDebt({
    required String shopId,
    required String customerId,
    required int principal,
    String? note,
  }) async {
    if (principal <= 0) {
      throw const ValidationFailure('Le montant du crédit doit être supérieur à 0.');
    }
    final customer = await (_db.select(_db.customers)
          ..where((t) => t.id.equals(customerId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (customer == null) {
      throw const NotFoundFailure('Client introuvable.');
    }
    final now = toIsoUtc(DateTime.now());
    final debt = d.Debt(
      id: IdGenerator.newId(),
      shopId: shopId,
      customerId: customerId,
      principal: principal,
      remaining: principal,
      status: DebtStatus.open,
      note: _clean(note),
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await _db.into(_db.debts).insert(DebtsCompanion.insert(
            id: debt.id,
            shopId: shopId,
            customerId: customerId,
            principal: principal,
            remaining: principal,
            status: DebtStatus.open,
            note: Value(debt.note),
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.debt,
        entityId: debt.id,
        shopId: shopId,
        payload: debt.toJson(),
      );
    });
    return debt;
  }

  @override
  Future<d.DebtPayment> recordPayment({
    required String debtId,
    required int amount,
    required String method,
    String? note,
    DateTime? paidAt,
  }) async {
    if (amount <= 0) {
      throw const ValidationFailure('Le montant du remboursement doit être supérieur à 0.');
    }
    if (method != PaymentMethods.cash && method != PaymentMethods.mobileMoney) {
      throw const ValidationFailure('Moyen de paiement non pris en charge.');
    }
    return _db.transaction(() async {
      final row = await (_db.select(_db.debts)
            ..where((t) => t.id.equals(debtId) & t.deletedAt.isNull()))
          .getSingleOrNull();
      if (row == null) throw const NotFoundFailure('Crédit introuvable.');
      if (row.status != DebtStatus.open || row.remaining <= 0) {
        throw const ValidationFailure('Ce crédit est déjà soldé.');
      }
      if (amount > row.remaining) {
        throw ValidationFailure(
          'Le montant dépasse le solde restant (${formatMoney(row.remaining)}).',
        );
      }
      final now = toIsoUtc(DateTime.now());
      final newRemaining = row.remaining - amount;
      final newStatus = newRemaining == 0 ? DebtStatus.paid : DebtStatus.open;
      final payment = d.DebtPayment(
        id: IdGenerator.newId(),
        shopId: row.shopId,
        debtId: debtId,
        amount: amount,
        method: method,
        note: _clean(note),
        paidAt: toIsoUtc(paidAt ?? DateTime.now()),
        createdAt: now,
        updatedAt: now,
      );
      final updatedDebt = row.toEntity().copyWith(
            remaining: newRemaining,
            status: newStatus,
            updatedAt: now,
          );
      await _db.into(_db.debtPayments).insert(DebtPaymentsCompanion.insert(
            id: payment.id,
            shopId: payment.shopId,
            debtId: debtId,
            amount: amount,
            method: method,
            note: Value(payment.note),
            paidAt: payment.paidAt,
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.debtPayment,
        entityId: payment.id,
        shopId: payment.shopId,
        payload: payment.toJson(),
      );
      await (_db.update(_db.debts)..where((t) => t.id.equals(debtId))).write(
        DebtsCompanion(
          remaining: Value(newRemaining),
          status: Value(newStatus),
          updatedAt: Value(now),
        ),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.debt,
        entityId: debtId,
        shopId: row.shopId,
        payload: updatedDebt.toJson(),
      );
      return payment;
    });
  }

  static const _summarySql = '''
SELECT
  (SELECT COALESCE(SUM(principal), 0) FROM debts WHERE shop_id = ? AND deleted_at IS NULL AND status != 'cancelled') AS total_principal,
  (SELECT COALESCE(SUM(remaining), 0) FROM debts WHERE shop_id = ? AND deleted_at IS NULL AND status = 'open') AS total_remaining,
  (SELECT COALESCE(SUM(principal - remaining), 0) FROM debts WHERE shop_id = ? AND deleted_at IS NULL AND status != 'cancelled') AS total_repaid,
  (SELECT COUNT(*) FROM debts WHERE shop_id = ? AND deleted_at IS NULL AND status = 'open' AND remaining > 0) AS open_count,
  (SELECT COUNT(DISTINCT customer_id) FROM debts WHERE shop_id = ? AND deleted_at IS NULL AND status = 'open' AND remaining > 0) AS debtor_count
''';

  List<Variable<Object>> _summaryVars(String shopId) =>
      List.generate(5, (_) => Variable.withString(shopId));

  d.DebtSummary _mapSummary(QueryRow row) => d.DebtSummary(
        totalPrincipal: row.read<int>('total_principal'),
        totalRemaining: row.read<int>('total_remaining'),
        totalRepaid: row.read<int>('total_repaid'),
        openDebtsCount: row.read<int>('open_count'),
        debtorCount: row.read<int>('debtor_count'),
      );

  @override
  Stream<d.DebtSummary> watchSummary(String shopId) {
    return _db
        .customSelect(
          _summarySql,
          variables: _summaryVars(shopId),
          readsFrom: {_db.debts},
        )
        .watchSingle()
        .map(_mapSummary);
  }

  @override
  Future<d.DebtSummary> getSummary(String shopId) async {
    final row = await _db
        .customSelect(
          _summarySql,
          variables: _summaryVars(shopId),
          readsFrom: {_db.debts},
        )
        .getSingle();
    return _mapSummary(row);
  }

  String? _clean(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}

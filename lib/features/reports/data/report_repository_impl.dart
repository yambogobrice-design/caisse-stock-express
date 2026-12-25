import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart' hide Shop;
import '../../../core/database/mappers.dart';
import '../../../core/utils/date_ranges.dart';
import '../../auth/domain/entities.dart';
import '../../cash_register/domain/cash_register_repository.dart';
import '../../products/domain/product_repository.dart';
import '../../sales/domain/sale_repository.dart';
import '../../tontines/domain/tontine_repository.dart';
import '../domain/entities.dart';
import '../domain/report_calculator.dart';
import '../domain/report_repository.dart';

class ReportRepositoryImpl implements ReportRepository {
  final AppDatabase _db;
  final SaleRepository _sales;
  final ProductRepository _products;
  final TontineRepository _tontines;
  final CashRegisterRepository _cashRegister;

  ReportRepositoryImpl({
    required this._db,
    required this._sales,
    required this._products,
    required this._tontines,
    required this._cashRegister,
  });

  @override
  Future<ReportBundle> buildReport({
    required Shop shop,
    required DatePeriod period,
    DateTime? now,
  }) async {
    final generatedAt = now ?? DateTime.now();
    final from = period.startIso;
    final to = period.endIso;

    final salesDetails = await _sales.getSalesDetails(shop.id, period: period);

    final expenseRows = await _db.customSelect(
      'SELECT * FROM expenses WHERE shop_id = ? AND deleted_at IS NULL AND spent_at >= ? AND spent_at < ? ORDER BY spent_at DESC',
      variables: [
        Variable.withString(shop.id),
        Variable.withString(from),
        Variable.withString(to),
      ],
      readsFrom: {_db.expenses},
    ).get();
    final expenses =
        expenseRows.map((r) => _db.expenses.map(r.data).toEntity()).toList();

    final incomeRows = await _db.customSelect(
      'SELECT * FROM income_transactions WHERE shop_id = ? AND deleted_at IS NULL AND received_at >= ? AND received_at < ? ORDER BY received_at DESC',
      variables: [
        Variable.withString(shop.id),
        Variable.withString(from),
        Variable.withString(to),
      ],
      readsFrom: {_db.incomeTransactions},
    ).get();
    final incomes = incomeRows
        .map((r) => _db.incomeTransactions.map(r.data).toEntity())
        .toList();

    final debtCollectedRow = await _db.customSelect(
      'SELECT COALESCE(SUM(amount), 0) AS total FROM debt_payments WHERE shop_id = ? AND paid_at >= ? AND paid_at < ?',
      variables: [
        Variable.withString(shop.id),
        Variable.withString(from),
        Variable.withString(to),
      ],
    ).getSingle();
    final debtsCollected = debtCollectedRow.read<int>('total');

    final cashFlow = await _cashRegister.getCashFlow(
      shop.id,
      from: period.start,
      to: period.end,
    );

    final products = await _products.getProducts(shop.id);
    final customerRows = await (_db.select(_db.customers)
          ..where((t) => t.shopId.equals(shop.id) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
    final customersList =
        customerRows.map((r) => r.toEntity()).toList();
    final debtRows = await (_db.select(_db.debts)
          ..where((t) =>
              t.shopId.equals(shop.id) &
              t.deletedAt.isNull() &
              t.status.equals('open') &
              t.remaining.isBiggerThanValue(0))
          ..orderBy([(t) => OrderingTerm.desc(t.remaining)]))
        .get();
    final openDebts = debtRows.map((r) => r.toEntity()).toList();

    final tontineRows = await (_db.select(_db.tontines)
          ..where((t) => t.shopId.equals(shop.id) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
    final tontineReports = <TontineReport>[];
    for (final row in tontineRows) {
      tontineReports.add(await _tontines.getReport(row.id, asOf: generatedAt));
    }

    final summary = FinancialCalculator.summarize(
      salesDetails: salesDetails,
      debtPaymentsCollected: debtsCollected,
      expenses: expenses,
      incomes: incomes,
    );

    return ReportBundle(
      shop: shop,
      period: period,
      generatedAt: generatedAt,
      summary: summary,
      cashFlow: cashFlow,
      salesDetails: salesDetails,
      expenses: expenses,
      incomes: incomes,
      products: products,
      openDebts: openDebts,
      customers: customersList,
      tontines: tontineReports,
    );
  }
}

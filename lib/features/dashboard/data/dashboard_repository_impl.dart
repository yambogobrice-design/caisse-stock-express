import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/mappers.dart';
import '../../../core/utils/date_ranges.dart';
import '../../../core/utils/formatters.dart';
import '../../cash_register/domain/cash_register_repository.dart';
import '../domain/dashboard_repository.dart';
import '../domain/entities.dart';

class DashboardRepositoryImpl implements DashboardRepository {
  final AppDatabase _db;
  final CashRegisterRepository _cashRegister;

  DashboardRepositoryImpl(this._db, this._cashRegister);

  @override
  Future<DashboardStats> getStats(String shopId, DatePeriod period) async {
    final from = period.startIso;
    final to = period.endIso;

    final salesAgg = await _db.customSelect(
      "SELECT COUNT(*) AS cnt, COALESCE(SUM(total), 0) AS revenue FROM sales WHERE shop_id = ? AND deleted_at IS NULL AND status = 'completed' AND sale_date >= ? AND sale_date < ?",
      variables: [
        Variable.withString(shopId),
        Variable.withString(from),
        Variable.withString(to),
      ],
    ).getSingle();
    final salesCount = salesAgg.read<int>('cnt');
    final revenue = salesAgg.read<int>('revenue');

    final cogsRow = await _db.customSelect(
      "SELECT COALESCE(SUM(si.purchase_price * si.quantity), 0) AS cogs FROM sale_items si INNER JOIN sales s ON s.id = si.sale_id WHERE s.shop_id = ? AND s.deleted_at IS NULL AND s.status = 'completed' AND s.sale_date >= ? AND s.sale_date < ?",
      variables: [
        Variable.withString(shopId),
        Variable.withString(from),
        Variable.withString(to),
      ],
    ).getSingle();
    final cogs = cogsRow.read<int>('cogs');

    final expensesRow = await _db.customSelect(
      'SELECT COALESCE(SUM(amount), 0) AS total FROM expenses WHERE shop_id = ? AND deleted_at IS NULL AND spent_at >= ? AND spent_at < ?',
      variables: [
        Variable.withString(shopId),
        Variable.withString(from),
        Variable.withString(to),
      ],
    ).getSingle();
    final expenses = expensesRow.read<int>('total');

    final otherIncomeRow = await _db.customSelect(
      'SELECT COALESCE(SUM(amount), 0) AS total FROM income_transactions WHERE shop_id = ? AND deleted_at IS NULL AND received_at >= ? AND received_at < ?',
      variables: [
        Variable.withString(shopId),
        Variable.withString(from),
        Variable.withString(to),
      ],
    ).getSingle();
    final otherIncome = otherIncomeRow.read<int>('total');

    final productRow = await _db.customSelect(
      'SELECT COUNT(*) AS total, COALESCE(SUM(CASE WHEN stock_qty <= 0 THEN 1 ELSE 0 END), 0) AS out_count, COALESCE(SUM(CASE WHEN stock_qty > 0 AND stock_qty <= alert_threshold THEN 1 ELSE 0 END), 0) AS low_count FROM products WHERE shop_id = ? AND deleted_at IS NULL AND archived = 0',
      variables: [Variable.withString(shopId)],
    ).getSingle();

    final creditRow = await _db.customSelect(
      "SELECT COALESCE(SUM(remaining), 0) AS total FROM debts WHERE shop_id = ? AND deleted_at IS NULL AND status = 'open'",
      variables: [Variable.withString(shopId)],
    ).getSingle();

    final cashBalance = await _cashRegister.getGlobalBalance(shopId);

    final seriesRows = await _db.customSelect(
      "SELECT sale_date, total FROM sales WHERE shop_id = ? AND deleted_at IS NULL AND status = 'completed' AND sale_date >= ? AND sale_date < ? ORDER BY sale_date ASC",
      variables: [
        Variable.withString(shopId),
        Variable.withString(from),
        Variable.withString(to),
      ],
    ).get();
    final byDay = <String, List<int>>{};
    for (final row in seriesRows) {
      final date = DateTime.parse(row.read<String>('sale_date')).toLocal();
      final key = formatDateOnly(date);
      final bucket = byDay.putIfAbsent(key, () => [0, 0]);
      bucket[0] += row.read<int>('total');
      bucket[1] += 1;
    }
    final series = period.days.map((day) {
      final bucket = byDay[formatDateOnly(day)];
      return DailySalesPoint(
        day: day,
        revenue: bucket?[0] ?? 0,
        salesCount: bucket?[1] ?? 0,
      );
    }).toList();

    final topRows = await _db.customSelect(
      "SELECT si.product_id, si.product_name, SUM(si.quantity) AS qty, COALESCE(SUM(si.line_total), 0) AS revenue FROM sale_items si INNER JOIN sales s ON s.id = si.sale_id WHERE s.shop_id = ? AND s.deleted_at IS NULL AND s.status = 'completed' AND s.sale_date >= ? AND s.sale_date < ? GROUP BY si.product_id, si.product_name ORDER BY qty DESC, revenue DESC LIMIT 5",
      variables: [
        Variable.withString(shopId),
        Variable.withString(from),
        Variable.withString(to),
      ],
    ).get();
    final topProducts = topRows
        .map((row) => TopProduct(
              productId: row.read<String>('product_id'),
              name: row.read<String>('product_name'),
              quantity: row.read<int>('qty'),
              revenue: row.read<int>('revenue'),
            ))
        .toList();

    final recentRows = await (_db.select(_db.sales)
          ..where((t) => t.shopId.equals(shopId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.saleDate)])
          ..limit(5))
        .get();

    return DashboardStats(
      revenue: revenue,
      expenses: expenses,
      cogs: cogs,
      otherIncome: otherIncome,
      netProfit: revenue - cogs + otherIncome - expenses,
      cashBalance: cashBalance,
      salesCount: salesCount,
      productCount: productRow.read<int>('total'),
      outOfStockCount: productRow.read<int>('out_count'),
      lowStockCount: productRow.read<int>('low_count'),
      creditOutstanding: creditRow.read<int>('total'),
      recentSales: recentRows.map((row) => row.toEntity()).toList(),
      salesSeries: series,
      topProducts: topProducts,
    );
  }
}

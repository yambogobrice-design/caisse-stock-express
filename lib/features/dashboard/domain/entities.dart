import '../../sales/domain/entities.dart';

class DailySalesPoint {
  final DateTime day;
  final int revenue;
  final int salesCount;

  const DailySalesPoint({
    required this.day,
    required this.revenue,
    required this.salesCount,
  });
}

class TopProduct {
  final String productId;
  final String name;
  final int quantity;
  final int revenue;

  const TopProduct({
    required this.productId,
    required this.name,
    required this.quantity,
    required this.revenue,
  });
}

/// Indicateurs réels du tableau de bord pour une période donnée.
class DashboardStats {
  final int revenue;
  final int expenses;
  final int cogs;
  final int otherIncome;
  final int netProfit;
  final int cashBalance;
  final int salesCount;
  final int productCount;
  final int outOfStockCount;
  final int lowStockCount;
  final int creditOutstanding;
  final List<Sale> recentSales;
  final List<DailySalesPoint> salesSeries;
  final List<TopProduct> topProducts;

  const DashboardStats({
    required this.revenue,
    required this.expenses,
    required this.cogs,
    required this.otherIncome,
    required this.netProfit,
    required this.cashBalance,
    required this.salesCount,
    required this.productCount,
    required this.outOfStockCount,
    required this.lowStockCount,
    required this.creditOutstanding,
    required this.recentSales,
    required this.salesSeries,
    required this.topProducts,
  });

  int get grossMargin => revenue - cogs;
}

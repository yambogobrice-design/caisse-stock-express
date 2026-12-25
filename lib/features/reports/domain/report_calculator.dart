import '../../expenses/domain/entities.dart';
import '../../sales/domain/entities.dart';
import 'entities.dart';

/// Calculs financiers purs (sans base de données) pour les rapports et tests.
class FinancialCalculator {
  static FinancialSummary summarize({
    required List<SaleDetails> salesDetails,
    required int debtPaymentsCollected,
    required List<Expense> expenses,
    required List<IncomeTransaction> incomes,
  }) {
    var revenue = 0;
    var cogs = 0;
    var salesCollected = 0;
    var salesCount = 0;

    for (final details in salesDetails) {
      final sale = details.sale;
      if (sale.isCancelled) continue;
      salesCount++;
      revenue += sale.total;
      salesCollected += sale.amountPaid;
      for (final item in details.items) {
        cogs += item.costTotal;
      }
    }

    final totalExpenses = expenses.fold<int>(0, (sum, e) => sum + e.amount);
    final totalOtherIncome = incomes.fold<int>(0, (sum, i) => sum + i.amount);
    final grossMargin = revenue - cogs;
    final netProfit = grossMargin + totalOtherIncome - totalExpenses;

    return FinancialSummary(
      revenue: revenue,
      cogs: cogs,
      grossMargin: grossMargin,
      expenses: totalExpenses,
      otherIncome: totalOtherIncome,
      netProfit: netProfit,
      salesCollected: salesCollected,
      debtsCollected: debtPaymentsCollected,
      totalCollected: salesCollected + debtPaymentsCollected + totalOtherIncome,
      creditGranted: revenue - salesCollected,
      salesCount: salesCount,
    );
  }
}

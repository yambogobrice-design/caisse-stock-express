import '../../../core/utils/date_ranges.dart';
import '../../auth/domain/entities.dart';
import '../../cash_register/domain/entities.dart';
import '../../customers/domain/entities.dart';
import '../../expenses/domain/entities.dart';
import '../../products/domain/entities.dart';
import '../../sales/domain/entities.dart';
import '../../tontines/domain/tontine_repository.dart';

/// Synthèse financière : le chiffre d'affaires n'est jamais confondu avec le
/// bénéfice ni avec les encaissements.
class FinancialSummary {
  /// Chiffre d'affaires : total des ventes terminées (base facturation).
  final int revenue;

  /// Coût des marchandises vendues (prix d'achat × quantités vendues).
  final int cogs;

  /// Marge brute = chiffre d'affaires - coût des marchandises vendues.
  final int grossMargin;

  /// Dépenses de la période.
  final int expenses;

  /// Recettes diverses hors ventes.
  final int otherIncome;

  /// Bénéfice net estimé = marge brute + recettes diverses - dépenses.
  final int netProfit;

  /// Montant encaissé immédiatement sur les ventes (hors crédit).
  final int salesCollected;

  /// Remboursements de crédits encaissés sur la période.
  final int debtsCollected;

  /// Encaissements totaux = ventes encaissées + remboursements + recettes diverses.
  final int totalCollected;

  /// Crédits accordés sur la période (ventes non payées).
  final int creditGranted;

  final int salesCount;

  const FinancialSummary({
    required this.revenue,
    required this.cogs,
    required this.grossMargin,
    required this.expenses,
    required this.otherIncome,
    required this.netProfit,
    required this.salesCollected,
    required this.debtsCollected,
    required this.totalCollected,
    required this.creditGranted,
    required this.salesCount,
  });
}

class ReportBundle {
  final Shop shop;
  final DatePeriod period;
  final DateTime generatedAt;
  final FinancialSummary summary;
  final CashFlow cashFlow;
  final List<SaleDetails> salesDetails;
  final List<Expense> expenses;
  final List<IncomeTransaction> incomes;
  final List<Product> products;
  final List<Debt> openDebts;
  final List<Customer> customers;
  final List<TontineReport> tontines;

  const ReportBundle({
    required this.shop,
    required this.period,
    required this.generatedAt,
    required this.summary,
    required this.cashFlow,
    required this.salesDetails,
    required this.expenses,
    required this.incomes,
    required this.products,
    required this.openDebts,
    required this.customers,
    required this.tontines,
  });
}

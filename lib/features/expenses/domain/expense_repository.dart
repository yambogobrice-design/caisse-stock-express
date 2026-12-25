import '../../../core/utils/date_ranges.dart';
import 'entities.dart';

abstract class ExpenseRepository {
  Stream<List<ExpenseCategory>> watchCategories(String shopId);
  Future<List<ExpenseCategory>> getCategories(String shopId);
  Future<ExpenseCategory> createCategory({required String shopId, required String name});
  Future<void> deleteCategory(String categoryId);

  Stream<List<Expense>> watchExpenses(String shopId, {DatePeriod? period});
  Future<Expense> createExpense({
    required String shopId,
    String? categoryId,
    required String label,
    required int amount,
    required String method,
    required DateTime spentAt,
  });

  Future<void> deleteExpense(String expenseId);

  Stream<List<IncomeTransaction>> watchIncomes(String shopId, {DatePeriod? period});
  Future<IncomeTransaction> createIncome({
    required String shopId,
    required String source,
    String? category,
    required int amount,
    required String method,
    String? note,
    required DateTime receivedAt,
  });

  Future<void> deleteIncome(String incomeId);
}

abstract class BudgetRepository {
  Stream<List<Budget>> watchBudgets(String shopId);

  /// Budgets avec le montant dépensé sur la période (mois) demandée.
  Stream<List<BudgetProgress>> watchBudgetProgress(String shopId, DatePeriod period);

  Future<Budget> setBudget({
    required String shopId,
    String? categoryId,
    required int amount,
    required DateTime startDate,
  });

  Future<void> deleteBudget(String budgetId);
}

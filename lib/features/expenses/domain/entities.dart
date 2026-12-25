class ExpenseCategory {
  final String id;
  final String shopId;
  final String name;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const ExpenseCategory({
    required this.id,
    required this.shopId,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'name': name,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class Expense {
  final String id;
  final String shopId;
  final String? categoryId;
  final String label;
  final int amount;
  final String method;
  final String spentAt;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const Expense({
    required this.id,
    required this.shopId,
    this.categoryId,
    required this.label,
    required this.amount,
    required this.method,
    required this.spentAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'category_id': categoryId,
        'label': label,
        'amount': amount,
        'method': method,
        'spent_at': spentAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

/// Recette diverse encaissée en dehors des ventes (apport, loyer perçu...).
/// Séparée des ventes pour ne jamais compter deux fois le chiffre d'affaires.
class IncomeTransaction {
  final String id;
  final String shopId;
  final String source;
  final String? category;
  final int amount;
  final String method;
  final String? note;
  final String receivedAt;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const IncomeTransaction({
    required this.id,
    required this.shopId,
    required this.source,
    this.category,
    required this.amount,
    required this.method,
    this.note,
    required this.receivedAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'source': source,
        'category': category,
        'amount': amount,
        'method': method,
        'note': note,
        'received_at': receivedAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class Budget {
  final String id;
  final String shopId;
  final String? categoryId;
  final int amount;

  /// `monthly` (mensuel) — extensible.
  final String period;
  final String startDate;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const Budget({
    required this.id,
    required this.shopId,
    this.categoryId,
    required this.amount,
    this.period = 'monthly',
    required this.startDate,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'category_id': categoryId,
        'amount': amount,
        'period': period,
        'start_date': startDate,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

/// Budget avec consommation sur un mois donné.
class BudgetProgress {
  final Budget budget;
  final String categoryName;
  final int spent;

  const BudgetProgress({
    required this.budget,
    required this.categoryName,
    required this.spent,
  });

  int get remaining => budget.amount - spent;
  double get ratio => budget.amount <= 0 ? 0 : spent / budget.amount;
  bool get exceeded => spent > budget.amount;
}

import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart' hide Budget;
import '../../../core/database/mappers.dart';
import '../../../core/database/sync_writer.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/id_generator.dart';
import '../../../core/utils/date_ranges.dart';
import '../../../core/utils/formatters.dart';
import '../domain/entities.dart';
import '../domain/expense_repository.dart';

class BudgetRepositoryImpl implements BudgetRepository {
  final AppDatabase _db;
  final SyncEnqueuer _sync;

  BudgetRepositoryImpl(this._db, this._sync);

  @override
  Stream<List<Budget>> watchBudgets(String shopId) {
    return (_db.select(_db.budgets)
          ..where((t) => t.shopId.equals(shopId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch()
        .map((rows) => rows.map((row) => row.toEntity()).toList());
  }

  @override
  Stream<List<BudgetProgress>> watchBudgetProgress(String shopId, DatePeriod period) {
    return _db
        .customSelect(
          '''
SELECT b.*, COALESCE(c.name, 'Toutes catégories') AS category_name,
  COALESCE((
    SELECT SUM(e.amount) FROM expenses e
    WHERE e.shop_id = b.shop_id AND e.deleted_at IS NULL
      AND (b.category_id IS NULL OR e.category_id = b.category_id)
      AND e.spent_at >= ? AND e.spent_at < ?
  ), 0) AS spent
FROM budgets b
LEFT JOIN expense_categories c ON c.id = b.category_id AND c.deleted_at IS NULL
WHERE b.shop_id = ? AND b.deleted_at IS NULL
ORDER BY b.created_at DESC
''',
          variables: [
            Variable.withString(period.startIso),
            Variable.withString(period.endIso),
            Variable.withString(shopId),
          ],
          readsFrom: {_db.budgets, _db.expenses, _db.expenseCategories},
        )
        .watch()
        .map((rows) {
      return rows.map((row) {
        final budget = _db.budgets.map(row.data).toEntity();
        return BudgetProgress(
          budget: budget,
          categoryName: row.read<String>('category_name'),
          spent: row.read<int>('spent'),
        );
      }).toList();
    });
  }

  @override
  Future<Budget> setBudget({
    required String shopId,
    String? categoryId,
    required int amount,
    required DateTime startDate,
  }) async {
    if (amount <= 0) {
      throw const ValidationFailure('Le montant du budget doit être supérieur à 0.');
    }
    if (categoryId != null) {
      final category = await (_db.select(_db.expenseCategories)
            ..where((t) => t.id.equals(categoryId) & t.deletedAt.isNull()))
          .getSingleOrNull();
      if (category == null) {
        throw const NotFoundFailure('Catégorie de dépense introuvable.');
      }
    }
    final now = toIsoUtc(DateTime.now());
    final start = formatDateOnly(startDate);
    final existingRows = await (_db.select(_db.budgets)
          ..where((t) =>
              t.shopId.equals(shopId) &
              t.deletedAt.isNull() &
              (categoryId == null
                  ? t.categoryId.isNull()
                  : t.categoryId.equals(categoryId))))
        .get();
    if (existingRows.isNotEmpty) {
      final existing = existingRows.first.toEntity();
      final updated = Budget(
        id: existing.id,
        shopId: existing.shopId,
        categoryId: existing.categoryId,
        amount: amount,
        period: existing.period,
        startDate: start,
        createdAt: existing.createdAt,
        updatedAt: now,
      );
      await _db.transaction(() async {
        await (_db.update(_db.budgets)..where((t) => t.id.equals(existing.id))).write(
          BudgetsCompanion(
            amount: Value(amount),
            startDate: Value(start),
            updatedAt: Value(now),
          ),
        );
        await _sync.enqueueUpsert(
          entityType: EntityTypes.budget,
          entityId: updated.id,
          shopId: shopId,
          payload: updated.toJson(),
        );
      });
      return updated;
    }
    final budget = Budget(
      id: IdGenerator.newId(),
      shopId: shopId,
      categoryId: categoryId,
      amount: amount,
      startDate: start,
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await _db.into(_db.budgets).insert(BudgetsCompanion.insert(
            id: budget.id,
            shopId: shopId,
            categoryId: Value(categoryId),
            amount: amount,
            startDate: start,
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.budget,
        entityId: budget.id,
        shopId: shopId,
        payload: budget.toJson(),
      );
    });
    return budget;
  }

  @override
  Future<void> deleteBudget(String budgetId) async {
    final row = await (_db.select(_db.budgets)
          ..where((t) => t.id.equals(budgetId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) throw const NotFoundFailure('Budget introuvable.');
    final now = toIsoUtc(DateTime.now());
    final deleted = Budget(
      id: row.id,
      shopId: row.shopId,
      categoryId: row.categoryId,
      amount: row.amount,
      period: row.period,
      startDate: row.startDate,
      createdAt: row.createdAt,
      updatedAt: now,
      deletedAt: now,
    );
    await _db.transaction(() async {
      await (_db.update(_db.budgets)..where((t) => t.id.equals(budgetId))).write(
        BudgetsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.budget,
        entityId: deleted.id,
        shopId: deleted.shopId,
        payload: deleted.toJson(),
      );
    });
  }
}

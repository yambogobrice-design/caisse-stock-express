import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart'
    hide ExpenseCategory, Expense, IncomeTransaction;
import '../../../core/database/mappers.dart';
import '../../../core/database/sync_writer.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/id_generator.dart';
import '../../../core/utils/date_ranges.dart';
import '../domain/entities.dart';
import '../domain/expense_repository.dart';

class ExpenseRepositoryImpl implements ExpenseRepository {
  final AppDatabase _db;
  final SyncEnqueuer _sync;

  ExpenseRepositoryImpl(this._db, this._sync);

  static const _methods = [
    PaymentMethods.cash,
    PaymentMethods.mobileMoney,
    PaymentMethods.bank,
  ];

  @override
  Stream<List<ExpenseCategory>> watchCategories(String shopId) {
    return (_db.select(_db.expenseCategories)
          ..where((t) => t.shopId.equals(shopId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch()
        .map((rows) => rows.map((row) => row.toEntity()).toList());
  }

  @override
  Future<List<ExpenseCategory>> getCategories(String shopId) async {
    final rows = await (_db.select(_db.expenseCategories)
          ..where((t) => t.shopId.equals(shopId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
    return rows.map((row) => row.toEntity()).toList();
  }

  @override
  Future<ExpenseCategory> createCategory({
    required String shopId,
    required String name,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) {
      throw const ValidationFailure('Le nom de la catégorie est obligatoire.');
    }
    final duplicate = await (_db.select(_db.expenseCategories)
          ..where((t) =>
              t.shopId.equals(shopId) &
              t.deletedAt.isNull() &
              t.name.lower().equals(clean.toLowerCase())))
        .getSingleOrNull();
    if (duplicate != null) {
      throw const ValidationFailure('Cette catégorie existe déjà.');
    }
    final now = toIsoUtc(DateTime.now());
    final category = ExpenseCategory(
      id: IdGenerator.newId(),
      shopId: shopId,
      name: clean,
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await _db.into(_db.expenseCategories).insert(ExpenseCategoriesCompanion.insert(
            id: category.id,
            shopId: shopId,
            name: clean,
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.expenseCategory,
        entityId: category.id,
        shopId: shopId,
        payload: category.toJson(),
      );
    });
    return category;
  }

  @override
  Future<void> deleteCategory(String categoryId) async {
    final row = await (_db.select(_db.expenseCategories)
          ..where((t) => t.id.equals(categoryId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) throw const NotFoundFailure('Catégorie introuvable.');
    final now = toIsoUtc(DateTime.now());
    final updated = ExpenseCategory(
      id: row.id,
      shopId: row.shopId,
      name: row.name,
      createdAt: row.createdAt,
      updatedAt: now,
      deletedAt: now,
    );
    await _db.transaction(() async {
      await (_db.update(_db.expenseCategories)..where((t) => t.id.equals(categoryId)))
          .write(ExpenseCategoriesCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.expenseCategory,
        entityId: updated.id,
        shopId: updated.shopId,
        payload: updated.toJson(),
      );
    });
  }

  @override
  Stream<List<Expense>> watchExpenses(String shopId, {DatePeriod? period}) {
    final where = StringBuffer('shop_id = ? AND deleted_at IS NULL');
    final variables = <Variable<Object>>[Variable.withString(shopId)];
    if (period != null) {
      where.write(' AND spent_at >= ? AND spent_at < ?');
      variables
        ..add(Variable.withString(period.startIso))
        ..add(Variable.withString(period.endIso));
    }
    return _db
        .customSelect(
          'SELECT * FROM expenses WHERE $where ORDER BY spent_at DESC',
          variables: variables,
          readsFrom: {_db.expenses},
        )
        .watch()
        .map((rows) => rows.map((row) => _db.expenses.map(row.data).toEntity()).toList());
  }

  @override
  Future<Expense> createExpense({
    required String shopId,
    String? categoryId,
    required String label,
    required int amount,
    required String method,
    required DateTime spentAt,
  }) async {
    final cleanLabel = label.trim();
    if (cleanLabel.isEmpty) {
      throw const ValidationFailure('Le libellé de la dépense est obligatoire.');
    }
    if (amount <= 0) {
      throw const ValidationFailure('Le montant doit être supérieur à 0.');
    }
    if (!_methods.contains(method)) {
      throw const ValidationFailure('Moyen de paiement invalide.');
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
    final expense = Expense(
      id: IdGenerator.newId(),
      shopId: shopId,
      categoryId: categoryId,
      label: cleanLabel,
      amount: amount,
      method: method,
      spentAt: toIsoUtc(spentAt),
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await _db.into(_db.expenses).insert(ExpensesCompanion.insert(
            id: expense.id,
            shopId: shopId,
            categoryId: Value(categoryId),
            label: cleanLabel,
            amount: amount,
            method: method,
            spentAt: expense.spentAt,
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.expense,
        entityId: expense.id,
        shopId: shopId,
        payload: expense.toJson(),
      );
    });
    return expense;
  }

  @override
  Future<void> deleteExpense(String expenseId) async {
    final row = await (_db.select(_db.expenses)
          ..where((t) => t.id.equals(expenseId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) throw const NotFoundFailure('Dépense introuvable.');
    final now = toIsoUtc(DateTime.now());
    final deleted = Expense(
      id: row.id,
      shopId: row.shopId,
      categoryId: row.categoryId,
      label: row.label,
      amount: row.amount,
      method: row.method,
      spentAt: row.spentAt,
      createdAt: row.createdAt,
      updatedAt: now,
      deletedAt: now,
    );
    await _db.transaction(() async {
      await (_db.update(_db.expenses)..where((t) => t.id.equals(expenseId))).write(
        ExpensesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.expense,
        entityId: deleted.id,
        shopId: deleted.shopId,
        payload: deleted.toJson(),
      );
    });
  }

  @override
  Stream<List<IncomeTransaction>> watchIncomes(String shopId, {DatePeriod? period}) {
    final where = StringBuffer('shop_id = ? AND deleted_at IS NULL');
    final variables = <Variable<Object>>[Variable.withString(shopId)];
    if (period != null) {
      where.write(' AND received_at >= ? AND received_at < ?');
      variables
        ..add(Variable.withString(period.startIso))
        ..add(Variable.withString(period.endIso));
    }
    return _db
        .customSelect(
          'SELECT * FROM income_transactions WHERE $where ORDER BY received_at DESC',
          variables: variables,
          readsFrom: {_db.incomeTransactions},
        )
        .watch()
        .map((rows) =>
            rows.map((row) => _db.incomeTransactions.map(row.data).toEntity()).toList());
  }

  @override
  Future<IncomeTransaction> createIncome({
    required String shopId,
    required String source,
    String? category,
    required int amount,
    required String method,
    String? note,
    required DateTime receivedAt,
  }) async {
    final cleanSource = source.trim();
    if (cleanSource.isEmpty) {
      throw const ValidationFailure('La source de la recette est obligatoire.');
    }
    if (amount <= 0) {
      throw const ValidationFailure('Le montant doit être supérieur à 0.');
    }
    if (!_methods.contains(method)) {
      throw const ValidationFailure('Moyen de paiement invalide.');
    }
    final now = toIsoUtc(DateTime.now());
    final income = IncomeTransaction(
      id: IdGenerator.newId(),
      shopId: shopId,
      source: cleanSource,
      category: _clean(category),
      amount: amount,
      method: method,
      note: _clean(note),
      receivedAt: toIsoUtc(receivedAt),
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await _db.into(_db.incomeTransactions).insert(IncomeTransactionsCompanion.insert(
            id: income.id,
            shopId: shopId,
            source: cleanSource,
            category: Value(income.category),
            amount: amount,
            method: method,
            note: Value(income.note),
            receivedAt: income.receivedAt,
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.incomeTransaction,
        entityId: income.id,
        shopId: shopId,
        payload: income.toJson(),
      );
    });
    return income;
  }

  @override
  Future<void> deleteIncome(String incomeId) async {
    final row = await (_db.select(_db.incomeTransactions)
          ..where((t) => t.id.equals(incomeId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) throw const NotFoundFailure('Recette introuvable.');
    final now = toIsoUtc(DateTime.now());
    final deleted = IncomeTransaction(
      id: row.id,
      shopId: row.shopId,
      source: row.source,
      category: row.category,
      amount: row.amount,
      method: row.method,
      note: row.note,
      receivedAt: row.receivedAt,
      createdAt: row.createdAt,
      updatedAt: now,
      deletedAt: now,
    );
    await _db.transaction(() async {
      await (_db.update(_db.incomeTransactions)..where((t) => t.id.equals(incomeId)))
          .write(IncomeTransactionsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.incomeTransaction,
        entityId: deleted.id,
        shopId: deleted.shopId,
        payload: deleted.toJson(),
      );
    });
  }

  String? _clean(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}

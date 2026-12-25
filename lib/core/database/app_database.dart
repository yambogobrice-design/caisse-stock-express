import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Profiles,
    LocalAccounts,
    Shops,
    ShopMembers,
    Categories,
    Products,
    StockMovements,
    Sales,
    SaleItems,
    Payments,
    Customers,
    Debts,
    DebtPayments,
    ExpenseCategories,
    Expenses,
    IncomeTransactions,
    Budgets,
    Tontines,
    TontineMembers,
    Contributions,
    TontineDistributions,
    CashSessions,
    SyncQueue,
    SyncConflicts,
    SyncLogs,
    SyncMetadata,
    Sequences,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'caisse_stock_express'));

  /// Constructeur utilisé par les tests et les environnements sans plugin natif.
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createIndexes();
        },
        beforeOpen: (details) async {
          // Les contraintes de clés étrangères ne sont pas activées : la
          // synchronisation peut recevoir les entités dans un ordre différent.
          await customStatement('PRAGMA foreign_keys = OFF');
        },
      );

  Future<void> _createIndexes() async {
    const statements = [
      'CREATE INDEX IF NOT EXISTS idx_products_shop ON products (shop_id)',
      'CREATE INDEX IF NOT EXISTS idx_products_category ON products (category_id)',
      'CREATE INDEX IF NOT EXISTS idx_movements_shop_product ON stock_movements (shop_id, product_id)',
      'CREATE INDEX IF NOT EXISTS idx_sales_shop_date ON sales (shop_id, sale_date)',
      'CREATE INDEX IF NOT EXISTS idx_sale_items_sale ON sale_items (sale_id)',
      'CREATE INDEX IF NOT EXISTS idx_sale_items_product ON sale_items (product_id)',
      'CREATE INDEX IF NOT EXISTS idx_payments_sale ON payments (sale_id)',
      'CREATE INDEX IF NOT EXISTS idx_payments_shop_date ON payments (shop_id, paid_at)',
      'CREATE INDEX IF NOT EXISTS idx_debts_customer ON debts (customer_id)',
      'CREATE INDEX IF NOT EXISTS idx_debts_sale ON debts (sale_id)',
      'CREATE INDEX IF NOT EXISTS idx_debt_payments_debt ON debt_payments (debt_id)',
      'CREATE INDEX IF NOT EXISTS idx_expenses_shop_date ON expenses (shop_id, spent_at)',
      'CREATE INDEX IF NOT EXISTS idx_incomes_shop_date ON income_transactions (shop_id, received_at)',
      'CREATE INDEX IF NOT EXISTS idx_contributions_tontine ON contributions (tontine_id, member_id)',
      'CREATE INDEX IF NOT EXISTS idx_tontine_members_tontine ON tontine_members (tontine_id)',
      'CREATE INDEX IF NOT EXISTS idx_distributions_tontine ON tontine_distributions (tontine_id)',
      'CREATE INDEX IF NOT EXISTS idx_sync_queue_status ON sync_queue (status, next_retry_at)',
      'CREATE INDEX IF NOT EXISTS idx_cash_sessions_shop ON cash_sessions (shop_id, status)',
    ];
    for (final statement in statements) {
      await customStatement(statement);
    }
  }
}

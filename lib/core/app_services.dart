import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/assistant/data/gemma_assistant_backend.dart';
import '../features/assistant/data/unsupported_assistant_backend.dart';
import '../features/assistant/domain/assistant_backend.dart';
import '../features/auth/data/local_auth_repository.dart';
import '../features/auth/data/shop_repository_impl.dart';
import '../features/auth/data/supabase_auth_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/cash_register/data/cash_register_repository_impl.dart';
import '../features/cash_register/domain/cash_register_repository.dart';
import '../features/customers/data/customer_repository_impl.dart';
import '../features/customers/data/debt_repository_impl.dart';
import '../features/customers/domain/customer_repository.dart';
import '../features/dashboard/data/dashboard_repository_impl.dart';
import '../features/dashboard/domain/dashboard_repository.dart';
import '../features/expenses/data/budget_repository_impl.dart';
import '../features/expenses/data/expense_repository_impl.dart';
import '../features/expenses/domain/expense_repository.dart';
import '../features/inventory/data/inventory_repository_impl.dart';
import '../features/inventory/domain/inventory_repository.dart';
import '../features/products/data/product_repository_impl.dart';
import '../features/products/domain/product_repository.dart';
import '../features/reports/data/export_service.dart';
import '../features/reports/data/report_repository_impl.dart';
import '../features/reports/domain/report_repository.dart';
import '../features/sales/data/sale_repository_impl.dart';
import '../features/sales/domain/sale_repository.dart';
import '../features/synchronization/data/sync_service.dart';
import '../features/tontines/data/tontine_repository_impl.dart';
import '../features/tontines/domain/tontine_repository.dart';
import 'config/app_config.dart';
import 'database/app_database.dart';
import 'database/sync_writer.dart';
import 'network/connectivity_service.dart';
import 'network/supabase_sync_backend.dart';
import 'network/sync_backend.dart';
import 'services/key_value_store.dart';

/// Conteneur de dépendances de l'application (composition root).
///
/// Toutes les implémentations concrètes (Drift, Supabase ou local) sont
/// assemblées ici puis exposées aux providers Riverpod.
class AppServices {
  final AppConfig config;
  final AppDatabase db;
  final KeyValueStore store;
  final ConnectivityService connectivity;
  final SyncEnqueuer enqueuer;
  final SyncService sync;
  final ExportService exporter;

  final AuthRepository auth;
  final ShopRepository shops;
  final ProductRepository products;
  final InventoryRepository inventory;
  final SaleRepository sales;
  final CashRegisterRepository cashRegister;
  final ExpenseRepository expenses;
  final BudgetRepository budgets;
  final CustomerRepository customers;
  final DebtRepository debts;
  final TontineRepository tontines;
  final DashboardRepository dashboard;
  final ReportRepository reports;
  final AssistantBackend assistant;

  /// Vrai lorsque Supabase est configuré et initialisé avec succès.
  final bool supabaseEnabled;

  /// Avertissement éventuel (ex. clés Supabase invalides) affiché dans l'UI.
  final String? startupWarning;

  AppServices._({
    required this.config,
    required this.db,
    required this.store,
    required this.connectivity,
    required this.enqueuer,
    required this.sync,
    required this.exporter,
    required this.auth,
    required this.shops,
    required this.products,
    required this.inventory,
    required this.sales,
    required this.cashRegister,
    required this.expenses,
    required this.budgets,
    required this.customers,
    required this.debts,
    required this.tontines,
    required this.dashboard,
    required this.reports,
    required this.assistant,
    required this.supabaseEnabled,
    this.startupWarning,
  });

  /// Construit les services réels de production.
  ///
  /// - Si `SUPABASE_URL` et `SUPABASE_ANON_KEY` sont fournis au build, Supabase
  ///   Auth + synchronisation sont activés.
  /// - Sinon l'application démarre en mode local autonome : authentification
  ///   locale sécurisée, base SQLite, aucune opération réseau.
  static Future<AppServices> create({
    AppConfig config = const AppConfig.fromEnvironment(),
    AppDatabase? database,
    KeyValueStore? keyValueStore,
    ConnectivityService? connectivity,
  }) async {
    final store = keyValueStore ?? SecureKeyValueStore();
    final db = database ?? AppDatabase();
    final conn = connectivity ?? PluginConnectivityService();

    AuthRepository auth;
    SyncBackend? backend;
    var supabaseReady = false;
    String? warning;

    if (config.isSupabaseConfigured) {
      try {
        await Supabase.initialize(
          url: config.supabaseUrl.trim(),
          publishableKey: config.supabaseAnonKey.trim(),
          authOptions: FlutterAuthClientOptions(
            localStorage: SecureSupabaseStorage(store),
          ),
        );
        final client = Supabase.instance.client;
        auth = SupabaseAuthRepository(client, db);
        backend = SupabaseSyncBackend(client);
        supabaseReady = true;
      } catch (error) {
        warning =
            'Initialisation Supabase impossible : ${_describe(error)}. '
            'L’application fonctionne en mode local sur cet appareil.';
        auth = LocalAuthRepository(db, store);
      }
    } else {
      auth = LocalAuthRepository(db, store);
    }

    final enqueuer = SyncEnqueuer(db, enabled: supabaseReady);
    final sync = SyncService(
      db: db,
      backend: backend,
      enqueuer: enqueuer,
      connectivity: conn,
    );

    final shops = ShopRepositoryImpl(db, enqueuer, store);
    final products = ProductRepositoryImpl(db, enqueuer);
    final inventory = InventoryRepositoryImpl(db, enqueuer);
    final sales = SaleRepositoryImpl(db, enqueuer);
    final cashRegister = CashRegisterRepositoryImpl(db, enqueuer);
    final expenses = ExpenseRepositoryImpl(db, enqueuer);
    final budgets = BudgetRepositoryImpl(db, enqueuer);
    final customers = CustomerRepositoryImpl(db, enqueuer);
    final debts = DebtRepositoryImpl(db, enqueuer);
    final tontines = TontineRepositoryImpl(db, enqueuer);
    final dashboard = DashboardRepositoryImpl(db, cashRegister);
    final reports = ReportRepositoryImpl(
      db: db,
      sales: sales,
      products: products,
      tontines: tontines,
      cashRegister: cashRegister,
    );

    await sync.start();

    return AppServices._(
      config: config,
      db: db,
      store: store,
      connectivity: conn,
      enqueuer: enqueuer,
      sync: sync,
      exporter: ExportService(),
      auth: auth,
      shops: shops,
      products: products,
      inventory: inventory,
      sales: sales,
      cashRegister: cashRegister,
      expenses: expenses,
      budgets: budgets,
      customers: customers,
      debts: debts,
      tontines: tontines,
      dashboard: dashboard,
      reports: reports,
      assistant: GemmaAssistantBackend(),
      supabaseEnabled: supabaseReady,
      startupWarning: warning,
    );
  }

  /// Construit des services de test entièrement locaux (base en mémoire).
  factory AppServices.forTesting({
    required AppDatabase db,
    KeyValueStore? store,
    ConnectivityService? connectivity,
    SyncBackend? backend,
    bool enqueuerEnabled = false,
    DateTime Function()? clock,
    AssistantBackend? assistant,
  }) {
    final kv = store ?? MemoryKeyValueStore();
    final conn = connectivity ?? FixedConnectivityService(online: true);
    final enqueuer = SyncEnqueuer(db, enabled: enqueuerEnabled);
    final sync = SyncService(
      db: db,
      backend: backend,
      enqueuer: enqueuer,
      connectivity: conn,
      clock: clock,
      debounce: const Duration(milliseconds: 10),
      periodicInterval: Duration.zero,
    );
    final shops = ShopRepositoryImpl(db, enqueuer, kv);
    final products = ProductRepositoryImpl(db, enqueuer);
    final inventory = InventoryRepositoryImpl(db, enqueuer);
    final sales = SaleRepositoryImpl(db, enqueuer);
    final cashRegister = CashRegisterRepositoryImpl(db, enqueuer);
    final expenses = ExpenseRepositoryImpl(db, enqueuer);
    final budgets = BudgetRepositoryImpl(db, enqueuer);
    final customers = CustomerRepositoryImpl(db, enqueuer);
    final debts = DebtRepositoryImpl(db, enqueuer);
    final tontines = TontineRepositoryImpl(db, enqueuer);
    final dashboard = DashboardRepositoryImpl(db, cashRegister);
    final reports = ReportRepositoryImpl(
      db: db,
      sales: sales,
      products: products,
      tontines: tontines,
      cashRegister: cashRegister,
    );
    return AppServices._(
      config: const AppConfig(),
      db: db,
      store: kv,
      connectivity: conn,
      enqueuer: enqueuer,
      sync: sync,
      exporter: ExportService(),
      auth: LocalAuthRepository(db, kv),
      shops: shops,
      products: products,
      inventory: inventory,
      sales: sales,
      cashRegister: cashRegister,
      expenses: expenses,
      budgets: budgets,
      customers: customers,
      debts: debts,
      tontines: tontines,
      dashboard: dashboard,
      reports: reports,
      assistant: assistant ?? const UnsupportedAssistantBackend(),
      supabaseEnabled: false,
    );
  }

  bool get isLocalMode => !supabaseEnabled;

  Future<void> dispose() async {
    await sync.dispose();
    await enqueuer.dispose();
    await db.close();
  }

  static String _describe(Object error) {
    final text = error.toString();
    return text.length > 160 ? '${text.substring(0, 160)}…' : text;
  }
}

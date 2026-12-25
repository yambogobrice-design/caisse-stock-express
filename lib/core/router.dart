import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app_shell.dart';
import '../features/assistant/presentation/quick_entry_page.dart';
import '../features/auth/presentation/auth_pages.dart';
import '../features/auth/presentation/shop_pages.dart';
import '../features/cash_register/presentation/cash_page.dart';
import '../features/customers/presentation/customers_pages.dart';
import '../features/dashboard/presentation/dashboard_page.dart';
import '../features/expenses/presentation/expenses_page.dart';
import '../features/inventory/presentation/stock_page.dart';
import '../features/more/presentation/more_page.dart';
import '../features/products/presentation/categories_page.dart';
import '../features/products/presentation/product_form_page.dart';
import '../features/products/presentation/products_page.dart';
import '../features/reports/presentation/reports_page.dart';
import '../features/sales/presentation/pos_page.dart';
import '../features/sales/presentation/sales_pages.dart';
import '../features/synchronization/presentation/sync_page.dart';
import '../features/tontines/presentation/tontines_pages.dart';
import 'providers.dart';
import 'widgets/app_widgets.dart';

class _RouterRefresh extends ChangeNotifier {
  void ping() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh();
  ref.listen(sessionProvider, (_, _) => refresh.ping());
  ref.listen(activeShopProvider, (_, _) => refresh.ping());

  final router = GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final session = ref.read(sessionProvider);
      final path = state.uri.path;
      final isAuthRoute = path == '/login' ||
          path == '/register' ||
          path == '/forgot-password';

      if (session.status == SessionStatus.loading) {
        return path == '/splash' ? null : '/splash';
      }

      if (!session.isSignedIn) {
        return isAuthRoute ? null : '/login';
      }

      final shopAsync = ref.read(activeShopProvider);
      if (shopAsync.isLoading) {
        return path == '/splash' ? null : '/splash';
      }
      final shop = shopAsync.value;
      if (shop == null) {
        return path == '/onboarding' ? null : '/onboarding';
      }
      if (isAuthRoute || path == '/splash' || path == '/onboarding') {
        return '/dashboard';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashPage(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingPage(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterPage(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordPage(),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(
          location: state.uri.path,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const DashboardPage(),
          ),
          GoRoute(
            path: '/pos',
            builder: (context, state) => const PosPage(),
          ),
          GoRoute(
            path: '/products',
            builder: (context, state) => const ProductsPage(),
          ),
          GoRoute(
            path: '/products/new',
            builder: (context, state) => const ProductFormPage(),
          ),
          GoRoute(
            path: '/products/:productId',
            builder: (context, state) => ProductFormPage(
              productId: state.pathParameters['productId'],
            ),
          ),
          GoRoute(
            path: '/categories',
            builder: (context, state) => const CategoriesPage(),
          ),
          GoRoute(
            path: '/stock',
            builder: (context, state) => const StockPage(),
          ),
          GoRoute(
            path: '/more',
            builder: (context, state) => const MorePage(),
          ),
          GoRoute(
            path: '/sales',
            builder: (context, state) => const SalesPage(),
          ),
          GoRoute(
            path: '/sales/:saleId',
            builder: (context, state) => SaleDetailPage(
              saleId: state.pathParameters['saleId']!,
            ),
          ),
          GoRoute(
            path: '/cash',
            builder: (context, state) => const CashPage(),
          ),
          GoRoute(
            path: '/expenses',
            builder: (context, state) => const ExpensesPage(),
          ),
          GoRoute(
            path: '/customers',
            builder: (context, state) => const CustomersPage(),
          ),
          GoRoute(
            path: '/customers/:customerId',
            builder: (context, state) => CustomerDetailPage(
              customerId: state.pathParameters['customerId']!,
            ),
          ),
          GoRoute(
            path: '/debts',
            builder: (context, state) => const DebtsPage(),
          ),
          GoRoute(
            path: '/tontines',
            builder: (context, state) => const TontinesPage(),
          ),
          GoRoute(
            path: '/tontines/new',
            builder: (context, state) => const TontineFormPage(),
          ),
          GoRoute(
            path: '/tontines/:tontineId/edit',
            builder: (context, state) => TontineFormPage(
              tontineId: state.pathParameters['tontineId'],
            ),
          ),
          GoRoute(
            path: '/tontines/:tontineId',
            builder: (context, state) => TontineDetailPage(
              tontineId: state.pathParameters['tontineId']!,
            ),
          ),
          GoRoute(
            path: '/reports',
            builder: (context, state) => const ReportsPage(),
          ),
          GoRoute(
            path: '/sync',
            builder: (context, state) => const SyncPage(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsPage(),
          ),
          GoRoute(
            path: '/shops',
            builder: (context, state) => const ShopsPage(),
          ),
          GoRoute(
            path: '/profile',
            builder: (context, state) => const ProfilePage(),
          ),
          GoRoute(
            path: '/assistant',
            builder: (context, state) => const QuickEntryPage(),
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Page introuvable')),
      body: EmptyState(
        icon: Icons.explore_off_outlined,
        title: 'Cette page n’existe pas',
        message: 'L’adresse demandée est invalide ou a été déplacée.',
        actionLabel: 'Retour au tableau de bord',
        onAction: () => context.go('/dashboard'),
      ),
    ),
  );

  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

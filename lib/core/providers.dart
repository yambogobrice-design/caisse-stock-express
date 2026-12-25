import 'dart:async';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/domain/entities.dart' as auth;
import '../features/customers/domain/entities.dart';
import '../features/expenses/domain/entities.dart';
import '../features/inventory/domain/entities.dart';
import '../features/products/domain/entities.dart';
import '../features/sales/domain/entities.dart';
import '../features/synchronization/domain/entities.dart';
import '../features/tontines/domain/entities.dart';
import 'app_services.dart';
import 'utils/date_ranges.dart';
import 'utils/formatters.dart';

/// Conteneur de services injecté au démarrage (ou surchargé dans les tests).
final appServicesProvider = Provider<AppServices>(
  (ref) => throw StateError('AppServices non initialisé.'),
);

// ---------------------------------------------------------------------------
// Session / authentification
// ---------------------------------------------------------------------------

enum SessionStatus { loading, signedOut, signedIn }

class SessionState {
  final SessionStatus status;
  final auth.AppUser? user;

  const SessionState._(this.status, this.user);

  const SessionState.loading() : this._(SessionStatus.loading, null);
  const SessionState.signedOut() : this._(SessionStatus.signedOut, null);
  const SessionState.signedIn(auth.AppUser user)
      : this._(SessionStatus.signedIn, user);

  bool get isSignedIn => status == SessionStatus.signedIn && user != null;
}

class SessionController extends Notifier<SessionState> {
  StreamSubscription<auth.AppUser?>? _subscription;

  @override
  SessionState build() {
    final services = ref.watch(appServicesProvider);
    _subscription?.cancel();
    _subscription = services.auth.authStateChanges().listen(
      (user) {
        state = user == null
            ? const SessionState.signedOut()
            : SessionState.signedIn(user);
      },
      onError: (_) {
        if (state.status == SessionStatus.loading) {
          state = const SessionState.signedOut();
        }
      },
    );
    ref.onDispose(() {
      _subscription?.cancel();
    });
    return const SessionState.loading();
  }

  void signedOutLocally() => state = const SessionState.signedOut();

  /// Met à jour l'utilisateur en mémoire après édition du profil.
  void updateUser(auth.AppUser user) {
    if (state.user?.id == user.id) {
      state = SessionState.signedIn(user);
    }
  }
}

final sessionProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);

// ---------------------------------------------------------------------------
// Boutique active
// ---------------------------------------------------------------------------

class ActiveShopController extends AsyncNotifier<auth.Shop?> {
  @override
  Future<auth.Shop?> build() async {
    final session = ref.watch(sessionProvider);
    final services = ref.watch(appServicesProvider);
    final user = session.user;
    if (session.status == SessionStatus.loading || user == null) return null;
    final shops = await services.shops.getShops(user.id);
    if (shops.isEmpty) {
      await services.shops.setActiveShopId(null);
      return null;
    }
    final storedId = await services.shops.getActiveShopId();
    final active = shops.firstWhere(
      (shop) => shop.id == storedId,
      orElse: () => shops.first,
    );
    if (storedId != active.id) {
      await services.shops.setActiveShopId(active.id);
    }
    return active;
  }

  Future<auth.Shop> createShop({
    required String ownerId,
    required String name,
    String? address,
    String? phone,
  }) async {
    final services = ref.read(appServicesProvider);
    final shop = await services.shops.createShop(
      ownerId: ownerId,
      name: name,
      address: address,
      phone: phone,
    );
    await services.shops.setActiveShopId(shop.id);
    state = AsyncData(shop);
    return shop;
  }

  Future<void> selectShop(auth.Shop shop) async {
    await ref.read(appServicesProvider).shops.setActiveShopId(shop.id);
    state = AsyncData(shop);
  }

  Future<auth.Shop> updateShop({
    required auth.Shop shop,
    required String name,
    String? address,
    String? phone,
    required bool allowNegativeStock,
  }) async {
    final updated = await ref.read(appServicesProvider).shops.updateShop(
          shop: shop,
          name: name,
          address: address,
          phone: phone,
          allowNegativeStock: allowNegativeStock,
        );
    if (state.value?.id == updated.id) state = AsyncData(updated);
    return updated;
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

final activeShopProvider =
    AsyncNotifierProvider<ActiveShopController, auth.Shop?>(
  ActiveShopController.new,
);

/// Identifiant de la boutique active, ou `null` si aucune.
final activeShopIdProvider =
    Provider<String?>((ref) => ref.watch(activeShopProvider).value?.id);

final shopsProvider = StreamProvider<List<auth.Shop>>((ref) {
  final user = ref.watch(sessionProvider).user;
  if (user == null) return Stream.value(const <auth.Shop>[]);
  return ref.watch(appServicesProvider).shops.watchShops(user.id);
});

// ---------------------------------------------------------------------------
// Synchronisation
// ---------------------------------------------------------------------------

final syncStatusProvider = StreamProvider<SyncStatus>((ref) async* {
  final service = ref.watch(appServicesProvider).sync;
  yield service.currentStatus;
  yield* service.statusStream;
});

final syncQueueProvider = StreamProvider<List<SyncOperationInfo>>((ref) {
  final db = ref.watch(appServicesProvider).db;
  return (db.select(db.syncQueue)
        ..orderBy([(t) => OrderingTerm.desc(t.id)])
        ..limit(150))
      .watch()
      .map(
        (rows) => rows
            .map(
              (row) => SyncOperationInfo(
                id: row.id,
                entityType: row.entityType,
                entityId: row.entityId,
                shopId: row.shopId,
                operation: row.operation,
                status: row.status,
                attempts: row.attempts,
                lastError: row.lastError,
                createdAt: row.createdAt,
              ),
            )
            .toList(),
      );
});

final syncLogsProvider = StreamProvider<List<SyncLogInfo>>((ref) {
  final db = ref.watch(appServicesProvider).db;
  return (db.select(db.syncLogs)
        ..orderBy([(t) => OrderingTerm.desc(t.id)])
        ..limit(120))
      .watch()
      .map(
        (rows) => rows
            .map(
              (row) => SyncLogInfo(
                id: row.id,
                level: row.level,
                message: row.message,
                entityType: row.entityType,
                entityId: row.entityId,
                createdAt: row.createdAt,
              ),
            )
            .toList(),
      );
});

final syncConflictsProvider = StreamProvider<List<SyncConflictInfo>>((ref) {
  final db = ref.watch(appServicesProvider).db;
  return (db.select(db.syncConflicts)
        ..orderBy([(t) => OrderingTerm.desc(t.id)])
        ..limit(100))
      .watch()
      .map(
        (rows) => rows
            .map(
              (row) => SyncConflictInfo(
                id: row.id,
                entityType: row.entityType,
                entityId: row.entityId,
                shopId: row.shopId,
                resolution: row.resolution,
                createdAt: row.createdAt,
              ),
            )
            .toList(),
      );
});

// ---------------------------------------------------------------------------
// Flux de données métier (temps réel, par boutique)
// ---------------------------------------------------------------------------

final productsStreamProvider =
    StreamProvider.family<List<Product>, String>((ref, shopId) {
  return ref
      .watch(appServicesProvider)
      .products
      .watchProducts(shopId, includeArchived: true);
});

final categoriesStreamProvider =
    StreamProvider.family<List<Category>, String>((ref, shopId) {
  return ref.watch(appServicesProvider).products.watchCategories(shopId);
});

final movementsStreamProvider =
    StreamProvider.family<List<StockMovement>, String>((ref, shopId) {
  return ref.watch(appServicesProvider).inventory.watchMovements(shopId);
});

final customersStreamProvider =
    StreamProvider.family<List<Customer>, String>((ref, shopId) {
  return ref.watch(appServicesProvider).customers.watchCustomers(shopId);
});

final allDebtsStreamProvider =
    StreamProvider.family<List<Debt>, String>((ref, shopId) {
  return ref.watch(appServicesProvider).debts.watchDebts(shopId);
});

final openDebtsStreamProvider =
    StreamProvider.family<List<Debt>, String>((ref, shopId) {
  return ref.watch(appServicesProvider).debts.watchDebts(shopId, onlyOpen: true);
});

final debtSummaryStreamProvider =
    StreamProvider.family<DebtSummary, String>((ref, shopId) {
  return ref.watch(appServicesProvider).debts.watchSummary(shopId);
});

final salesStreamProvider =
    StreamProvider.family<List<Sale>, String>((ref, shopId) {
  return ref.watch(appServicesProvider).sales.watchSales(shopId);
});

final expenseCategoriesStreamProvider =
    StreamProvider.family<List<ExpenseCategory>, String>((ref, shopId) {
  return ref.watch(appServicesProvider).expenses.watchCategories(shopId);
});

final expensesStreamProvider =
    StreamProvider.family<List<Expense>, String>((ref, shopId) {
  return ref.watch(appServicesProvider).expenses.watchExpenses(shopId);
});

final incomesStreamProvider =
    StreamProvider.family<List<IncomeTransaction>, String>((ref, shopId) {
  return ref.watch(appServicesProvider).expenses.watchIncomes(shopId);
});

typedef BudgetsQuery = ({String shopId, int year, int month});

final budgetsProgressProvider =
    StreamProvider.family<List<BudgetProgress>, BudgetsQuery>((ref, query) {
  final period = DatePeriod(
    start: DateTime(query.year, query.month, 1),
    end: DateTime(query.year, query.month + 1, 1),
    preset: PeriodPreset.month,
  );
  return ref
      .watch(appServicesProvider)
      .budgets
      .watchBudgetProgress(query.shopId, period);
});

final tontinesStreamProvider =
    StreamProvider.family<List<Tontine>, String>((ref, shopId) {
  return ref.watch(appServicesProvider).tontines.watchTontines(shopId);
});

final tontineMembersStreamProvider =
    StreamProvider.family<List<TontineMember>, String>((ref, tontineId) {
  return ref.watch(appServicesProvider).tontines.watchMembers(tontineId);
});

final contributionsStreamProvider =
    StreamProvider.family<List<Contribution>, String>((ref, tontineId) {
  return ref.watch(appServicesProvider).tontines.watchContributions(tontineId);
});

final distributionsStreamProvider = StreamProvider.family<List<TontineDistribution>, String>(
    (ref, tontineId) {
  return ref.watch(appServicesProvider).tontines.watchDistributions(tontineId);
});

// ---------------------------------------------------------------------------
// Périodes sélectionnées (tableau de bord, rapports)
// ---------------------------------------------------------------------------

class DashboardPeriodController extends Notifier<DatePeriod> {
  @override
  DatePeriod build() => DatePeriod.today(DateTime.now());

  void setPreset(PeriodPreset preset) {
    final now = DateTime.now();
    switch (preset) {
      case PeriodPreset.today:
        state = DatePeriod.today(now);
        break;
      case PeriodPreset.week:
        state = DatePeriod.week(now);
        break;
      case PeriodPreset.month:
        state = DatePeriod.month(now);
        break;
      case PeriodPreset.custom:
        break;
    }
  }

  void setCustom(DateTime start, DateTime endInclusive) {
    state = DatePeriod(
      start: DateTime(start.year, start.month, start.day),
      end: DateTime(endInclusive.year, endInclusive.month, endInclusive.day)
          .add(const Duration(days: 1)),
      preset: PeriodPreset.custom,
    );
  }
}

final dashboardPeriodProvider =
    NotifierProvider<DashboardPeriodController, DatePeriod>(
  DashboardPeriodController.new,
);

class ReportPeriodController extends Notifier<DatePeriod> {
  @override
  DatePeriod build() => DatePeriod.month(DateTime.now());

  void setPreset(PeriodPreset preset) {
    final now = DateTime.now();
    switch (preset) {
      case PeriodPreset.today:
        state = DatePeriod.today(now);
        break;
      case PeriodPreset.week:
        state = DatePeriod.week(now);
        break;
      case PeriodPreset.month:
        state = DatePeriod.month(now);
        break;
      case PeriodPreset.custom:
        break;
    }
  }

  void setCustom(DateTime start, DateTime endInclusive) {
    state = DatePeriod(
      start: DateTime(start.year, start.month, start.day),
      end: DateTime(endInclusive.year, endInclusive.month, endInclusive.day)
          .add(const Duration(days: 1)),
      preset: PeriodPreset.custom,
    );
  }
}

final reportPeriodProvider =
    NotifierProvider<ReportPeriodController, DatePeriod>(
  ReportPeriodController.new,
);

/// Date formatée lisible pour une période.
String periodDisplayLabel(DatePeriod period) {
  if (period.preset == PeriodPreset.custom) {
    final last = period.end.subtract(const Duration(days: 1));
    return '${formatDate(period.start)} au ${formatDate(last)}';
  }
  return period.label;
}

// ---------------------------------------------------------------------------
// Panier de la caisse (POS)
// ---------------------------------------------------------------------------

class CartState {
  final List<CartLine> lines;
  final int globalDiscount;
  final String? customerId;
  final String? note;

  /// Montants déjà donnés, préremplis par la saisie intelligente.
  final int? tenderedCash;
  final int? tenderedMobile;

  /// Vrai lorsque le panier a été préparé par la saisie intelligente et
  /// attend la vérification de l'utilisateur.
  final bool prefilledByAssistant;

  const CartState({
    this.lines = const [],
    this.globalDiscount = 0,
    this.customerId,
    this.note,
    this.tenderedCash,
    this.tenderedMobile,
    this.prefilledByAssistant = false,
  });

  int get subtotal => lines.fold(0, (sum, l) => sum + l.lineTotal);
  int get total {
    final value = subtotal - globalDiscount;
    return value < 0 ? 0 : value;
  }

  int get itemCount => lines.fold(0, (sum, l) => sum + l.quantity);

  CartState copyWith({
    List<CartLine>? lines,
    int? globalDiscount,
    String? customerId,
    bool clearCustomer = false,
    String? note,
  }) =>
      CartState(
        lines: lines ?? this.lines,
        globalDiscount: globalDiscount ?? this.globalDiscount,
        customerId: clearCustomer ? null : (customerId ?? this.customerId),
        note: note ?? this.note,
        tenderedCash: tenderedCash,
        tenderedMobile: tenderedMobile,
        prefilledByAssistant: prefilledByAssistant,
      );
}

class CartController extends Notifier<CartState> {
  @override
  CartState build() {
    // Le panier est vidé lorsqu'on change de boutique ou qu'on se déconnecte.
    ref.watch(activeShopIdProvider);
    return const CartState();
  }

  void addProduct(Product product) {
    final index = state.lines.indexWhere((l) => l.productId == product.id);
    if (index >= 0) {
      final updated = [...state.lines];
      final line = updated[index];
      updated[index] = line.copyWith(quantity: line.quantity + 1);
      state = state.copyWith(lines: updated);
      return;
    }
    state = state.copyWith(
      lines: [
        ...state.lines,
        CartLine(
          productId: product.id,
          productName: product.name,
          unitPrice: product.salePrice,
          purchasePrice: product.purchasePrice,
          quantity: 1,
          availableStock: product.stockQty,
        ),
      ],
    );
  }

  void increment(String productId) => _changeQuantity(productId, 1);

  void decrement(String productId) => _changeQuantity(productId, -1);

  void _changeQuantity(String productId, int delta) {
    final index = state.lines.indexWhere((l) => l.productId == productId);
    if (index < 0) return;
    final updated = [...state.lines];
    final line = updated[index];
    final next = line.quantity + delta;
    if (next <= 0) {
      updated.removeAt(index);
    } else {
      final discount = line.discount > line.unitPrice * next
          ? line.unitPrice * next
          : line.discount;
      updated[index] = line.copyWith(quantity: next, discount: discount);
    }
    state = state.copyWith(
      lines: updated,
      globalDiscount: state.globalDiscount > _subtotal(updated)
          ? _subtotal(updated)
          : state.globalDiscount,
    );
  }

  void removeLine(String productId) {
    final updated =
        state.lines.where((l) => l.productId != productId).toList();
    state = state.copyWith(
      lines: updated,
      globalDiscount: state.globalDiscount > _subtotal(updated)
          ? _subtotal(updated)
          : state.globalDiscount,
    );
  }

  void setLineDiscount(String productId, int discount) {
    final index = state.lines.indexWhere((l) => l.productId == productId);
    if (index < 0) return;
    final updated = [...state.lines];
    final line = updated[index];
    final max = line.gross;
    final safe = discount < 0 ? 0 : (discount > max ? max : discount);
    updated[index] = line.copyWith(discount: safe);
    state = state.copyWith(
      lines: updated,
      globalDiscount: state.globalDiscount > _subtotal(updated)
          ? _subtotal(updated)
          : state.globalDiscount,
    );
  }

  void setGlobalDiscount(int discount) {
    final max = state.subtotal;
    final safe = discount < 0 ? 0 : (discount > max ? max : discount);
    state = state.copyWith(globalDiscount: safe);
  }

  void setCustomer(String? customerId) {
    state = customerId == null
        ? state.copyWith(clearCustomer: true)
        : state.copyWith(customerId: customerId);
  }

  void setNote(String note) {
    state = state.copyWith(note: note.trim().isEmpty ? null : note.trim());
  }

  /// Remplace le panier par une vente préparée par la saisie intelligente.
  /// L'utilisateur vérifie ensuite les lignes, le client et les montants
  /// avant de valider : aucune vente n'est créée automatiquement.
  void prefillFromAssistant({
    required List<CartLine> lines,
    String? customerId,
    String? note,
    int? tenderedCash,
    int? tenderedMobile,
  }) {
    final cleanNote = note?.trim();
    state = CartState(
      lines: List.unmodifiable(lines),
      customerId: customerId,
      note: (cleanNote == null || cleanNote.isEmpty) ? null : cleanNote,
      tenderedCash:
          (tenderedCash != null && tenderedCash > 0) ? tenderedCash : null,
      tenderedMobile:
          (tenderedMobile != null && tenderedMobile > 0) ? tenderedMobile : null,
      prefilledByAssistant: true,
    );
  }

  void clear() => state = const CartState();

  int _subtotal(List<CartLine> lines) =>
      lines.fold(0, (sum, l) => sum + l.lineTotal);
}

final cartProvider = NotifierProvider<CartController, CartState>(
  CartController.new,
);

/// Rafraîchit les opérations de synchronisation après une action manuelle.
Future<SyncRunResult> runManualSync(AppServices services) => services.sync.syncNow(manual: true);

/// Utilitaire de test : valeur constante utile pour les `Value`.
Value<T> valueOf<T>(T value) => Value<T>(value);

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/sync_chip.dart';
import '../../products/domain/entities.dart';
import '../domain/entities.dart';
import 'stock_action_dialog.dart';

enum _StockFilter { all, out, low }

class StockPage extends ConsumerStatefulWidget {
  const StockPage({super.key});

  @override
  ConsumerState<StockPage> createState() => _StockPageState();
}

class _StockPageState extends ConsumerState<StockPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _searchController = TextEditingController();
  final _movementSearchController = TextEditingController();
  String _query = '';
  String _movementQuery = '';
  _StockFilter _filter = _StockFilter.all;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _movementSearchController.dispose();
    super.dispose();
  }

  Future<void> _openAction(Product? product) async {
    final products = ref.read(productsStreamProvider(ref.read(activeShopIdProvider) ?? '')).value ??
        const <Product>[];
    final active = products.where((p) => !p.archived).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    if (active.isEmpty) {
      showError(context, StateError('Ajoutez d’abord un produit au catalogue.'));
      return;
    }
    final selected = product ?? await _pickProduct(active);
    if (selected == null || !mounted) return;
    final shopId = ref.read(activeShopIdProvider);
    if (shopId == null) return;
    final applied = await showStockActionDialog(
      context,
      ref,
      shopId: shopId,
      product: selected,
    );
    if (applied && mounted) {
      showSuccess(context, 'Mouvement de stock enregistré.');
    }
  }

  Future<Product?> _pickProduct(List<Product> products) {
    return showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        var search = '';
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final filtered = products
                .where((p) =>
                    search.isEmpty ||
                    p.name.toLowerCase().contains(search.toLowerCase()) ||
                    (p.reference ?? '')
                        .toLowerCase()
                        .contains(search.toLowerCase()))
                .toList();
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 16,
                  right: 16,
                  top: 8,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 16,
                ),
                child: SizedBox(
                  height: MediaQuery.of(context).size.height * 0.6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Choisir un produit',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        autofocus: true,
                        onChanged: (value) => setSheetState(() => search = value),
                        decoration: const InputDecoration(
                          hintText: 'Rechercher…',
                          prefixIcon: Icon(Icons.search),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final p = filtered[index];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(p.name),
                              subtitle: Text(
                                'Stock actuel : ${p.stockQty} • ${formatMoney(p.purchasePrice)} à l’achat',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.of(sheetContext).pop(p),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final shopId = ref.watch(activeShopIdProvider);
    final productsAsync = shopId == null
        ? const AsyncValue<List<Product>>.data([])
        : ref.watch(productsStreamProvider(shopId));
    final movementsAsync = shopId == null
        ? const AsyncValue<List<StockMovement>>.data([])
        : ref.watch(movementsStreamProvider(shopId));
    final categoriesAsync = shopId == null
        ? const AsyncValue<List<Category>>.data([])
        : ref.watch(categoriesStreamProvider(shopId));
    final products = productsAsync.value ?? const <Product>[];
    final activeProducts = products.where((p) => !p.archived).toList();
    final outCount = activeProducts.where((p) => p.stockQty <= 0).length;
    final lowCount = activeProducts
        .where((p) => p.stockQty > 0 && p.stockQty <= p.alertThreshold)
        .length;
    final stockValue =
        activeProducts.fold<int>(0, (sum, p) => sum + p.stockValue);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock'),
        actions: const [SyncStatusChip()],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Produits & alertes'),
            Tab(text: 'Mouvements'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAction(null),
        icon: const Icon(Icons.swap_vert),
        label: const Text('Mouvement'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    label: 'Valeur du stock',
                    value: formatMoney(stockValue),
                    icon: Icons.account_balance_wallet_outlined,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniStat(
                    label: 'Ruptures',
                    value: '$outCount',
                    icon: Icons.production_quantity_limits,
                    color: outCount > 0 ? AppColors.danger : AppColors.success,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniStat(
                    label: 'Stock faible',
                    value: '$lowCount',
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.warning,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildProductsTab(
                  productsAsync,
                  activeProducts,
                  categoriesAsync.value ?? const <Category>[],
                  outCount: outCount,
                  lowCount: lowCount,
                ),
                _buildMovementsTab(movementsAsync, products),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductsTab(
    AsyncValue<List<Product>> productsAsync,
    List<Product> activeProducts,
    List<Category> categories, {
    required int outCount,
    required int lowCount,
  }) {
    if (productsAsync.isLoading) return const LoadingView();
    if (productsAsync.hasError) {
      return ErrorView(message: 'Impossible de charger les produits.');
    }
    final categoryMap = {for (final c in categories) c.id: c.name};
    final query = _query.trim().toLowerCase();
    final filtered = activeProducts.where((p) {
      if (_filter == _StockFilter.out && p.stockQty > 0) return false;
      if (_filter == _StockFilter.low &&
          !(p.stockQty > 0 && p.stockQty <= p.alertThreshold)) {
        return false;
      }
      if (query.isNotEmpty) {
        final haystack = '${p.name} ${p.reference ?? ''}'.toLowerCase();
        if (!haystack.contains(query)) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) {
        int rank(Product p) => p.stockQty <= 0
            ? 0
            : (p.stockQty <= p.alertThreshold ? 1 : 2);
        final byRank = rank(a).compareTo(rank(b));
        if (byRank != 0) return byRank;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: SearchField(
            controller: _searchController,
            hintText: 'Rechercher un produit…',
            onChanged: (value) => setState(() => _query = value),
            onClear: () => setState(() => _query = ''),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('Tous'),
                selected: _filter == _StockFilter.all,
                showCheckmark: false,
                onSelected: (_) => setState(() => _filter = _StockFilter.all),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text('Ruptures ($outCount)'),
                selected: _filter == _StockFilter.out,
                showCheckmark: false,
                onSelected: (_) => setState(() => _filter = _StockFilter.out),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text('Faibles ($lowCount)'),
                selected: _filter == _StockFilter.low,
                showCheckmark: false,
                onSelected: (_) => setState(() => _filter = _StockFilter.low),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? EmptyState(
                  icon: Icons.warehouse_outlined,
                  title: activeProducts.isEmpty
                      ? 'Aucun produit en stock'
                      : 'Aucun produit ne correspond',
                  message: activeProducts.isEmpty
                      ? 'Ajoutez des produits pour suivre votre inventaire et être alerté des ruptures.'
                      : 'Modifiez le filtre ou la recherche pour afficher d’autres produits.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final p = filtered[index];
                    return _StockProductCard(
                      product: p,
                      categoryName: categoryMap[p.categoryId],
                      onTap: () => _openAction(p),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildMovementsTab(
    AsyncValue<List<StockMovement>> movementsAsync,
    List<Product> products,
  ) {
    if (movementsAsync.isLoading) return const LoadingView();
    if (movementsAsync.hasError) {
      return const ErrorView(message: 'Impossible de charger les mouvements.');
    }
    final names = {for (final p in products) p.id: p.name};
    final query = _movementQuery.trim().toLowerCase();
    final movements = movementsAsync.value ?? const <StockMovement>[];
    final filtered = movements.where((m) {
      if (query.isEmpty) return true;
      final name = (names[m.productId] ?? '').toLowerCase();
      return name.contains(query) ||
          (m.note ?? '').toLowerCase().contains(query);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: SearchField(
            controller: _movementSearchController,
            hintText: 'Filtrer par produit ou note…',
            onChanged: (value) => setState(() => _movementQuery = value),
            onClear: () => setState(() => _movementQuery = ''),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const EmptyState(
                  icon: Icons.history,
                  title: 'Aucun mouvement',
                  message:
                      'Les entrées, sorties, ventes et ajustements de stock apparaîtront ici.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final m = filtered[index];
                    return _MovementTile(
                      movement: m,
                      productName: names[m.productId] ?? 'Produit supprimé',
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _MiniStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: color == AppColors.warning ? AppColors.textPrimary : color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StockProductCard extends StatelessWidget {
  final Product product;
  final String? categoryName;
  final VoidCallback onTap;

  const _StockProductCard({
    required this.product,
    required this.categoryName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final out = product.stockQty <= 0;
    final low = !out && product.stockQty <= product.alertThreshold;
    final color = out
        ? AppColors.danger
        : (low ? AppColors.warning : AppColors.primary);
    final background = out
        ? AppColors.dangerSoft
        : (low ? AppColors.accentSoft : AppColors.primaryLight);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '${product.stockQty}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: product.stockQty.abs() > 999 ? 12 : 16,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${categoryName ?? 'Sans catégorie'} • Seuil ${product.alertThreshold}',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 2),
                Text(
                  'Valeur : ${formatMoney(product.stockValue)}',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              StatusBadge(
                label: out ? 'Rupture' : (low ? 'Faible' : 'OK'),
                color: color,
                background: background,
              ),
              const SizedBox(height: 6),
              const Text(
                'Mouvement',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MovementTile extends StatelessWidget {
  final StockMovement movement;
  final String productName;

  const _MovementTile({required this.movement, required this.productName});

  @override
  Widget build(BuildContext context) {
    final positive = movement.quantityChange >= 0;
    final IconData icon;
    final Color color;
    switch (movement.type) {
      case StockMovementTypes.entry:
        icon = Icons.add_box_outlined;
        color = AppColors.success;
        break;
      case StockMovementTypes.exit:
        icon = Icons.indeterminate_check_box_outlined;
        color = AppColors.warning;
        break;
      case StockMovementTypes.sale:
        icon = Icons.point_of_sale;
        color = AppColors.info;
        break;
      case StockMovementTypes.saleCancel:
        icon = Icons.undo;
        color = const Color(0xFF7C3AED);
        break;
      case StockMovementTypes.adjustment:
        icon = Icons.tune;
        color = AppColors.textSecondary;
        break;
      default:
        icon = Icons.inventory_2_outlined;
        color = AppColors.primary;
    }
    final background = positive
        ? AppColors.primaryLight
        : (movement.type == StockMovementTypes.exit
            ? AppColors.accentSoft
            : const Color(0xFFDBEAFE));
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  productName,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                Text(
                  '${StockMovementTypes.label(movement.type)}'
                  '${movement.note == null ? '' : ' • ${movement.note}'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
                Text(
                  formatDateTimeIso(movement.createdAt),
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${positive ? '+' : ''}${movement.quantityChange}',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: positive ? AppColors.success : AppColors.danger,
            ),
          ),
        ],
      ),
    );
  }
}

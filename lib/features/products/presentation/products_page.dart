import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/sync_chip.dart';
import '../domain/entities.dart';

class ProductsPage extends ConsumerStatefulWidget {
  const ProductsPage({super.key});

  @override
  ConsumerState<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends ConsumerState<ProductsPage> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _categoryId;
  bool _showArchived = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _toggleArchive(Product product) async {
    final archive = !product.archived;
    try {
      await ref
          .read(appServicesProvider)
          .products
          .setArchived(product.id, archive);
      if (!mounted) return;
      showSuccess(
        context,
        archive
            ? '« ${product.name} » archivé. Il n’apparaît plus dans la caisse.'
            : '« ${product.name} » réactivé.',
      );
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _delete(Product product) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Supprimer le produit ?',
      message:
          '« ${product.name} » sera supprimé du catalogue. L’historique des ventes est conservé.',
      confirmLabel: 'Supprimer',
    );
    if (!confirmed) return;
    try {
      await ref.read(appServicesProvider).products.deleteProduct(product.id);
      if (mounted) showSuccess(context, 'Produit supprimé.');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shopId = ref.watch(activeShopIdProvider);
    final productsAsync = shopId == null
        ? const AsyncValue<List<Product>>.data([])
        : ref.watch(productsStreamProvider(shopId));
    final categoriesAsync = shopId == null
        ? const AsyncValue<List<Category>>.data([])
        : ref.watch(categoriesStreamProvider(shopId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Produits'),
        actions: [
          const SyncStatusChip(),
          IconButton(
            tooltip: 'Catégories',
            onPressed: () => context.push('/categories'),
            icon: const Icon(Icons.category_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/products/new'),
        icon: const Icon(Icons.add),
        label: const Text('Produit'),
      ),
      body: shopId == null
          ? const LoadingView()
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: SearchField(
                    controller: _searchController,
                    hintText: 'Rechercher un produit ou une référence…',
                    onChanged: (value) => setState(() => _query = value),
                    onClear: () => setState(() => _query = ''),
                  ),
                ),
                categoriesAsync.when(
                  loading: () => const SizedBox(height: 44),
                  error: (_, _) => const SizedBox(height: 44),
                  data: (categories) {
                    return SizedBox(
                      height: 48,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: const Text('Toutes'),
                              selected: _categoryId == null,
                              showCheckmark: false,
                              onSelected: (_) =>
                                  setState(() => _categoryId = null),
                            ),
                          ),
                          for (final category in categories)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(category.name),
                                selected: _categoryId == category.id,
                                showCheckmark: false,
                                onSelected: (_) =>
                                    setState(() => _categoryId = category.id),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
                _buildProductsList(productsAsync, categoriesAsync),
              ],
            ),
    );
  }

  Widget _buildProductsList(
    AsyncValue<List<Product>> productsAsync,
    AsyncValue<List<Category>> categoriesAsync,
  ) {
    return Expanded(
      child: productsAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(
          message: 'Impossible de charger les produits.',
          onRetry: () => setState(() {}),
        ),
        data: (products) {
          final categoryMap = {
            for (final c in categoriesAsync.value ?? const <Category>[])
              c.id: c.name,
          };
          final query = _query.trim().toLowerCase();
          final filtered = products.where((product) {
            if (!_showArchived && product.archived) return false;
            if (_categoryId != null && product.categoryId != _categoryId) {
              return false;
            }
            if (query.isNotEmpty) {
              final haystack =
                  '${product.name} ${product.reference ?? ''}'.toLowerCase();
              if (!haystack.contains(query)) return false;
            }
            return true;
          }).toList()
            ..sort((a, b) {
              // Ruptures puis stocks faibles en premier, puis alphabétique.
              int rank(Product p) => p.stockLevel == StockLevel.out
                  ? 0
                  : (p.stockLevel == StockLevel.low ? 1 : 2);
              final byRank = rank(a).compareTo(rank(b));
              if (byRank != 0) return byRank;
              return a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });

          final outCount =
              products.where((p) => !p.archived && p.stockQty <= 0).length;
          final lowCount = products
              .where((p) =>
                  !p.archived && p.stockQty > 0 && p.stockQty <= p.alertThreshold)
              .length;

          return RefreshIndicator(
            onRefresh: () async {
              final currentShopId = ref.read(activeShopIdProvider);
              if (currentShopId != null) {
                ref.invalidate(productsStreamProvider(currentShopId));
              }
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${filtered.length} produit(s)'
                        '${outCount > 0 ? ' • $outCount rupture(s)' : ''}'
                        '${lowCount > 0 ? ' • $lowCount stock faible' : ''}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    FilterChip(
                      label: const Text('Archivés'),
                      selected: _showArchived,
                      showCheckmark: false,
                      onSelected: (value) =>
                          setState(() => _showArchived = value),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (filtered.isEmpty)
                  EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: products.isEmpty
                        ? 'Aucun produit'
                        : 'Aucun produit trouvé',
                    message: products.isEmpty
                        ? 'Ajoutez votre premier produit pour commencer à vendre et suivre votre stock.'
                        : 'Modifiez votre recherche ou vos filtres pour retrouver vos produits.',
                    actionLabel: products.isEmpty ? 'Ajouter un produit' : null,
                    onAction: products.isEmpty
                        ? () => context.push('/products/new')
                        : null,
                  )
                else
                  for (final product in filtered) ...[
                    _ProductCard(
                      product: product,
                      categoryName: product.categoryId == null
                          ? null
                          : categoryMap[product.categoryId],
                      onTap: () => context.push('/products/${product.id}'),
                      onEdit: () => context.push('/products/${product.id}'),
                      onToggleArchive: () => _toggleArchive(product),
                      onDelete: () => _delete(product),
                    ),
                    const SizedBox(height: 10),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Product product;
  final String? categoryName;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onToggleArchive;
  final VoidCallback onDelete;

  const _ProductCard({
    required this.product,
    required this.categoryName,
    required this.onTap,
    required this.onEdit,
    required this.onToggleArchive,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final badge = switch (product.stockLevel) {
      StockLevel.out => const StatusBadge(
          label: 'Rupture',
          color: AppColors.danger,
          background: AppColors.dangerSoft,
        ),
      StockLevel.low => const StatusBadge(
          label: 'Stock faible',
          color: AppColors.warning,
          background: AppColors.accentSoft,
        ),
      StockLevel.ok => const StatusBadge(
          label: 'En stock',
          color: AppColors.primary,
          background: AppColors.primaryLight,
        ),
    };

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ProductThumb(imagePath: product.imagePath, name: product.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        product.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 34,
                      height: 30,
                      child: PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        iconSize: 20,
                        tooltip: 'Actions',
                        onSelected: (action) {
                          switch (action) {
                            case 'edit':
                              onEdit();
                              break;
                            case 'archive':
                              onToggleArchive();
                              break;
                            case 'delete':
                              onDelete();
                              break;
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.edit_outlined),
                              title: Text('Modifier'),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'archive',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(product.archived
                                  ? Icons.unarchive_outlined
                                  : Icons.archive_outlined),
                              title: Text(product.archived
                                  ? 'Réactiver'
                                  : 'Archiver'),
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.delete_outline,
                                  color: AppColors.danger),
                              title: Text('Supprimer',
                                  style: TextStyle(color: AppColors.danger)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (product.reference != null)
                  Text(
                    'Réf. ${product.reference}',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary),
                  ),
                if (categoryName != null)
                  Text(
                    categoryName!,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      formatMoney(product.salePrice),
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                    badge,
                    if (product.archived)
                      const StatusBadge(
                        label: 'Archivé',
                        color: AppColors.textSecondary,
                        background: AppColors.surfaceGrey,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Stock : ${product.stockQty} • Marge : ${formatMoney(product.margin)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: product.stockLevel == StockLevel.out
                        ? AppColors.danger
                        : AppColors.textSecondary,
                    fontWeight: product.stockLevel == StockLevel.out
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductThumb extends StatelessWidget {
  final String? imagePath;
  final String name;

  const _ProductThumb({required this.imagePath, required this.name});

  @override
  Widget build(BuildContext context) {
    final path = imagePath;
    Widget child;
    if (path != null && path.isNotEmpty) {
      child = Image.file(
        File(path),
        width: 56,
        height: 56,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholder(),
      );
    } else {
      child = _placeholder();
    }
    return ClipRRect(borderRadius: BorderRadius.circular(14), child: child);
  }

  Widget _placeholder() {
    final letter = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      color: AppColors.primaryLight,
      child: Text(
        letter,
        style: const TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.w800,
          fontSize: 20,
        ),
      ),
    );
  }
}

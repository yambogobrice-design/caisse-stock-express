import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../domain/entities.dart';

class CategoriesPage extends ConsumerWidget {
  const CategoriesPage({super.key});

  Future<void> _addCategory(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Nouvelle catégorie'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nom de la catégorie',
            prefixIcon: Icon(Icons.category_outlined),
          ),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    final shopId = ref.read(activeShopIdProvider);
    if (shopId == null) return;
    try {
      await ref.read(appServicesProvider).products.createCategory(shopId, name);
      if (context.mounted) showSuccess(context, 'Catégorie ajoutée.');
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  Future<void> _renameCategory(
    BuildContext context,
    WidgetRef ref,
    Category category,
  ) async {
    final controller = TextEditingController(text: category.name);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Renommer la catégorie'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nom de la catégorie',
            prefixIcon: Icon(Icons.edit_outlined),
          ),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    try {
      await ref
          .read(appServicesProvider)
          .products
          .renameCategory(category.id, name);
      if (context.mounted) showSuccess(context, 'Catégorie renommée.');
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  Future<void> _deleteCategory(
    BuildContext context,
    WidgetRef ref,
    Category category,
    int productCount,
  ) async {
    if (productCount > 0) {
      showError(
        context,
        StateError(
          'Cette catégorie contient $productCount produit(s). Réaffectez-les avant de la supprimer.',
        ),
      );
      return;
    }
    final confirmed = await showConfirmDialog(
      context,
      title: 'Supprimer la catégorie ?',
      message: '« ${category.name} » sera supprimée du catalogue.',
      confirmLabel: 'Supprimer',
    );
    if (!confirmed) return;
    try {
      await ref.read(appServicesProvider).products.deleteCategory(category.id);
      if (context.mounted) showSuccess(context, 'Catégorie supprimée.');
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shopId = ref.watch(activeShopIdProvider);
    final categoriesAsync = shopId == null
        ? const AsyncValue<List<Category>>.data([])
        : ref.watch(categoriesStreamProvider(shopId));
    final productsAsync = shopId == null
        ? const AsyncValue<List<Product>>.data([])
        : ref.watch(productsStreamProvider(shopId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Catégories de produits'),
        actions: [
          IconButton(
            tooltip: 'Ajouter',
            onPressed: shopId == null ? null : () => _addCategory(context, ref),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: shopId == null ? null : () => _addCategory(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Catégorie'),
      ),
      body: categoriesAsync.when(
        loading: () => const LoadingView(),
        error: (_, _) => const ErrorView(
          message: 'Impossible de charger les catégories.',
        ),
        data: (categories) {
          final products = productsAsync.value ?? const <Product>[];
          if (categories.isEmpty) {
            return EmptyState(
              icon: Icons.category_outlined,
              title: 'Aucune catégorie',
              message:
                  'Organisez vos produits par catégories pour les retrouver plus facilement.',
              actionLabel: 'Ajouter une catégorie',
              onAction: shopId == null ? null : () => _addCategory(context, ref),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final category = categories[index];
              final count = products
                  .where((p) =>
                      p.categoryId == category.id &&
                      p.deletedAt == null &&
                      !p.archived)
                  .length;
              return AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.category_outlined,
                          color: AppColors.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            category.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '$count produit(s) actif(s)',
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Renommer',
                      onPressed: () => _renameCategory(context, ref, category),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: 'Supprimer',
                      onPressed: () =>
                          _deleteCategory(context, ref, category, count),
                      icon: const Icon(Icons.delete_outline,
                          color: AppColors.danger),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

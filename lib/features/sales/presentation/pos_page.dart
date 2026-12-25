import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/sync_chip.dart';
import '../../customers/domain/entities.dart';
import '../../products/domain/entities.dart';
import '../domain/entities.dart';

class PosPage extends ConsumerStatefulWidget {
  const PosPage({super.key});

  @override
  ConsumerState<PosPage> createState() => _PosPageState();
}

class _PosPageState extends ConsumerState<PosPage> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _categoryId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _addToCart(Product product, CartState cart, bool allowNegative) {
    if (product.archived) {
      showError(context, StateError('Ce produit est archivé et ne peut plus être vendu.'));
      return;
    }
    final line = cart.lines.where((l) => l.productId == product.id);
    final inCart = line.isEmpty ? 0 : line.first.quantity;
    if (!allowNegative && product.stockQty <= 0) {
      showError(
        context,
        InsufficientStockFailure(
          productName: product.name,
          available: product.stockQty,
          requested: 1,
        ),
      );
      return;
    }
    if (!allowNegative && inCart + 1 > product.stockQty) {
      showError(
        context,
        InsufficientStockFailure(
          productName: product.name,
          available: product.stockQty,
          requested: inCart + 1,
        ),
      );
      return;
    }
    ref.read(cartProvider.notifier).addProduct(product);
  }

  Future<void> _showSaleSuccess(Sale sale) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: AppColors.success, size: 48),
        title: const Text('Vente enregistrée'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Reçu ${sale.receiptNumber}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            _DialogLine(label: 'Total', value: formatMoney(sale.total), bold: true),
            _DialogLine(label: 'Montant payé', value: formatMoney(sale.amountPaid)),
            if (sale.changeGiven > 0)
              _DialogLine(
                label: 'Monnaie rendue',
                value: formatMoney(sale.changeGiven),
                color: AppColors.success,
              ),
            if (sale.creditAmount > 0)
              _DialogLine(
                label: 'Reste à crédit',
                value: formatMoney(sale.creditAmount),
                color: AppColors.warning,
                bold: true,
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Nouvelle vente'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              context.push('/sales/${sale.id}');
            },
            icon: const Icon(Icons.receipt_long_outlined, size: 18),
            label: const Text('Voir le reçu'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shopId = ref.watch(activeShopIdProvider);
    final shop = ref.watch(activeShopProvider).value;
    final productsAsync = shopId == null
        ? const AsyncValue<List<Product>>.data([])
        : ref.watch(productsStreamProvider(shopId));
    final categoriesAsync = shopId == null
        ? const AsyncValue<List<Category>>.data([])
        : ref.watch(categoriesStreamProvider(shopId));
    final cart = ref.watch(cartProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Caisse'),
        actions: [
          IconButton(
            tooltip: 'Saisie rapide (IA locale)',
            onPressed: () => context.push('/assistant'),
            icon: const Icon(Icons.auto_awesome_outlined),
          ),
          const SyncStatusChip(),
          IconButton(
            tooltip: 'Session de caisse',
            onPressed: () => context.push('/cash'),
            icon: const Icon(Icons.point_of_sale_outlined),
          ),
        ],
      ),
      body: shopId == null
          ? const LoadingView()
          : LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 1020;
                final picker = _buildPicker(
                  context,
                  productsAsync: productsAsync,
                  categoriesAsync: categoriesAsync,
                  cart: cart,
                  allowNegative: shop?.allowNegativeStock ?? false,
                );
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: picker),
                      const VerticalDivider(width: 1),
                      SizedBox(
                        width: 390,
                        child: _CartPanel(
                          compact: false,
                          onSaleCreated: _showSaleSuccess,
                        ),
                      ),
                    ],
                  );
                }
                return Stack(
                  children: [
                    Positioned.fill(child: picker),
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12,
                      child: _CartSummaryBar(
                        onOpen: () => _openCartSheet(shopId),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Future<void> _openCartSheet(String shopId) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * 0.9,
            child: _CartPanel(
              compact: true,
              onClose: () => Navigator.of(sheetContext).pop(),
              onSaleCreated: (sale) {
                Navigator.of(sheetContext).pop();
                _showSaleSuccess(sale);
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildPicker(
    BuildContext context, {
    required AsyncValue<List<Product>> productsAsync,
    required AsyncValue<List<Category>> categoriesAsync,
    required CartState cart,
    required bool allowNegative,
  }) {
    final categories = categoriesAsync.value ?? const <Category>[];
    final qtyByProduct = {
      for (final line in cart.lines) line.productId: line.quantity,
    };
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: SearchField(
            controller: _searchController,
            hintText: 'Rechercher un produit à vendre…',
            onChanged: (value) => setState(() => _query = value),
            onClear: () => setState(() => _query = ''),
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: const Text('Tous'),
                  selected: _categoryId == null,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _categoryId = null),
                ),
              ),
              for (final category in categories)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(category.name),
                    selected: _categoryId == category.id,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _categoryId = category.id),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: productsAsync.when(
            loading: () => const LoadingView(),
            error: (_, _) => ErrorView(
              message: 'Impossible de charger les produits.',
              onRetry: () => setState(() {}),
            ),
            data: (products) {
              final available = products.where((p) => !p.archived).toList();
              final query = _query.trim().toLowerCase();
              final filtered = available.where((p) {
                if (_categoryId != null && p.categoryId != _categoryId) {
                  return false;
                }
                if (query.isEmpty) return true;
                final haystack =
                    '${p.name} ${p.reference ?? ''}'.toLowerCase();
                return haystack.contains(query);
              }).toList()
                ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

              if (available.isEmpty) {
                return EmptyState(
                  icon: Icons.storefront_outlined,
                  title: 'Aucun produit à vendre',
                  message:
                      'Ajoutez des produits au catalogue pour encaisser votre première vente.',
                  actionLabel: 'Ajouter un produit',
                  onAction: () => context.push('/products/new'),
                );
              }
              if (filtered.isEmpty) {
                return const EmptyState(
                  icon: Icons.search_off,
                  title: 'Aucun résultat',
                  message: 'Essayez un autre nom ou une autre catégorie.',
                );
              }
              return LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final columns = width >= 820
                      ? 4
                      : (width >= 600
                          ? 3
                          : (width >= 340 ? 2 : 1));
                  return GridView.builder(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 96),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      mainAxisExtent: 128,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final product = filtered[index];
                      return _PosProductCard(
                        product: product,
                        inCart: qtyByProduct[product.id] ?? 0,
                        onTap: () => _addToCart(product, cart, allowNegative),
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PosProductCard extends StatelessWidget {
  final Product product;
  final int inCart;
  final VoidCallback onTap;

  const _PosProductCard({
    required this.product,
    required this.inCart,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final out = product.stockQty <= 0;
    final low = !out && product.stockQty <= product.alertThreshold;
    final stockColor = out
        ? AppColors.danger
        : (low ? AppColors.warning : AppColors.textSecondary);
    final tileScheme = Theme.of(context).colorScheme;
    return Material(
      color: tileScheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: inCart > 0 ? AppColors.primary : AppColors.border,
          width: inCart > 0 ? 1.6 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        height: 1.25,
                      ),
                    ),
                  ),
                  if (inCart > 0)
                    Container(
                      margin: const EdgeInsets.only(left: 4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '×$inCart',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
              const Spacer(),
              Text(
                formatMoney(product.salePrice),
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: stockColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      out ? 'Rupture de stock' : 'Stock : ${product.stockQty}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: stockColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartSummaryBar extends ConsumerWidget {
  final VoidCallback onOpen;

  const _CartSummaryBar({required this.onOpen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    return Material(
      elevation: 6,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(20),
      color: AppColors.primary,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.shopping_cart_outlined,
                      color: Colors.white, size: 26),
                  if (cart.itemCount > 0)
                    Positioned(
                      right: -8,
                      top: -8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${cart.itemCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cart.lines.isEmpty
                          ? 'Panier vide'
                          : (cart.prefilledByAssistant
                              ? 'Prérempli • ${cart.lines.length} article(s)'
                              : '${cart.lines.length} article(s)'),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      formatMoney(cart.total),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Encaisser',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartPanel extends ConsumerStatefulWidget {
  final bool compact;
  final VoidCallback? onClose;
  final void Function(Sale sale) onSaleCreated;

  const _CartPanel({
    required this.compact,
    required this.onSaleCreated,
    this.onClose,
  });

  @override
  ConsumerState<_CartPanel> createState() => _CartPanelState();
}

class _CartPanelState extends ConsumerState<_CartPanel> {
  static const _walkIn = '__walkin__';

  final _cashController = TextEditingController();
  final _mobileController = TextEditingController();
  final _mobileRefController = TextEditingController();
  final _noteController = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // Panier préparé par la saisie intelligente : reprend les montants déjà
    // donnés et la note, que l'utilisateur peut modifier avant de valider.
    final cart = ref.read(cartProvider);
    if (cart.tenderedCash != null) {
      _cashController.text = '${cart.tenderedCash}';
    }
    if (cart.tenderedMobile != null) {
      _mobileController.text = '${cart.tenderedMobile}';
    }
    if (cart.note != null) {
      _noteController.text = cart.note!;
    }
  }

  @override
  void dispose() {
    _cashController.dispose();
    _mobileController.dispose();
    _mobileRefController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int get _cash => parseAmount(_cashController.text) ?? 0;
  int get _mobile => parseAmount(_mobileController.text) ?? 0;

  void _clearPaymentFields() {
    _cashController.clear();
    _mobileController.clear();
    _mobileRefController.clear();
    _noteController.clear();
  }

  Future<void> _editGlobalDiscount(CartState cart) async {
    final controller = TextEditingController(
      text: cart.globalDiscount == 0 ? '' : cart.globalDiscount.toString(),
    );
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remise globale'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Montant de la remise (FCFA)',
            helperText: 'Maximum : ${formatMoney(cart.subtotal)}',
            prefixIcon: const Icon(Icons.local_offer_outlined),
          ),
          onSubmitted: (v) =>
              Navigator.of(dialogContext).pop(parseAmount(v) ?? 0),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(0),
            child: const Text('Aucune remise'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext)
                .pop(parseAmount(controller.text) ?? 0),
            child: const Text('Appliquer'),
          ),
        ],
      ),
    );
    if (value != null) {
      ref.read(cartProvider.notifier).setGlobalDiscount(value);
    }
  }

  Future<void> _editLineDiscount(CartLine line) async {
    final controller = TextEditingController(
      text: line.discount == 0 ? '' : line.discount.toString(),
    );
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remise sur ${line.productName}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Remise sur la ligne (FCFA)',
            helperText: 'Maximum : ${formatMoney(line.gross)}',
            prefixIcon: const Icon(Icons.local_offer_outlined),
          ),
          onSubmitted: (v) =>
              Navigator.of(dialogContext).pop(parseAmount(v) ?? 0),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(0),
            child: const Text('Aucune remise'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext)
                .pop(parseAmount(controller.text) ?? 0),
            child: const Text('Appliquer'),
          ),
        ],
      ),
    );
    if (value != null) {
      ref.read(cartProvider.notifier).setLineDiscount(line.productId, value);
    }
  }

  Future<void> _clearCart() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Vider le panier ?',
      message: 'Tous les articles et remises du panier seront retirés.',
      confirmLabel: 'Vider',
    );
    if (!confirmed) return;
    ref.read(cartProvider.notifier).clear();
    _clearPaymentFields();
  }

  Future<void> _submit(CartState cart) async {
    if (_saving) return;
    if (cart.lines.isEmpty) {
      showError(context, const ValidationFailure('Le panier est vide.'));
      return;
    }
    final cash = _cash;
    final mobile = _mobile;
    final tendered = cash + mobile;
    final applied = tendered > cart.total ? cart.total : tendered;
    final credit = cart.total - applied;
    if (cart.total > 0 && credit > 0 && cart.customerId == null) {
      showError(
        context,
        const ValidationFailure(
          'Sélectionnez un client pour une vente à crédit ou un paiement partiel.',
        ),
      );
      return;
    }
    final payments = <SalePaymentInput>[];
    if (cash > 0) {
      payments.add(SalePaymentInput(method: PaymentMethods.cash, amount: cash));
    }
    if (mobile > 0) {
      payments.add(
        SalePaymentInput(
          method: PaymentMethods.mobileMoney,
          amount: mobile,
          reference: _mobileRefController.text.trim().isEmpty
              ? null
              : _mobileRefController.text.trim(),
        ),
      );
    }
    setState(() => _saving = true);
    final services = ref.read(appServicesProvider);
    final shopId = ref.read(activeShopIdProvider);
    final userId = ref.read(sessionProvider).user?.id;
    try {
      if (shopId == null) {
        throw const ValidationFailure('Aucune boutique active.');
      }
      final sale = await services.sales.createSale(
        CreateSaleRequest(
          shopId: shopId,
          userId: userId,
          customerId: cart.customerId,
          lines: cart.lines,
          globalDiscount: cart.globalDiscount,
          payments: payments,
          note: cart.note,
        ),
      );
      ref.read(cartProvider.notifier).clear();
      _clearPaymentFields();
      if (mounted) {
        setState(() => _saving = false);
        widget.onSaleCreated(sale);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final shopId = ref.watch(activeShopIdProvider);
    final customersAsync = shopId == null
        ? const AsyncValue<List<Customer>>.data([])
        : ref.watch(customersStreamProvider(shopId));
    final customers = customersAsync.value ?? const <Customer>[];
    final customerValue = (cart.customerId != null &&
            customers.any((c) => c.id == cart.customerId))
        ? cart.customerId!
        : _walkIn;

    final linesSection = _buildLines(cart);
    final summarySection = _buildSummary(cart, customers, customerValue);

    if (widget.compact) {
      return Column(
        children: [
          _sheetHandle(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (cart.prefilledByAssistant)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: AiPrefillBanner(
                        text:
                            'Panier prérempli par la saisie intelligente — vérifiez les articles, le client et les montants avant d’encaisser.',
                        margin: EdgeInsets.zero,
                      ),
                    ),
                  linesSection,
                  const SizedBox(height: 8),
                  summarySection,
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Row(
            children: [
              const Icon(Icons.shopping_cart_outlined,
                  color: AppColors.primary, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Panier (${cart.itemCount})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (cart.lines.isNotEmpty)
                TextButton(
                  onPressed: _saving ? null : _clearCart,
                  child: const Text('Vider'),
                ),
            ],
          ),
        ),
        if (cart.prefilledByAssistant)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: AiPrefillBanner(
              text:
                  'Panier prérempli par la saisie intelligente — vérifiez avant d’encaisser.',
              margin: EdgeInsets.zero,
            ),
          ),
        Expanded(child: linesSection),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: summarySection,
        ),
      ],
    );
  }

  Widget _sheetHandle() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 6),
      child: Row(
        children: [
          const Icon(Icons.shopping_cart_outlined,
              color: AppColors.primary, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Panier (${ref.watch(cartProvider).itemCount})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (ref.watch(cartProvider).lines.isNotEmpty)
            TextButton(
              onPressed: _saving ? null : _clearCart,
              child: const Text('Vider'),
            ),
          if (widget.onClose != null)
            IconButton(
              tooltip: 'Fermer',
              onPressed: widget.onClose,
              icon: const Icon(Icons.close),
            ),
        ],
      ),
    );
  }

  Widget _buildLines(CartState cart) {
    if (cart.lines.isEmpty) {
      return const EmptyState(
        icon: Icons.shopping_cart_outlined,
        title: 'Panier vide',
        message: 'Touchez un produit pour l’ajouter au panier.',
        padding: EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      );
    }
    return ListView.separated(
      shrinkWrap: widget.compact,
      physics: widget.compact
          ? const NeverScrollableScrollPhysics()
          : const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      itemCount: cart.lines.length,
      separatorBuilder: (_, _) => const Divider(height: 14),
      itemBuilder: (context, index) {
        final line = cart.lines[index];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          line.productName,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        Text(
                          '${formatMoney(line.unitPrice)} / unité'
                          '${line.availableStock <= 0 ? ' • stock épuisé' : ''}',
                          style: const TextStyle(
                              fontSize: 11.5, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (line.discount > 0)
                        Text(
                          formatMoney(line.gross),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      Text(
                        formatMoney(line.lineTotal),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _QtyButton(
                    icon: Icons.remove,
                    onTap: () =>
                        ref.read(cartProvider.notifier).decrement(line.productId),
                  ),
                  SizedBox(
                    width: 34,
                    child: Text(
                      '${line.quantity}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  _QtyButton(
                    icon: Icons.add,
                    onTap: () =>
                        ref.read(cartProvider.notifier).increment(line.productId),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: _saving ? null : () => _editLineDiscount(line),
                    icon: const Icon(Icons.local_offer_outlined, size: 16),
                    label: Text(
                      line.discount > 0
                          ? '- ${formatMoney(line.discount)}'
                          : 'Remise',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Retirer',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => ref
                        .read(cartProvider.notifier)
                        .removeLine(line.productId),
                    icon: const Icon(Icons.delete_outline,
                        size: 20, color: AppColors.danger),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSummary(
    CartState cart,
    List<Customer> customers,
    String customerValue,
  ) {
    final total = cart.total;
    final cash = _cash;
    final mobile = _mobile;
    final tendered = cash + mobile;
    final change = tendered > total ? tendered - total : 0;
    final applied = tendered - change;
    final credit = total - applied;
    final lineDiscounts =
        cart.lines.fold<int>(0, (sum, line) => sum + line.discount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('customer-$customerValue'),
          initialValue: customerValue,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Client',
            prefixIcon: Icon(Icons.person_outline),
            helperText: 'Requis pour une vente à crédit ou partielle',
          ),
          items: [
            const DropdownMenuItem(
              value: _walkIn,
              child: Text('Client de passage'),
            ),
            for (final customer in customers)
              DropdownMenuItem(
                value: customer.id,
                child: Text(
                  customer.phone == null
                      ? customer.name
                      : '${customer.name} • ${customer.phone}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (value) {
            ref.read(cartProvider.notifier).setCustomer(
                  (value == null || value == _walkIn) ? null : value,
                );
          },
        ),
        const SizedBox(height: 10),
        _SummaryLine(label: 'Sous-total', value: formatMoney(cart.subtotal)),
        if (lineDiscounts > 0)
          _SummaryLine(
            label: 'Remises lignes',
            value: '- ${formatMoney(lineDiscounts)}',
            color: AppColors.accent,
          ),
        _SummaryLine(
          label: 'Remise globale',
          value: cart.globalDiscount > 0
              ? '- ${formatMoney(cart.globalDiscount)}'
              : formatMoney(0),
          trailing: TextButton(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: cart.lines.isEmpty ? null : () => _editGlobalDiscount(cart),
            child: const Text('Modifier'),
          ),
        ),
        const Divider(height: 14),
        Row(
          children: [
            Expanded(
              child: Text(
                'Total à payer',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Text(
              formatMoney(total),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: cart.lines.isEmpty || total == 0
                ? null
                : () {
                    final remaining = total - mobile;
                    _cashController.text = remaining < 0 ? '0' : '$remaining';
                    setState(() {});
                  },
            icon: const Icon(Icons.payments_outlined, size: 16),
            label: const Text('Compléter en espèces'),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _cashController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Espèces reçues',
                  prefixIcon: Icon(Icons.payments_outlined, size: 20),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _mobileController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Mobile Money',
                  prefixIcon: Icon(Icons.phone_android_outlined, size: 20),
                  isDense: true,
                ),
              ),
            ),
          ],
        ),
        if (mobile > 0) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _mobileRefController,
            decoration: const InputDecoration(
              labelText: 'Référence Mobile Money (facultatif)',
              prefixIcon: Icon(Icons.tag, size: 20),
              isDense: true,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              _SummaryLine(
                label: 'Reçu',
                value: formatMoney(tendered),
                compact: true,
              ),
              _SummaryLine(
                label: 'Monnaie à rendre',
                value: formatMoney(change),
                color: change > 0 ? AppColors.success : null,
                compact: true,
              ),
              _SummaryLine(
                label: 'Reste à crédit',
                value: formatMoney(credit > 0 ? credit : 0),
                color: credit > 0 ? AppColors.warning : null,
                bold: credit > 0,
                compact: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _saving || cart.lines.isEmpty ? null : () => _submit(cart),
          icon: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.2, color: Colors.white),
                )
              : const Icon(Icons.check_circle_outline),
          label: Text(
            cart.lines.isEmpty
                ? 'Valider la vente'
                : 'Valider • ${formatMoney(total)}',
          ),
        ),
      ],
    );
  }
}

class _QtyButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _QtyButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon, size: 18, color: AppColors.primary),
        ),
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  final bool bold;
  final bool compact;
  final Widget? trailing;

  const _SummaryLine({
    required this.label,
    required this.value,
    this.color,
    this.bold = false,
    this.compact = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 2 : 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: compact ? 12.5 : 13,
                color: AppColors.textSecondary,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          ?trailing,
          Text(
            value,
            style: TextStyle(
              fontSize: compact ? 12.5 : 13,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              color: color ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _DialogLine extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  final bool bold;

  const _DialogLine({
    required this.label,
    required this.value,
    this.color,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

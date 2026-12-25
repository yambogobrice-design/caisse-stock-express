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
import '../domain/entities.dart';

// ---------------------------------------------------------------------------
// Liste des ventes
// ---------------------------------------------------------------------------

enum _SaleFilter { all, completed, credit, cancelled }

class SalesPage extends ConsumerStatefulWidget {
  const SalesPage({super.key});

  @override
  ConsumerState<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends ConsumerState<SalesPage> {
  final _searchController = TextEditingController();
  String _query = '';
  _SaleFilter _filter = _SaleFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shopId = ref.watch(activeShopIdProvider);
    final salesAsync = shopId == null
        ? const AsyncValue<List<Sale>>.data([])
        : ref.watch(salesStreamProvider(shopId));
    final customersAsync = shopId == null
        ? const AsyncValue<List<Customer>>.data([])
        : ref.watch(customersStreamProvider(shopId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ventes'),
        actions: [
          const SyncStatusChip(),
          IconButton(
            tooltip: 'Nouvelle vente',
            onPressed: () => context.go('/pos'),
            icon: const Icon(Icons.add_shopping_cart),
          ),
        ],
      ),
      body: salesAsync.when(
        loading: () => const LoadingView(),
        error: (_, _) => const ErrorView(
          message: 'Impossible de charger les ventes.',
        ),
        data: (sales) {
          final customers = customersAsync.value ?? const <Customer>[];
          final names = {for (final c in customers) c.id: c.name};
          final active = sales.where((s) => !s.isCancelled).toList();
          final revenue = active.fold<int>(0, (sum, s) => sum + s.total);
          final collected = active.fold<int>(0, (sum, s) => sum + s.amountPaid);
          final credit = active.fold<int>(0, (sum, s) => sum + s.creditAmount);

          final query = _query.trim().toLowerCase();
          final filtered = sales.where((sale) {
            switch (_filter) {
              case _SaleFilter.all:
                break;
              case _SaleFilter.completed:
                if (sale.isCancelled) return false;
                break;
              case _SaleFilter.credit:
                if (sale.isCancelled || sale.creditAmount <= 0) return false;
                break;
              case _SaleFilter.cancelled:
                if (!sale.isCancelled) return false;
                break;
            }
            if (query.isEmpty) return true;
            final haystack =
                '${sale.receiptNumber} ${names[sale.customerId] ?? ''}'.toLowerCase();
            return haystack.contains(query);
          }).toList();

          return RefreshIndicator(
            onRefresh: () async {
              final id = ref.read(activeShopIdProvider);
              if (id != null) ref.invalidate(salesStreamProvider(id));
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                ContentConstraint(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _MiniSummary(
                              label: "Chiffre d'affaires",
                              value: formatMoney(revenue),
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _MiniSummary(
                              label: 'Encaissé',
                              value: formatMoney(collected),
                              color: AppColors.success,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _MiniSummary(
                              label: 'À crédit',
                              value: formatMoney(credit),
                              color: AppColors.warning,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SearchField(
                        controller: _searchController,
                        hintText: 'Rechercher un reçu ou un client…',
                        onChanged: (value) => setState(() => _query = value),
                        onClear: () => setState(() => _query = ''),
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _filterChip('Toutes', _SaleFilter.all, sales.length),
                            const SizedBox(width: 8),
                            _filterChip(
                              'Terminées',
                              _SaleFilter.completed,
                              active.length,
                            ),
                            const SizedBox(width: 8),
                            _filterChip(
                              'À crédit',
                              _SaleFilter.credit,
                              sales
                                  .where((s) =>
                                      !s.isCancelled && s.creditAmount > 0)
                                  .length,
                            ),
                            const SizedBox(width: 8),
                            _filterChip(
                              'Annulées',
                              _SaleFilter.cancelled,
                              sales.where((s) => s.isCancelled).length,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (sales.isEmpty)
                        EmptyState(
                          icon: Icons.receipt_long_outlined,
                          title: 'Aucune vente',
                          message:
                              'Encaissez votre première vente depuis la caisse : elle apparaîtra ici avec son reçu.',
                          actionLabel: 'Ouvrir la caisse',
                          onAction: () => context.go('/pos'),
                        )
                      else if (filtered.isEmpty)
                        const EmptyState(
                          icon: Icons.search_off,
                          title: 'Aucune vente trouvée',
                          message: 'Modifiez la recherche ou le filtre sélectionné.',
                        )
                      else
                        for (final sale in filtered) ...[
                          _SaleCard(
                            sale: sale,
                            customerName: sale.customerId == null
                                ? 'Client de passage'
                                : (names[sale.customerId] ?? 'Client supprimé'),
                            onTap: () => context.push('/sales/${sale.id}'),
                          ),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _filterChip(String label, _SaleFilter value, int count) {
    return ChoiceChip(
      label: Text('$label ($count)'),
      selected: _filter == value,
      showCheckmark: false,
      onSelected: (_) => setState(() => _filter = value),
    );
  }
}

class _MiniSummary extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniSummary({
    required this.label,
    required this.value,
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
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SaleCard extends StatelessWidget {
  final Sale sale;
  final String customerName;
  final VoidCallback onTap;

  const _SaleCard({
    required this.sale,
    required this.customerName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: sale.isCancelled
                  ? AppColors.dangerSoft
                  : AppColors.primaryLight,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              sale.isCancelled ? Icons.block : Icons.receipt_long_outlined,
              color: sale.isCancelled ? AppColors.danger : AppColors.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        sale.receiptNumber,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (sale.isCancelled)
                      const StatusBadge(
                        label: 'Annulée',
                        color: AppColors.danger,
                        background: AppColors.dangerSoft,
                      )
                    else if (sale.creditAmount > 0)
                      const StatusBadge(
                        label: 'Crédit',
                        color: AppColors.warning,
                        background: AppColors.accentSoft,
                      )
                    else
                      const StatusBadge(label: 'Payée'),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '$customerName • ${formatDateTimeIso(sale.saleDate)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  SalePaymentMethods.label(sale.paymentMethod),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatMoney(sale.total),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                ),
              ),
              if (sale.creditAmount > 0 && !sale.isCancelled)
                Text(
                  'Reste ${formatMoney(sale.creditAmount)}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Détail d'une vente
// ---------------------------------------------------------------------------

class SaleDetailPage extends ConsumerStatefulWidget {
  final String saleId;

  const SaleDetailPage({super.key, required this.saleId});

  @override
  ConsumerState<SaleDetailPage> createState() => _SaleDetailPageState();
}

class _SaleDetailPageState extends ConsumerState<SaleDetailPage> {
  SaleDetails? _details;
  Customer? _customer;
  bool _loading = true;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final services = ref.read(appServicesProvider);
    try {
      final details = await services.sales.getSaleDetails(widget.saleId);
      if (details == null) {
        throw const NotFoundFailure('Vente introuvable.');
      }
      Customer? customer;
      if (details.sale.customerId != null) {
        customer = await services.customers.getCustomer(details.sale.customerId!);
      }
      if (!mounted) return;
      setState(() {
        _details = details;
        _customer = customer;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = failureMessage(error);
        _loading = false;
      });
    }
  }

  Future<void> _cancel() async {
    final details = _details;
    if (details == null || _busy) return;
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Annuler cette vente ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'La vente ${details.sale.receiptNumber} sera marquée annulée. '
              'Le stock des articles sera restauré et le crédit éventuel sera annulé.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Motif de l’annulation (facultatif)',
                prefixIcon: Icon(Icons.notes_outlined),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Retour'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Annuler la vente'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(appServicesProvider).sales.cancelSale(
            widget.saleId,
            reason: reasonController.text.trim().isEmpty
                ? null
                : reasonController.text.trim(),
          );
      if (!mounted) return;
      showSuccess(context, 'Vente annulée et stock restauré.');
      await _load();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareReceipt() async {
    final details = _details;
    final shop = ref.read(activeShopProvider).value;
    if (details == null || shop == null || _busy) return;
    setState(() => _busy = true);
    try {
      final file = await ref.read(appServicesProvider).exporter.buildReceiptPdf(
            details: details,
            shop: shop,
            customer: _customer,
          );
      await ref.read(appServicesProvider).exporter.shareFile(
            file,
            subject: 'Reçu ${details.sale.receiptNumber}',
            text: 'Reçu de vente ${details.sale.receiptNumber} — ${shop.name}',
          );
    } catch (error) {
      if (mounted) {
        showError(
          context,
          StateError(
            'Impossible de générer ou partager le reçu. Vérifiez l’espace de stockage disponible.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = _details;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Détail de la vente'),
        actions: [
          if (details != null)
            IconButton(
              tooltip: 'Partager le reçu PDF',
              onPressed: _busy ? null : _shareReceipt,
              icon: const Icon(Icons.picture_as_pdf_outlined),
            ),
        ],
      ),
      body: _loading
          ? const LoadingView()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : details == null
                  ? const SizedBox.shrink()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                        children: [
                          ContentConstraint(
                            maxWidth: 760,
                            padding: EdgeInsets.zero,
                            child: _buildContent(details),
                          ),
                        ],
                      ),
                    ),
    );
  }

  Widget _buildContent(SaleDetails details) {
    final sale = details.sale;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: sale.isCancelled
                  ? [AppColors.danger, const Color(0xFF991B1B)]
                  : [AppColors.primary, AppColors.primaryDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.receipt_long_outlined,
                      color: Colors.white, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      sale.receiptNumber,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      sale.isCancelled ? 'Annulée' : 'Terminée',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                formatDateTimeIso(sale.saleDate),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 13,
                ),
              ),
              Text(
                'Client : ${_customer?.name ?? (sale.customerId == null ? 'Client de passage' : 'Client supprimé')}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                formatMoney(sale.total),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 28,
                ),
              ),
            ],
          ),
        ),
        if (sale.isCancelled && sale.note != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.dangerSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline, color: AppColors.danger, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Motif d’annulation : ${sale.note}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SectionHeader('Articles'),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (final item in details.items)
                ListTile(
                  dense: true,
                  leading: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${item.quantity}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  title: Text(
                    item.productName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${formatMoney(item.unitPrice)} × ${item.quantity}'
                    '${item.discount > 0 ? ' • remise ${formatMoney(item.discount)}' : ''}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Text(
                    formatMoney(item.lineTotal),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ),
        const SectionHeader('Paiements'),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              if (details.payments.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(14),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Aucun paiement immédiat : vente intégralement à crédit.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                )
              else
                for (final payment in details.payments)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.payments_outlined,
                        color: AppColors.primary),
                    title: Text(PaymentMethods.label(payment.method)),
                    subtitle: payment.reference == null
                        ? null
                        : Text('Réf. ${payment.reference}'),
                    trailing: Text(
                      formatMoney(payment.amount),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
            ],
          ),
        ),
        const SectionHeader('Montants'),
        AppCard(
          child: Column(
            children: [
              _amountRow('Sous-total', formatMoney(sale.subtotal)),
              _amountRow('Remise', '- ${formatMoney(sale.discount)}'),
              const Divider(height: 18),
              _amountRow('Total', formatMoney(sale.total), bold: true),
              _amountRow('Montant payé', formatMoney(sale.amountPaid)),
              if (sale.changeGiven > 0)
                _amountRow(
                  'Monnaie rendue',
                  formatMoney(sale.changeGiven),
                  color: AppColors.success,
                ),
              if (sale.creditAmount > 0)
                _amountRow(
                  'Reste à crédit',
                  formatMoney(sale.creditAmount),
                  color: AppColors.warning,
                  bold: true,
                ),
              if (sale.note != null && !sale.isCancelled) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Note : ${sale.note}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _shareReceipt,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Reçu PDF'),
              ),
            ),
            if (!sale.isCancelled) ...[
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.danger,
                  ),
                  onPressed: _busy ? null : _cancel,
                  icon: const Icon(Icons.block),
                  label: const Text('Annuler'),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _amountRow(
    String label,
    String value, {
    bool bold = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              color: color ?? AppColors.textPrimary,
              fontSize: bold ? 15 : 13.5,
            ),
          ),
        ],
      ),
    );
  }
}

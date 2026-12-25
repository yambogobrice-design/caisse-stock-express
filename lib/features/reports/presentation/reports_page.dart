import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_ranges.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/period_selector.dart';
import '../../../core/widgets/sync_chip.dart';
import '../../auth/domain/entities.dart';
import '../../customers/domain/entities.dart';
import '../../sales/domain/entities.dart';
import '../domain/entities.dart';

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  ReportBundle? _bundle;
  Object? _error;
  bool _loading = true;
  bool _exporting = false;

  DatePeriod? _loadedPeriod;
  String? _loadedShopId;

  Future<void> _load(Shop shop, DatePeriod period, {bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final bundle = await ref.read(appServicesProvider).reports.buildReport(
            shop: shop,
            period: period,
          );
      if (!mounted) return;
      setState(() {
        _bundle = bundle;
        _error = null;
        _loading = false;
        _loadedPeriod = period;
        _loadedShopId = shop.id;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
        _loadedPeriod = period;
        _loadedShopId = shop.id;
      });
    }
  }

  Future<void> _exportPdf() async {
    final bundle = _bundle;
    if (bundle == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final file = await ref.read(appServicesProvider).exporter.buildReportPdf(bundle);
      if (!mounted) return;
      await _share(file, 'Rapport PDF');
    } catch (error) {
      if (mounted) {
        showError(
          context,
          StateError(
            'Export PDF impossible : ${failureMessage(error)}',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportCsv() async {
    final bundle = _bundle;
    if (bundle == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final file = await ref.read(appServicesProvider).exporter.buildReportCsv(bundle);
      if (!mounted) return;
      await _share(file, 'Rapport CSV');
    } catch (error) {
      if (mounted) {
        showError(
          context,
          StateError(
            'Export CSV impossible : ${failureMessage(error)}',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _share(File file, String kind) async {
    await ref.read(appServicesProvider).exporter.shareFile(
          file,
          subject: '$kind — ${_bundle?.shop.name ?? ''}',
          text: 'Rapport financier ${_bundle?.shop.name ?? ''}',
        );
    if (mounted) {
      showSuccess(context, '$kind généré : ${file.path}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final period = ref.watch(reportPeriodProvider);
    final shopAsync = ref.watch(activeShopProvider);
    final shop = shopAsync.value;

    if (shop == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Rapports'),
          actions: const [SyncStatusChip()],
        ),
        body: shopAsync.isLoading
            ? const LoadingView()
            : const EmptyState(
                icon: Icons.storefront_outlined,
                title: 'Aucune boutique active',
                message: 'Sélectionnez une boutique pour générer des rapports.',
              ),
      );
    }

    if (_loadedPeriod != period || _loadedShopId != shop.id) {
      // Planifie le chargement après le frame courant pour éviter setState
      // pendant le build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_loadedPeriod == period && _loadedShopId == shop.id) return;
        _load(shop, period);
      });
    }

    final bundle = _bundle;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rapports'),
        actions: const [SyncStatusChip()],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(shop, period, showSpinner: false),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            ContentConstraint(
              maxWidth: 980,
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PeriodSelector(
                    period: period,
                    onPresetSelected: (preset) {
                      ref.read(reportPeriodProvider.notifier).setPreset(preset);
                    },
                    onCustomSelected: (start, end) {
                      ref
                          .read(reportPeriodProvider.notifier)
                          .setCustom(start, end);
                    },
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${periodDisplayLabel(period)} • ${shop.name}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed:
                              bundle == null || _exporting ? null : _exportPdf,
                          icon: _exporting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.picture_as_pdf_outlined),
                          label: const Text('PDF'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed:
                              bundle == null || _exporting ? null : _exportCsv,
                          icon: const Icon(Icons.table_chart_outlined),
                          label: const Text('CSV (Excel)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_loading && bundle == null)
                    const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: LoadingView(label: 'Génération du rapport…'),
                    )
                  else if (_error != null && bundle == null)
                    ErrorView(
                      message: failureMessage(_error!),
                      onRetry: () => _load(shop, period),
                    )
                  else if (bundle != null) ...[
                    if (_loading) const LinearProgressIndicator(minHeight: 2),
                    _ReportBody(bundle: bundle),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  final ReportBundle bundle;

  const _ReportBody({required this.bundle});

  @override
  Widget build(BuildContext context) {
    final s = bundle.summary;
    final period = bundle.period;
    final lastDay = period.end.subtract(const Duration(days: 1));
    final productNames = {for (final p in bundle.products) p.id: p.name};
    final completedSales =
        bundle.salesDetails.where((d) => !d.sale.isCancelled).toList();
    final stockValue = bundle.products.fold<int>(0, (sum, p) => sum + p.stockValue);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Synthèse financière
        const SectionHeader('Synthèse financière', padding: EdgeInsets.only(top: 4, bottom: 10)),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 720 ? 4 : 2;
            final spacing = 10.0;
            final width =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            Widget cell(Widget child) => SizedBox(width: width, child: child);
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                cell(_FigureCard(
                  label: "Chiffre d'affaires",
                  value: formatMoney(s.revenue),
                  icon: Icons.trending_up,
                  color: AppColors.primary,
                  background: AppColors.primaryLight,
                  help: 'Ventes terminées',
                )),
                cell(_FigureCard(
                  label: 'Encaissements',
                  value: formatMoney(s.totalCollected),
                  icon: Icons.payments_outlined,
                  color: AppColors.info,
                  background: const Color(0xFFDBEAFE),
                  help: 'Ventes + crédits + recettes',
                )),
                cell(_FigureCard(
                  label: 'Dépenses',
                  value: formatMoney(s.expenses),
                  icon: Icons.trending_down,
                  color: AppColors.danger,
                  background: AppColors.dangerSoft,
                  help: 'Charges de la période',
                )),
                cell(_FigureCard(
                  label: 'Bénéfice net',
                  value: formatMoney(s.netProfit),
                  icon: Icons.account_balance_wallet_outlined,
                  color: s.netProfit >= 0 ? AppColors.success : AppColors.danger,
                  background: s.netProfit >= 0
                      ? AppColors.primaryLight
                      : AppColors.dangerSoft,
                  help: 'Marge + recettes − dépenses',
                )),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Du chiffre d'affaires au bénéfice",
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              const SizedBox(height: 8),
              _MoneyRow(label: "Chiffre d'affaires (ventes terminées)", amount: s.revenue),
              _MoneyRow(label: '− Coût des marchandises vendues', amount: -s.cogs, muted: true),
              _MoneyRow(label: '= Marge brute', amount: s.grossMargin, bold: true),
              _MoneyRow(label: '+ Recettes diverses', amount: s.otherIncome),
              _MoneyRow(label: '− Dépenses', amount: -s.expenses),
              const Divider(height: 16),
              _MoneyRow(
                label: '= Bénéfice net estimé',
                amount: s.netProfit,
                bold: true,
                color: s.netProfit >= 0 ? AppColors.success : AppColors.danger,
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Le chiffre d’affaires mesure les ventes facturées. Les encaissements mesurent l’argent réellement reçu. '
                  'Le bénéfice retire le coût d’achat des marchandises vendues et les charges : ce sont trois indicateurs différents.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ),
            ],
          ),
        ),

        // Encaissements et trésorerie
        const SectionHeader('Encaissements & trésorerie'),
        AppCard(
          child: Column(
            children: [
              _MoneyRow(label: 'Ventes encaissées immédiatement', amount: s.salesCollected),
              _MoneyRow(label: 'Remboursements de crédits reçus', amount: s.debtsCollected),
              _MoneyRow(label: 'Recettes diverses', amount: s.otherIncome),
              const Divider(height: 16),
              _MoneyRow(
                label: 'Total encaissé',
                amount: s.totalCollected,
                bold: true,
                color: AppColors.info,
              ),
              _MoneyRow(
                label: 'Crédits accordés sur la période',
                amount: s.creditGranted,
                color: AppColors.warning,
              ),
              const Divider(height: 16),
              _MoneyRow(label: 'Ventes en espèces', amount: bundle.cashFlow.salesCash),
              _MoneyRow(
                label: 'Remboursements en espèces',
                amount: bundle.cashFlow.debtRepaymentsCash,
              ),
              _MoneyRow(label: 'Recettes en espèces', amount: bundle.cashFlow.otherIncomeCash),
              _MoneyRow(label: 'Dépenses payées en espèces', amount: -bundle.cashFlow.expensesCash),
              _MoneyRow(label: 'Monnaie rendue', amount: -bundle.cashFlow.saleChange),
              const Divider(height: 16),
              _MoneyRow(
                label: 'Variation nette de la caisse',
                amount: bundle.cashFlow.net,
                bold: true,
                color: bundle.cashFlow.net >= 0 ? AppColors.primary : AppColors.danger,
              ),
            ],
          ),
        ),

        // Ventes
        SectionHeader('Ventes (${completedSales.length})',
            trailing: Text(
              '${s.salesCount} vente(s) • ${formatDate(period.start)} → ${formatDate(lastDay)}',
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            )),
        if (bundle.salesDetails.isEmpty)
          const AppCard(
            child: Text(
              'Aucune vente sur la période sélectionnée.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
            child: Column(
              children: [
                for (final detail in bundle.salesDetails)
                  _SaleRow(
                    details: detail,
                    productNames: productNames,
                    customerName: detail.sale.customerId == null
                        ? 'Client de passage'
                        : (bundle.customers
                                .where((c) => c.id == detail.sale.customerId)
                                .map((c) => c.name)
                                .firstOrNull ??
                            'Client supprimé'),
                  ),
              ],
            ),
          ),

        // Dépenses & recettes
        SectionHeader('Dépenses (${bundle.expenses.length})'),
        if (bundle.expenses.isEmpty)
          const AppCard(
            child: Text(
              'Aucune dépense enregistrée sur la période.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
            child: Column(
              children: [
                for (final e in bundle.expenses)
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    leading: const Icon(Icons.receipt_long_outlined,
                        color: AppColors.danger, size: 20),
                    title: Text(e.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      '${formatDateIso(e.spentAt)} • ${e.method}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: Text(
                      '- ${formatMoney(e.amount)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        const SectionHeader('Recettes diverses'),
        if (bundle.incomes.isEmpty)
          const AppCard(
            child: Text(
              'Aucune recette diverse sur la période.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
            child: Column(
              children: [
                for (final i in bundle.incomes)
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    leading: const Icon(Icons.savings_outlined,
                        color: AppColors.success, size: 20),
                    title: Text(i.source, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      '${formatDateIso(i.receivedAt)}${i.category == null ? '' : ' • ${i.category}'}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: Text(
                      '+ ${formatMoney(i.amount)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.success,
                      ),
                    ),
                  ),
              ],
            ),
          ),

        // Créances clients
        SectionHeader('Créances clients en cours (${bundle.openDebts.length})'),
        if (bundle.openDebts.isEmpty)
          const AppCard(
            child: Text(
              'Aucun crédit client en cours. Tous les comptes sont soldés.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
            child: Column(
              children: [
                for (final Debt debt in bundle.openDebts)
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    leading: const Icon(Icons.handshake_outlined,
                        color: AppColors.warning, size: 20),
                    title: Text(
                      bundle.customers
                              .where((c) => c.id == debt.customerId)
                              .map((c) => c.name)
                              .firstOrNull ??
                          'Client supprimé',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      'Initial ${formatMoney(debt.principal)} • remboursé ${formatMoney(debt.paidAmount)}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: Text(
                      formatMoney(debt.remaining),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
              ],
            ),
          ),

        // Tontines
        SectionHeader('Tontines (${bundle.tontines.length})'),
        if (bundle.tontines.isEmpty)
          const AppCard(
            child: Text(
              'Aucune tontine enregistrée.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          for (final report in bundle.tontines) ...[
            AppCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          report.tontine.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        'Solde ${formatMoney(report.stats.balance)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Membres : ${report.stats.membersCount} • Collecté : ${formatMoney(report.stats.totalCollected)} '
                    '• Distribué : ${formatMoney(report.stats.totalDistributed)}'
                    '${report.stats.lateTotal > 0 ? ' • Retards : ${formatMoney(report.stats.lateTotal)}' : ''}',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],

        // Stock
        const SectionHeader('Stock'),
        AppCard(
          child: Column(
            children: [
              _PlainRow(label: 'Produits suivis', value: '${bundle.products.length}'),
              _PlainRow(label: 'Valeur du stock (prix d’achat)', value: formatMoney(stockValue)),
              _PlainRow(
                label: 'Ruptures de stock',
                value: '${bundle.products.where((p) => p.stockQty <= 0).length}',
                valueColor: bundle.products.any((p) => p.stockQty <= 0)
                    ? AppColors.danger
                    : AppColors.success,
              ),
              _PlainRow(
                label: 'Alertes de stock faible',
                value:
                    '${bundle.products.where((p) => p.stockQty > 0 && p.stockQty <= p.alertThreshold).length}',
                valueColor: AppColors.warning,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Rapport généré le ${formatDateTime(bundle.generatedAt)} • ${bundle.shop.name}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

class _FigureCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final Color background;
  final String help;

  const _FigureCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.background,
    required this.help,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 17),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
          Text(
            help,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _MoneyRow extends StatelessWidget {
  final String label;
  final int amount;
  final bool bold;
  final bool muted;
  final Color? color;

  const _MoneyRow({
    required this.label,
    required this.amount,
    this.bold = false,
    this.muted = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: muted ? AppColors.textSecondary : AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatMoney(amount),
            style: TextStyle(
              fontSize: bold ? 14.5 : 13,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              color: color ?? (amount < 0 ? AppColors.danger : AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlainRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _PlainRow({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SaleRow extends StatelessWidget {
  final SaleDetails details;
  final Map<String, String> productNames;
  final String customerName;

  const _SaleRow({
    required this.details,
    required this.productNames,
    required this.customerName,
  });

  @override
  Widget build(BuildContext context) {
    final sale = details.sale;
    final items = details.items
        .map((i) => '${i.quantity}× ${i.productName}')
        .join(', ');
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      leading: Icon(
        sale.isCancelled ? Icons.block : Icons.receipt_long_outlined,
        color: sale.isCancelled ? AppColors.danger : AppColors.primary,
        size: 20,
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              sale.receiptNumber,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
          Text(
            sale.isCancelled ? 'Annulée' : formatMoney(sale.total),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: sale.isCancelled ? AppColors.danger : AppColors.textPrimary,
              decoration: sale.isCancelled ? TextDecoration.lineThrough : null,
            ),
          ),
        ],
      ),
      subtitle: Text(
        '${formatDateTimeIso(sale.saleDate)} • $customerName\n$items'
        '${sale.creditAmount > 0 && !sale.isCancelled ? '\nCrédit : ${formatMoney(sale.creditAmount)}' : ''}',
        style: const TextStyle(fontSize: 11.5, height: 1.35),
      ),
    );
  }
}

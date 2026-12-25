import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_ranges.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/period_selector.dart';
import '../../../core/widgets/sync_chip.dart';
import '../domain/entities.dart';

/// Statistiques réelles de la boutique active pour la période sélectionnée.
final dashboardStatsProvider =
    FutureProvider.autoDispose<DashboardStats>((ref) async {
  final shopId = ref.watch(activeShopIdProvider);
  if (shopId == null) {
    throw const NotFoundFailure('Aucune boutique active.');
  }
  final period = ref.watch(dashboardPeriodProvider);
  return ref.watch(appServicesProvider).dashboard.getStats(shopId, period);
});

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shop = ref.watch(activeShopProvider).value;
    final period = ref.watch(dashboardPeriodProvider);
    final statsAsync = ref.watch(dashboardStatsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Tableau de bord'),
            if (shop != null)
              Text(
                shop.name,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
        actions: const [SyncStatusChip()],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(dashboardStatsProvider);
          try {
            await ref.read(dashboardStatsProvider.future);
          } catch (_) {
            // L'erreur est affichée par l'AsyncValue.
          }
        },
        child: statsAsync.when(
          loading: () => const LoadingView(label: 'Calcul des indicateurs…'),
          error: (error, _) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const SizedBox(height: 80),
              ErrorView(
                message: failureMessage(error),
                onRetry: () => ref.invalidate(dashboardStatsProvider),
              ),
            ],
          ),
          data: (stats) => _DashboardContent(stats: stats, period: period),
        ),
      ),
    );
  }
}

class _DashboardContent extends ConsumerWidget {
  final DashboardStats stats;
  final DatePeriod period;

  const _DashboardContent({required this.stats, required this.period});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isEmpty = stats.productCount == 0 && stats.salesCount == 0;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        ContentConstraint(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PeriodSelector(
                period: period,
                onPresetSelected: (preset) => ref
                    .read(dashboardPeriodProvider.notifier)
                    .setPreset(preset),
                onCustomSelected: (start, end) => ref
                    .read(dashboardPeriodProvider.notifier)
                    .setCustom(start, end),
              ),
              const SizedBox(height: 14),
              _QuickEntryBanner(onTap: () => context.push('/assistant')),
              const SizedBox(height: 14),
              if (isEmpty) ...[
                _WelcomeCard(),
                const SizedBox(height: 16),
              ],
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 760
                      ? 4
                      : (constraints.maxWidth >= 520 ? 3 : 2);
                  final cards = [
                    StatCard(
                      title: "Chiffre d'affaires",
                      value: formatMoney(stats.revenue),
                      icon: Icons.trending_up,
                      color: AppColors.primary,
                      background: AppColors.primaryLight,
                      subtitle: '${stats.salesCount} vente(s)',
                    ),
                    StatCard(
                      title: 'Bénéfice net',
                      value: formatMoney(stats.netProfit),
                      icon: Icons.savings_outlined,
                      color: stats.netProfit >= 0
                          ? AppColors.success
                          : AppColors.danger,
                      background: stats.netProfit >= 0
                          ? AppColors.primaryLight
                          : AppColors.dangerSoft,
                      subtitle:
                          'Marge brute ${formatMoney(stats.grossMargin)}',
                    ),
                    StatCard(
                      title: 'Dépenses',
                      value: formatMoney(stats.expenses),
                      icon: Icons.receipt_long_outlined,
                      color: AppColors.accent,
                      background: AppColors.accentSoft,
                      subtitle:
                          'Recettes hors ventes ${formatMoney(stats.otherIncome)}',
                    ),
                    StatCard(
                      title: 'Solde de caisse',
                      value: formatMoney(stats.cashBalance),
                      icon: Icons.account_balance_wallet_outlined,
                      color: AppColors.info,
                      background: const Color(0xFFDBEAFE),
                      subtitle: 'Espèces disponibles',
                      onTap: () => context.push('/cash'),
                    ),
                    StatCard(
                      title: 'Crédits en cours',
                      value: formatMoney(stats.creditOutstanding),
                      icon: Icons.handshake_outlined,
                      color: AppColors.warning,
                      background: AppColors.accentSoft,
                      subtitle: 'Restant à encaisser',
                      onTap: () => context.push('/debts'),
                    ),
                    StatCard(
                      title: 'Ruptures',
                      value: '${stats.outOfStockCount}',
                      icon: Icons.production_quantity_limits,
                      color: stats.outOfStockCount > 0
                          ? AppColors.danger
                          : AppColors.success,
                      background: stats.outOfStockCount > 0
                          ? AppColors.dangerSoft
                          : AppColors.primaryLight,
                      subtitle: 'Produits à zéro',
                      onTap: () => context.go('/stock'),
                    ),
                    StatCard(
                      title: 'Stock faible',
                      value: '${stats.lowStockCount}',
                      icon: Icons.warning_amber_rounded,
                      color: AppColors.warning,
                      background: AppColors.accentSoft,
                      subtitle: 'Sous le seuil d’alerte',
                      onTap: () => context.go('/stock'),
                    ),
                    StatCard(
                      title: 'Produits',
                      value: '${stats.productCount}',
                      icon: Icons.inventory_2_outlined,
                      color: AppColors.primary,
                      background: AppColors.surfaceGrey,
                      subtitle: 'Actifs au catalogue',
                      onTap: () => context.go('/products'),
                    ),
                  ];
                  return GridView.count(
                    crossAxisCount: columns,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: columns >= 4 ? 1.45 : 1.22,
                    children: cards,
                  );
                },
              ),
              const SectionHeader('Évolution des ventes'),
              AppCard(
                padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${formatMoney(stats.revenue)} encaissés facturés sur la période',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 190,
                      child: _SalesBarChart(series: stats.salesSeries),
                    ),
                  ],
                ),
              ),
              const SectionHeader('Meilleures ventes'),
              if (stats.topProducts.isEmpty)
                const AppCard(
                  child: Text(
                    'Aucune vente sur la période : les produits les plus vendus apparaîtront ici.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              else
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      for (var i = 0; i < stats.topProducts.length; i++)
                        _TopProductTile(
                          rank: i + 1,
                          product: stats.topProducts[i],
                          maxRevenue: stats.topProducts
                              .map((p) => p.revenue)
                              .reduce(math.max),
                        ),
                    ],
                  ),
                ),
              SectionHeader(
                'Dernières ventes',
                trailing: TextButton(
                  onPressed: () => context.push('/sales').then((_) {
                    // Retour à l'écran : les statistiques sont recalculées.
                  }),
                  child: const Text('Tout voir'),
                ),
              ),
              if (stats.recentSales.isEmpty)
                const AppCard(
                  child: Text(
                    'Aucune vente enregistrée pour le moment.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              else
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (final sale in stats.recentSales)
                        ListTile(
                          onTap: () => context.push('/sales/${sale.id}').then((_) {
                            ref.invalidate(dashboardStatsProvider);
                          }),
                          leading: CircleAvatar(
                            backgroundColor: sale.isCancelled
                                ? AppColors.dangerSoft
                                : AppColors.primaryLight,
                            child: Icon(
                              sale.isCancelled
                                  ? Icons.block
                                  : Icons.receipt_long_outlined,
                              color: sale.isCancelled
                                  ? AppColors.danger
                                  : AppColors.primary,
                              size: 20,
                            ),
                          ),
                          title: Text(
                            sale.receiptNumber,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${formatDateTimeIso(sale.saleDate)} • ${SalePaymentMethods.label(sale.paymentMethod)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                formatMoney(sale.total),
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              if (sale.isCancelled)
                                const Text(
                                  'Annulée',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.danger,
                                    fontWeight: FontWeight.w700,
                                  ),
                                )
                              else if (sale.creditAmount > 0)
                                Text(
                                  'Crédit ${formatMoney(sale.creditAmount)}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.warning,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickEntryBanner extends StatelessWidget {
  final VoidCallback onTap;

  const _QuickEntryBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      color: AppColors.accentSoft,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.auto_awesome,
                color: AppColors.accent, size: 22),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Saisie rapide',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Écrivez une phrase, l’app remplit le formulaire (IA locale, hors ligne)',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right, color: AppColors.textSecondary),
        ],
      ),
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.rocket_launch_outlined, color: Colors.white),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Bien démarrer avec votre boutique',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Ajoutez vos produits, puis encaissez votre première vente. '
            'Tout fonctionne même sans connexion Internet.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => context.push('/products/new'),
                icon: const Icon(Icons.add),
                label: const Text('Ajouter un produit'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white54),
                ),
                onPressed: () => context.go('/pos'),
                icon: const Icon(Icons.point_of_sale),
                label: const Text('Ouvrir la caisse'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TopProductTile extends StatelessWidget {
  final int rank;
  final TopProduct product;
  final int maxRevenue;

  const _TopProductTile({
    required this.rank,
    required this.product,
    required this.maxRevenue,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = maxRevenue <= 0 ? 0.0 : product.revenue / maxRevenue;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: rank == 1 ? AppColors.accent : AppColors.surfaceGrey,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              '$rank',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: rank == 1 ? Colors.white : AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: ratio.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: AppColors.surfaceGrey,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatMoney(product.revenue),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              Text(
                '${product.quantity} vendu(s)',
                style: const TextStyle(
                    fontSize: 11, color: AppColors.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SalesBarChart extends StatelessWidget {
  final List<DailySalesPoint> series;

  const _SalesBarChart({required this.series});

  @override
  Widget build(BuildContext context) {
    if (series.isEmpty) {
      return const Center(
        child: Text(
          'Aucune donnée sur la période.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      );
    }
    final maxValue = series.map((p) => p.revenue).fold<int>(0, math.max);
    final maxY = maxValue <= 0 ? 10.0 : maxValue * 1.2;
    final labelStep = math.max(1, (series.length / 6).ceil());
    final barWidth = series.length > 16 ? 5.0 : (series.length > 8 ? 8.0 : 14.0);

    return BarChart(
      BarChartData(
        maxY: maxY,
        minY: 0,
        alignment: BarChartAlignment.spaceAround,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxY / 4,
          getDrawingHorizontalLine: (value) => const FlLine(
            color: AppColors.border,
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 46,
              interval: maxY / 4,
              getTitlesWidget: (value, meta) {
                if (value == 0) return const SizedBox.shrink();
                final label = value >= 1000000
                    ? '${(value / 1000000).toStringAsFixed(1)}M'
                    : (value >= 1000
                        ? '${(value / 1000).toStringAsFixed(0)}k'
                        : value.toStringAsFixed(0));
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    label,
                    style: const TextStyle(
                        fontSize: 10, color: AppColors.textSecondary),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              interval: 1,
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (index < 0 || index >= series.length) {
                  return const SizedBox.shrink();
                }
                if (index % labelStep != 0 && index != series.length - 1) {
                  return const SizedBox.shrink();
                }
                final day = series[index].day;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}',
                    style: const TextStyle(
                        fontSize: 9, color: AppColors.textSecondary),
                  ),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          enabled: true,
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AppColors.textPrimary,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final point = series[group.x];
              return BarTooltipItem(
                '${formatDate(point.day)}\n${formatMoney(point.revenue)}\n${point.salesCount} vente(s)',
                const TextStyle(
                    color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < series.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: series[i].revenue.toDouble(),
                  width: barWidth,
                  color: series[i].revenue > 0
                      ? AppColors.primary
                      : AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

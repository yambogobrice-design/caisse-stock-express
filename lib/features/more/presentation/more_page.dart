import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/sync_chip.dart';
import '../../assistant/presentation/assistant_providers.dart';
import '../../auth/presentation/shop_pages.dart';
import '../../customers/domain/entities.dart';
import '../../products/domain/entities.dart';

class MorePage extends ConsumerWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    final activeShop = ref.watch(activeShopProvider).value;
    final shopId = activeShop?.id;
    final products = shopId == null
        ? const <Product>[]
        : (ref.watch(productsStreamProvider(shopId)).value ?? const <Product>[]);
    final debts = shopId == null
        ? const <Debt>[]
        : (ref.watch(allDebtsStreamProvider(shopId)).value ?? const <Debt>[]);
    final openDebtsCount = debts.where((d) => d.isOpen).length;
    final lowStockCount = products
        .where((p) =>
            !p.archived &&
            p.stockQty > 0 &&
            p.stockQty <= p.alertThreshold)
        .length;
    final outOfStockCount = products
        .where((p) => !p.archived && p.stockQty <= 0)
        .length;
    final syncStatus = ref.watch(syncStatusProvider).value ??
        ref.read(appServicesProvider).sync.currentStatus;
    final assistantAvailability =
        ref.watch(assistantAvailabilityProvider).value;
    final assistantSubtitle = switch (assistantAvailability) {
      AssistantAvailability.installed =>
        'IA locale prête • fonctionne hors ligne',
      AssistantAvailability.notInstalled =>
        'IA locale • modèle à télécharger (2,6 Go)',
      AssistantAvailability.unsupported =>
        'IA locale indisponible sur cet appareil',
      null => 'Saisie par phrase (Gemma 4 E2B)',
    };

    final entries = <_MenuEntry>[
      _MenuEntry(
        label: 'Saisie rapide',
        subtitle: assistantSubtitle,
        icon: Icons.auto_awesome_outlined,
        color: AppColors.accent,
        background: AppColors.accentSoft,
        route: '/assistant',
      ),
      _MenuEntry(
        label: 'Ventes',
        subtitle: 'Historique & reçus',
        icon: Icons.receipt_long_outlined,
        color: AppColors.primary,
        background: AppColors.primaryLight,
        route: '/sales',
      ),
      _MenuEntry(
        label: 'Crédits clients',
        subtitle: openDebtsCount > 0
            ? '$openDebtsCount crédit(s) en cours'
            : 'Créances & remboursements',
        icon: Icons.handshake_outlined,
        color: AppColors.warning,
        background: AppColors.accentSoft,
        route: '/debts',
        badge: openDebtsCount > 0 ? '$openDebtsCount' : null,
      ),
      _MenuEntry(
        label: 'Clients',
        subtitle: 'Fiches & historique',
        icon: Icons.people_outline,
        color: const Color(0xFF7C3AED),
        background: const Color(0xFFEDE9FE),
        route: '/customers',
      ),
      _MenuEntry(
        label: 'Dépenses & recettes',
        subtitle: 'Charges, recettes & budgets',
        icon: Icons.account_balance_wallet_outlined,
        color: AppColors.danger,
        background: AppColors.dangerSoft,
        route: '/expenses',
      ),
      _MenuEntry(
        label: 'Tontines',
        subtitle: 'Cotisations & distributions',
        icon: Icons.groups_outlined,
        color: AppColors.info,
        background: const Color(0xFFDBEAFE),
        route: '/tontines',
      ),
      _MenuEntry(
        label: 'Rapports',
        subtitle: 'PDF & CSV exportables',
        icon: Icons.insert_chart_outlined,
        color: const Color(0xFF0F766E),
        background: const Color(0xFFCCFBF1),
        route: '/reports',
      ),
      _MenuEntry(
        label: 'Caisse',
        subtitle: 'Sessions & fond de caisse',
        icon: Icons.point_of_sale_outlined,
        color: AppColors.primary,
        background: AppColors.primaryLight,
        route: '/cash',
      ),
      _MenuEntry(
        label: 'Synchronisation',
        subtitle: syncStatus.isLocalOnly
            ? 'Mode local autonome'
            : '${syncStatus.pendingCount} en attente • ${syncStatus.conflictCount} conflit(s)',
        icon: Icons.sync,
        color: syncStatus.failedCount > 0
            ? AppColors.danger
            : (syncStatus.pendingCount > 0
                ? AppColors.warning
                : AppColors.info),
        background: syncStatus.failedCount > 0
            ? AppColors.dangerSoft
            : (syncStatus.pendingCount > 0
                ? AppColors.accentSoft
                : const Color(0xFFDBEAFE)),
        route: '/sync',
        badge: syncStatus.failedCount > 0
            ? '${syncStatus.failedCount}'
            : (syncStatus.pendingCount > 0 ? '${syncStatus.pendingCount}' : null),
      ),
      _MenuEntry(
        label: 'Mes boutiques',
        subtitle: 'Changer ou configurer',
        icon: Icons.storefront_outlined,
        color: const Color(0xFF475569),
        background: AppColors.surfaceGrey,
        route: '/shops',
      ),
      _MenuEntry(
        label: 'Paramètres',
        subtitle: 'Préférences & compte',
        icon: Icons.settings_outlined,
        color: const Color(0xFF475569),
        background: AppColors.surfaceGrey,
        route: '/settings',
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Menu'),
        actions: const [SyncStatusChip()],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          final id = ref.read(activeShopIdProvider);
          if (id != null) {
            ref.invalidate(productsStreamProvider(id));
            ref.invalidate(allDebtsStreamProvider(id));
          }
          await ref.read(appServicesProvider).sync.refreshStatus();
        },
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
                  _ShopBanner(
                    shopName: activeShop?.name ?? 'Aucune boutique',
                    address: activeShop?.address,
                    userName: user?.fullName ?? '',
                    userEmail: user?.email ?? '',
                    onTapShop: () => context.push('/shops'),
                    onTapProfile: () => context.push('/profile'),
                  ),
                  if (lowStockCount > 0 || outOfStockCount > 0) ...[
                    const SizedBox(height: 12),
                    _StockAlertBanner(
                      lowCount: lowStockCount,
                      outCount: outOfStockCount,
                      onTap: () => context.go('/stock'),
                    ),
                  ],
                  const SectionHeader('Tous les modules'),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 820
                          ? 3
                          : (constraints.maxWidth >= 520 ? 2 : 2);
                      const spacing = 10.0;
                      final width = (constraints.maxWidth -
                              spacing * (columns - 1)) /
                          columns;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (final entry in entries)
                            SizedBox(
                              width: width,
                              child: _MenuTile(
                                entry: entry,
                                onTap: () => context.push(entry.route),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 18),
                  AppCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline,
                            color: AppColors.textSecondary, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Caisse & Stock Express • Version 1.0.0 • '
                            '${ref.read(appServicesProvider).supabaseEnabled ? 'Connecté à Supabase' : 'Mode local (données sur cet appareil)'}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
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
    );
  }
}

class _MenuEntry {
  final String label;
  final String subtitle;
  final IconData icon;
  final Color color;
  final Color background;
  final String route;
  final String? badge;

  const _MenuEntry({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.background,
    required this.route,
    this.badge,
  });
}

class _MenuTile extends StatelessWidget {
  final _MenuEntry entry;
  final VoidCallback onTap;

  const _MenuTile({required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: entry.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(entry.icon, color: entry.color, size: 22),
              ),
              if (entry.badge != null)
                Positioned(
                  right: -5,
                  top: -5,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.danger,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: Text(
                      entry.badge!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  entry.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                    height: 1.25,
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

class _ShopBanner extends StatelessWidget {
  final String shopName;
  final String? address;
  final String userName;
  final String userEmail;
  final VoidCallback onTapShop;
  final VoidCallback onTapProfile;

  const _ShopBanner({
    required this.shopName,
    required this.address,
    required this.userName,
    required this.userEmail,
    required this.onTapShop,
    required this.onTapProfile,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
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
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.storefront, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shopName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    Text(
                      address ?? 'Boutique active',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                onPressed: onTapShop,
                child: const Text('Changer'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: onTapProfile,
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: Colors.white.withValues(alpha: 0.18),
                  child: Text(
                    userName.trim().isEmpty ? '?' : userName.trim()[0].toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$userName • $userEmail',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 12,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right,
                    color: Colors.white.withValues(alpha: 0.8), size: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StockAlertBanner extends StatelessWidget {
  final int lowCount;
  final int outCount;
  final VoidCallback onTap;

  const _StockAlertBanner({
    required this.lowCount,
    required this.outCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      color: AppColors.accentSoft,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              [
                if (outCount > 0) '$outCount produit(s) en rupture',
                if (lowCount > 0) '$lowCount produit(s) en stock faible',
              ].join(' • '),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF9A3412),
              ),
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.warning),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Paramètres
// ---------------------------------------------------------------------------

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _updating = false;

  Future<void> _toggleNegativeStock(bool value) async {
    final shop = ref.read(activeShopProvider).value;
    if (shop == null || _updating) return;
    if (value) {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Autoriser le stock négatif ?',
        message:
            'Les vendeurs pourront encaisser un produit même si son stock est à zéro. Le stock deviendra négatif et devra être corrigé lors d’un inventaire.',
        confirmLabel: 'Autoriser',
        destructive: false,
      );
      if (!confirmed) return;
    }
    setState(() => _updating = true);
    try {
      await ref.read(activeShopProvider.notifier).updateShop(
            shop: shop,
            name: shop.name,
            address: shop.address,
            phone: shop.phone,
            allowNegativeStock: value,
          );
      if (mounted) {
        showSuccess(
          context,
          value
              ? 'Vente en stock négatif autorisée.'
              : 'Vente en stock négatif bloquée.',
        );
      }
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Se déconnecter ?',
      message:
          'Vos données restent enregistrées sur cet appareil. Vous pourrez vous reconnecter à tout moment.',
      confirmLabel: 'Se déconnecter',
      destructive: false,
    );
    if (!confirmed) return;
    try {
      await ref.read(appServicesProvider).auth.signOut();
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shopAsync = ref.watch(activeShopProvider);
    final shop = shopAsync.value;
    final user = ref.watch(sessionProvider).user;
    final services = ref.read(appServicesProvider);
    final status = ref.watch(syncStatusProvider).value ?? services.sync.currentStatus;
    final localOnly = services.isLocalMode;
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Paramètres')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          ContentConstraint(
            maxWidth: 760,
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (services.startupWarning != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            color: AppColors.warning, size: 19),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            services.startupWarning!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                const _SettingsLabel('BOUTIQUE'),
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.storefront_outlined,
                            color: AppColors.primary),
                        title: Text(
                          shop?.name ?? 'Aucune boutique',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          shop == null
                              ? 'Créez ou sélectionnez une boutique'
                              : '${shop.address ?? 'Adresse non renseignée'}'
                                  '${shop.phone == null ? '' : ' • ${shop.phone}'}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: IconButton(
                          tooltip: 'Modifier la boutique',
                          onPressed: shop == null
                              ? null
                              : () => showShopFormDialog(
                                    context,
                                    ref,
                                    shop: shop,
                                  ),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.layers_outlined,
                            color: AppColors.primary),
                        title: const Text('Mes boutiques'),
                        subtitle: const Text(
                          'Gérer, modifier ou changer de boutique active',
                          style: TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/shops'),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: const Icon(Icons.production_quantity_limits_outlined,
                            color: AppColors.primary),
                        title: const Text(
                          'Autoriser le stock négatif',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        subtitle: const Text(
                          'Permet de vendre même si le stock est épuisé',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: shop?.allowNegativeStock ?? false,
                        onChanged: shop == null || _updating
                            ? null
                            : _toggleNegativeStock,
                      ),
                    ],
                  ),
                ),
                const _SettingsLabel('ACTIVITÉ'),
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.auto_awesome_outlined,
                            color: AppColors.accent),
                        title: const Text('Saisie intelligente (Gemma 4 E2B)'),
                        subtitle: Text(
                          assistantAvailabilityLabel(ref
                              .watch(assistantAvailabilityProvider)
                              .value),
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/assistant'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.insert_chart_outlined,
                            color: AppColors.primary),
                        title: const Text('Rapports & exports'),
                        subtitle: const Text(
                          'Rapports PDF et CSV, synthèse financière',
                          style: TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/reports'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(
                          Icons.sync,
                          color: localOnly
                              ? AppColors.info
                              : (status.failedCount > 0
                                  ? AppColors.danger
                                  : AppColors.primary),
                        ),
                        title: const Text('Synchronisation'),
                        subtitle: Text(
                          localOnly
                              ? 'Mode local : aucune synchronisation cloud'
                              : '${status.label} • ${status.pendingCount} en attente, ${status.failedCount} en échec',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/sync'),
                      ),
                    ],
                  ),
                ),
                const _SettingsLabel('APPARENCE'),
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: SwitchListTile(
                    secondary: const Icon(Icons.dark_mode_outlined,
                        color: AppColors.primary),
                    title: const Text(
                      'Thème sombre',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: const Text(
                      'Basculer entre le thème clair et le thème sombre',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: themeMode == ThemeMode.dark,
                    onChanged: (value) => ref
                        .read(themeModeProvider.notifier)
                        .toggleDark(value),
                  ),
                ),
                const _SettingsLabel('COMPTE'),
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.person_outline,
                            color: AppColors.primary),
                        title: Text(
                          user?.fullName ?? 'Mon profil',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${user?.email ?? ''} • ${localOnly ? 'Compte local' : 'Compte Supabase'}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/profile'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.logout, color: AppColors.danger),
                        title: const Text(
                          'Se déconnecter',
                          style: TextStyle(
                            color: AppColors.danger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: _signOut,
                      ),
                    ],
                  ),
                ),
                const _SettingsLabel('À PROPOS'),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Caisse & Stock Express',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Version 1.0.0 — Gestion de caisse, stock, crédits, dépenses, tontines et rapports, '
                        'conçue pour fonctionner hors ligne au quotidien.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(
                            localOnly ? Icons.phone_android_outlined : Icons.cloud_done_outlined,
                            size: 16,
                            color: localOnly ? AppColors.info : AppColors.success,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              localOnly
                                  ? 'Stockage local sécurisé (SQLite sur l’appareil)'
                                  : 'Stockage local + synchronisation Supabase',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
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

class _SettingsLabel extends StatelessWidget {
  final String text;

  const _SettingsLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8, left: 4),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

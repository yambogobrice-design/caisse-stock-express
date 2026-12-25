import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../domain/entities.dart';

class SyncPage extends ConsumerStatefulWidget {
  const SyncPage({super.key});

  @override
  ConsumerState<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends ConsumerState<SyncPage> {
  bool _busy = false;

  Future<void> _syncNow() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await runManualSync(ref.read(appServicesProvider));
      if (!mounted) return;
      String message;
      if (result.message != null) {
        message = result.message!;
      } else {
        final parts = <String>[];
        if (result.pushed > 0) parts.add('${result.pushed} envoyée(s)');
        if (result.pulled > 0) parts.add('${result.pulled} reçue(s)');
        if (result.conflicts > 0) parts.add('${result.conflicts} conflit(s)');
        if (result.errors > 0) parts.add('${result.errors} erreur(s)');
        message = parts.isEmpty
            ? 'Synchronisation terminée : tout est à jour.'
            : 'Synchronisation terminée : ${parts.join(', ')}.';
      }
      if (result.errors > 0 || result.interrupted) {
        showError(context, StateError(message));
      } else {
        showSuccess(context, message);
      }
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _retryFailed() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(appServicesProvider).sync.retryFailed();
      if (!mounted) return;
      showSuccess(context, 'Opérations en échec remises en file d’attente.');
      setState(() => _busy = false);
      await _syncNow();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusAsync = ref.watch(syncStatusProvider);
    final status = statusAsync.value ?? ref.read(appServicesProvider).sync.currentStatus;
    final queueAsync = ref.watch(syncQueueProvider);
    final conflictsAsync = ref.watch(syncConflictsProvider);
    final logsAsync = ref.watch(syncLogsProvider);
    final services = ref.read(appServicesProvider);
    final localOnly = !services.supabaseEnabled;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Synchronisation'),
          bottom: TabBar(
            tabs: [
              Tab(text: 'File (${status.pendingCount + status.failedCount})'),
              Tab(text: 'Conflits (${status.conflictCount})'),
              const Tab(text: 'Journal'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            RefreshIndicator(
              onRefresh: () async {
                await services.sync.refreshStatus();
                ref.invalidate(syncQueueProvider);
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  ContentConstraint(
                    maxWidth: 900,
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _StatusPanel(
                          status: status,
                          localOnly: localOnly,
                          startupWarning: services.startupWarning,
                          busy: _busy,
                          onSync: _syncNow,
                          onRetryFailed: status.failedCount > 0 && !localOnly
                              ? _retryFailed
                              : null,
                        ),
                        const SectionHeader('File d’attente locale'),
                        queueAsync.when(
                          loading: () => const LoadingView(),
                          error: (_, _) => const ErrorView(
                            message: 'Impossible de lire la file de synchronisation.',
                          ),
                          data: (ops) => _QueueList(ops: ops, localOnly: localOnly),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _ConflictsTab(conflictsAsync: conflictsAsync),
            _LogsTab(logsAsync: logsAsync),
          ],
        ),
      ),
    );
  }
}

class _StatusPanel extends StatelessWidget {
  final SyncStatus status;
  final bool localOnly;
  final String? startupWarning;
  final bool busy;
  final VoidCallback onSync;
  final VoidCallback? onRetryFailed;

  const _StatusPanel({
    required this.status,
    required this.localOnly,
    required this.startupWarning,
    required this.busy,
    required this.onSync,
    required this.onRetryFailed,
  });

  @override
  Widget build(BuildContext context) {
    final (Color color, Color soft, IconData icon, String title, String text) =
        localOnly
            ? (
                AppColors.info,
                const Color(0xFFDBEAFE),
                Icons.phone_android_outlined,
                'Mode local autonome',
                'Vos données sont enregistrées sur cet appareil (SQLite) et restent disponibles hors ligne. '
                    'Pour sauvegarder et partager vos données entre appareils, configurez Supabase au build.',
              )
            : !status.online
                ? (
                    AppColors.warning,
                    AppColors.accentSoft,
                    Icons.cloud_off_outlined,
                    'Hors ligne',
                    'Les nouvelles opérations sont conservées dans la file locale et seront envoyées automatiquement dès le retour de la connexion.',
                  )
                : status.isSyncing
                    ? (
                        AppColors.info,
                        const Color(0xFFDBEAFE),
                        Icons.sync,
                        'Synchronisation en cours…',
                        'Envoi des opérations en attente puis récupération des nouveautés.',
                      )
                    : status.failedCount > 0
                        ? (
                            AppColors.danger,
                            AppColors.dangerSoft,
                            Icons.error_outline,
                            '${status.failedCount} opération(s) en échec',
                            'Corrigez la cause (connexion, droits RLS, configuration) puis relancez les opérations en échec.',
                          )
                        : status.pendingCount > 0
                            ? (
                                AppColors.warning,
                                AppColors.accentSoft,
                                Icons.cloud_upload_outlined,
                                '${status.pendingCount} opération(s) en attente',
                                'Elles seront envoyées automatiquement. Vous pouvez aussi lancer la synchronisation.',
                              )
                            : (
                                AppColors.success,
                                AppColors.primaryLight,
                                Icons.cloud_done_outlined,
                                'Données à jour',
                                'Toutes les opérations locales ont été synchronisées avec le cloud.',
                              );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: soft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: color, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: color,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          text,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (!localOnly) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    _CountPill(
                      label: 'En attente',
                      value: status.pendingCount,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 8),
                    _CountPill(
                      label: 'En échec',
                      value: status.failedCount,
                      color: AppColors.danger,
                    ),
                    const SizedBox(width: 8),
                    _CountPill(
                      label: 'Conflits',
                      value: status.conflictCount,
                      color: AppColors.info,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: busy || status.isSyncing ? null : onSync,
                        icon: busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.sync, size: 19),
                        label: const Text('Synchroniser maintenant'),
                      ),
                    ),
                    if (onRetryFailed != null) ...[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: busy ? null : onRetryFailed,
                        icon: const Icon(Icons.replay, size: 18),
                        label: const Text('Réessayer'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      status.online ? Icons.wifi : Icons.wifi_off,
                      size: 15,
                      color: status.online ? AppColors.success : AppColors.warning,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      status.online ? 'Connecté à Internet' : 'Aucune connexion Internet',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      status.lastSyncAt == null
                          ? 'Dernière sync. : jamais'
                          : 'Dernière sync. : ${formatDateTime(status.lastSyncAt!)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                if (status.lastError != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.dangerSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            color: AppColors.danger, size: 18),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            status.lastError!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.danger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
              if (localOnly) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Comment activer la synchronisation cloud ?',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                      ),
                      SizedBox(height: 4),
                      Text(
                        '1. Créez un projet Supabase et exécutez les migrations SQL fournies.\n'
                        '2. Recompilez avec --dart-define=SUPABASE_URL=… et --dart-define=SUPABASE_ANON_KEY=…\n'
                        '3. Connectez-vous : la synchronisation devient automatique.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (startupWarning != null && !localOnly) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.accentSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              startupWarning!,
              style: const TextStyle(fontSize: 12, color: AppColors.warning),
            ),
          ),
        ],
      ],
    );
  }
}

class _CountPill extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _CountPill({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              '$value',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: color),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _QueueList extends StatelessWidget {
  final List<SyncOperationInfo> ops;
  final bool localOnly;

  const _QueueList({required this.ops, required this.localOnly});

  @override
  Widget build(BuildContext context) {
    if (localOnly) {
      return const AppCard(
        child: Text(
          'La file de synchronisation est vide car le mode local n’envoie rien vers le cloud.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      );
    }
    if (ops.isEmpty) {
      return const AppCard(
        child: Text(
          'Aucune opération dans la file. Toutes vos modifications ont été synchronisées.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      );
    }
    return Column(
      children: [
        for (final op in ops) ...[
          _QueueTile(op: op),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

String _entityLabel(String type) {
  switch (type) {
    case EntityTypes.profile:
      return 'Profil';
    case EntityTypes.shop:
      return 'Boutique';
    case EntityTypes.shopMember:
      return 'Membre de boutique';
    case EntityTypes.category:
      return 'Catégorie';
    case EntityTypes.product:
      return 'Produit';
    case EntityTypes.stockMovement:
      return 'Mouvement de stock';
    case EntityTypes.sale:
      return 'Vente';
    case EntityTypes.saleItem:
      return 'Ligne de vente';
    case EntityTypes.payment:
      return 'Paiement';
    case EntityTypes.customer:
      return 'Client';
    case EntityTypes.debt:
      return 'Crédit';
    case EntityTypes.debtPayment:
      return 'Remboursement';
    case EntityTypes.expenseCategory:
      return 'Catégorie de dépense';
    case EntityTypes.expense:
      return 'Dépense';
    case EntityTypes.incomeTransaction:
      return 'Recette diverse';
    case EntityTypes.budget:
      return 'Budget';
    case EntityTypes.tontine:
      return 'Tontine';
    case EntityTypes.tontineMember:
      return 'Membre de tontine';
    case EntityTypes.contribution:
      return 'Cotisation';
    case EntityTypes.tontineDistribution:
      return 'Distribution';
    case EntityTypes.cashSession:
      return 'Session de caisse';
    default:
      return type;
  }
}

class _QueueTile extends StatelessWidget {
  final SyncOperationInfo op;

  const _QueueTile({required this.op});

  @override
  Widget build(BuildContext context) {
    final (Color color, Color bg, String label) = switch (op.status) {
      SyncQueueStatus.synced => (AppColors.success, AppColors.primaryLight, 'Envoyée'),
      SyncQueueStatus.pending => (AppColors.warning, AppColors.accentSoft, 'En attente'),
      SyncQueueStatus.syncing => (AppColors.info, const Color(0xFFDBEAFE), 'En cours'),
      SyncQueueStatus.failed => (AppColors.danger, AppColors.dangerSoft, 'En échec'),
      SyncQueueStatus.conflict => (AppColors.info, const Color(0xFFDBEAFE), 'Conflit résolu'),
      _ => (AppColors.textSecondary, AppColors.surfaceGrey, op.status),
    };
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _entityLabel(op.entityType),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              StatusBadge(label: label, color: color, background: bg),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            '${op.operation == 'delete' ? 'Suppression' : 'Création / modification'} • ${formatDateTimeIso(op.createdAt)}'
            '${op.attempts > 0 ? ' • ${op.attempts} tentative(s)' : ''}',
            style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
          Text(
            'ID : ${op.entityId}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppColors.textSecondary,
              fontFamily: 'monospace',
            ),
          ),
          if (op.lastError != null) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.dangerSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                op.lastError!,
                style: const TextStyle(fontSize: 11.5, color: AppColors.danger),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ConflictsTab extends ConsumerWidget {
  final AsyncValue<List<SyncConflictInfo>> conflictsAsync;

  const _ConflictsTab({required this.conflictsAsync});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(syncConflictsProvider),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          ContentConstraint(
            maxWidth: 900,
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, size: 18, color: AppColors.info),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'En cas de modification simultanée sur deux appareils, la version du serveur la plus récente est conservée '
                          '(Last-Write-Wins) et l’opération locale est archivée ci-dessous pour traçabilité.',
                          style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                conflictsAsync.when(
                  loading: () => const LoadingView(),
                  error: (_, _) => const ErrorView(
                    message: 'Impossible de charger l’historique des conflits.',
                  ),
                  data: (conflicts) {
                    if (conflicts.isEmpty) {
                      return const EmptyState(
                        icon: Icons.verified_outlined,
                        title: 'Aucun conflit',
                        message:
                            'Les modifications concurrentes entre appareils apparaîtront ici avec leur résolution.',
                      );
                    }
                    return Column(
                      children: [
                        for (final conflict in conflicts) ...[
                          AppCard(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDBEAFE),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: const Icon(Icons.merge_type,
                                      color: AppColors.info, size: 20),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${_entityLabel(conflict.entityType)} • version serveur conservée',
                                        style: const TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        conflict.resolution,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${formatDateTimeIso(conflict.createdAt)}\nID : ${conflict.entityId}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LogsTab extends ConsumerWidget {
  final AsyncValue<List<SyncLogInfo>> logsAsync;

  const _LogsTab({required this.logsAsync});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(syncLogsProvider),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          ContentConstraint(
            maxWidth: 900,
            padding: EdgeInsets.zero,
            child: logsAsync.when(
              loading: () => const LoadingView(),
              error: (_, _) =>
                  const ErrorView(message: 'Impossible de charger le journal.'),
              data: (logs) {
                if (logs.isEmpty) {
                  return const EmptyState(
                    icon: Icons.article_outlined,
                    title: 'Journal vide',
                    message:
                        'Les événements de synchronisation (envois, erreurs, conflits) seront consignés ici.',
                  );
                }
                return Column(
                  children: [
                    for (final log in logs) ...[
                      AppCard(
                        padding: const EdgeInsets.all(10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              log.level == 'error'
                                  ? Icons.error_outline
                                  : (log.level == 'warning'
                                      ? Icons.warning_amber_rounded
                                      : Icons.check_circle_outline),
                              size: 18,
                              color: log.level == 'error'
                                  ? AppColors.danger
                                  : (log.level == 'warning'
                                      ? AppColors.warning
                                      : AppColors.success),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    log.message,
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${formatDateTimeIso(log.createdAt)}'
                                    '${log.entityType == null ? '' : ' • ${_entityLabel(log.entityType!)}'}'
                                    ' • ${log.level}',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

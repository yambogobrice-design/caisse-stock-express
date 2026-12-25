import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_ranges.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/sync_chip.dart';
import '../domain/entities.dart';

final openCashSessionProvider =
    StreamProvider.family<CashSession?, String>((ref, shopId) {
  return ref.watch(appServicesProvider).cashRegister.watchOpenSession(shopId);
});

final cashSessionsProvider =
    StreamProvider.family<List<CashSession>, String>((ref, shopId) {
  return ref.watch(appServicesProvider).cashRegister.watchSessions(shopId);
});

class CashPage extends ConsumerWidget {
  const CashPage({super.key});

  Future<void> _openSession(
    BuildContext context,
    WidgetRef ref,
    String shopId,
  ) async {
    final formKey = GlobalKey<FormState>();
    final amountController = TextEditingController(text: '0');
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ouvrir la session de caisse'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Indiquez le fond de caisse (espèces) présent au démarrage de la session.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: amountController,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (v) {
                  final parsed = int.tryParse((v ?? '').trim());
                  if (parsed == null || parsed < 0) {
                    return 'Saisissez un montant valide.';
                  }
                  return null;
                },
                decoration: const InputDecoration(
                  labelText: 'Fond de caisse initial (FCFA)',
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(true);
              }
            },
            child: const Text('Ouvrir la session'),
          ),
        ],
      ),
    );
    if (submitted != true) return;
    try {
      await ref.read(appServicesProvider).cashRegister.openSession(
            shopId: shopId,
            openingAmount: int.tryParse(amountController.text.trim()) ?? 0,
            userId: ref.read(sessionProvider).user?.id,
          );
      if (context.mounted) {
        showSuccess(context, 'Session de caisse ouverte.');
      }
    } catch (error) {
      if (context.mounted) showError(context, error);
    } finally {
      amountController.dispose();
    }
  }

  Future<void> _closeSession(
    BuildContext context,
    WidgetRef ref,
    CashSession session,
    int expected,
  ) async {
    final formKey = GlobalKey<FormState>();
    final countedController = TextEditingController(text: '$expected');
    final noteController = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final countedPreview =
            int.tryParse(countedController.text.trim()) ?? expected;
        final diff = countedPreview - expected;
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Clôturer la session de caisse'),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _dialogInfo('Fond de caisse', formatMoney(session.openingAmount)),
                    _dialogInfo('Espèces attendues', formatMoney(expected)),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: countedController,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setDialogState(() {}),
                      validator: (v) {
                        final parsed = int.tryParse((v ?? '').trim());
                        if (parsed == null || parsed < 0) {
                          return 'Saisissez le montant compté.';
                        }
                        return null;
                      },
                      decoration: const InputDecoration(
                        labelText: 'Espèces réellement comptées (FCFA)',
                        prefixIcon: Icon(Icons.calculate_outlined),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: diff == 0
                            ? AppColors.primaryLight
                            : (diff > 0
                                ? const Color(0xFFDBEAFE)
                                : AppColors.dangerSoft),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            diff == 0
                                ? Icons.check_circle_outline
                                : (diff > 0
                                    ? Icons.trending_up
                                    : Icons.warning_amber_rounded),
                            size: 18,
                            color: diff == 0
                                ? AppColors.primary
                                : (diff > 0
                                    ? AppColors.info
                                    : AppColors.danger),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              diff == 0
                                  ? 'La caisse est équilibrée.'
                                  : (diff > 0
                                      ? 'Excédent de ${formatMoney(diff)}'
                                      : 'Manquant de ${formatMoney(-diff)}'),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: diff == 0
                                    ? AppColors.primary
                                    : (diff > 0
                                        ? AppColors.info
                                        : AppColors.danger),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: noteController,
                      textCapitalization: TextCapitalization.sentences,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Note (facultatif)',
                        prefixIcon: Icon(Icons.notes_outlined),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () {
                  if (formKey.currentState?.validate() ?? false) {
                    Navigator.of(dialogContext).pop(true);
                  }
                },
                child: const Text('Clôturer la session'),
              ),
            ],
          ),
        );
      },
    );
    if (submitted != true) return;
    try {
      await ref.read(appServicesProvider).cashRegister.closeSession(
            sessionId: session.id,
            countedAmount: int.tryParse(countedController.text.trim()) ?? 0,
            note: noteController.text.trim().isEmpty
                ? null
                : noteController.text.trim(),
          );
      if (context.mounted) {
        showSuccess(context, 'Session de caisse clôturée.');
      }
    } catch (error) {
      if (context.mounted) showError(context, error);
    } finally {
      countedController.dispose();
      noteController.dispose();
    }
  }

  Widget _dialogInfo(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shopId = ref.watch(activeShopIdProvider);
    if (shopId == null) {
      return const Scaffold(body: LoadingView());
    }
    final openAsync = ref.watch(openCashSessionProvider(shopId));
    final sessionsAsync = ref.watch(cashSessionsProvider(shopId));
    final services = ref.watch(appServicesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Caisse'),
        actions: const [SyncStatusChip()],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(openCashSessionProvider(shopId));
          ref.invalidate(cashSessionsProvider(shopId));
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            ContentConstraint(
              maxWidth: 860,
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  openAsync.when(
                    loading: () => const SizedBox(
                      height: 180,
                      child: LoadingView(),
                    ),
                    error: (_, _) => const ErrorView(
                      message: 'Impossible de charger la session de caisse.',
                    ),
                    data: (session) => session == null
                        ? _NoSessionCard(
                            onOpen: () => _openSession(context, ref, shopId),
                          )
                        : FutureBuilder<int>(
                            future: services.cashRegister
                                .expectedInSession(session),
                            builder: (context, snapshot) {
                              final expected = snapshot.data;
                              return _ActiveSessionCard(
                                session: session,
                                expected: expected,
                                onClose: expected == null
                                    ? null
                                    : () => _closeSession(
                                          context,
                                          ref,
                                          session,
                                          expected,
                                        ),
                              );
                            },
                          ),
                  ),
                  const SectionHeader('Mouvements du jour (espèces)'),
                  FutureBuilder<CashFlow>(
                    future: () {
                      final now = DateTime.now();
                      final period = DatePeriod.today(now);
                      return services.cashRegister.getCashFlow(
                        shopId,
                        from: period.start,
                        to: period.end,
                      );
                    }(),
                    builder: (context, snapshot) {
                      final flow = snapshot.data ?? CashFlow.empty;
                      return AppCard(
                        child: Column(
                          children: [
                            _flowRow('Ventes encaissées en espèces',
                                '+ ${formatMoney(flow.salesCash)}', AppColors.success),
                            _flowRow('Remboursements de crédits en espèces',
                                '+ ${formatMoney(flow.debtRepaymentsCash)}', AppColors.success),
                            _flowRow('Recettes diverses en espèces',
                                '+ ${formatMoney(flow.otherIncomeCash)}', AppColors.success),
                            _flowRow('Dépenses payées en espèces',
                                '- ${formatMoney(flow.expensesCash)}', AppColors.danger),
                            _flowRow('Monnaie rendue',
                                '- ${formatMoney(flow.saleChange)}', AppColors.danger),
                            const Divider(height: 18),
                            _flowRow(
                              'Variation nette de la caisse',
                              formatMoney(flow.net),
                              flow.net >= 0 ? AppColors.primary : AppColors.danger,
                              bold: true,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SectionHeader('Historique des sessions'),
                  sessionsAsync.when(
                    loading: () => const LoadingView(),
                    error: (_, _) => const ErrorView(
                      message: 'Impossible de charger l’historique des sessions.',
                    ),
                    data: (sessions) {
                      if (sessions.isEmpty) {
                        return const AppCard(
                          child: Text(
                            'Aucune session de caisse enregistrée. Ouvrez une session pour suivre votre fond de caisse et vos écarts de clôture.',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        );
                      }
                      return Column(
                        children: [
                          for (final session in sessions) ...[
                            _SessionHistoryCard(session: session),
                            const SizedBox(height: 10),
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
      ),
    );
  }

  Widget _flowRow(String label, String value, Color color, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              color: color,
              fontSize: bold ? 14.5 : 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoSessionCard extends StatelessWidget {
  final VoidCallback onOpen;

  const _NoSessionCard({required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(
              color: AppColors.accentSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.lock_open_outlined,
                color: AppColors.accent, size: 28),
          ),
          const SizedBox(height: 12),
          Text(
            'Aucune session de caisse ouverte',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          const Text(
            'Ouvrez une session avec votre fond de caisse pour encaisser en toute sérénité et comparer l’espèce attendue à l’espèce comptée en fin de journée.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.lock_open),
            label: const Text('Ouvrir une session'),
          ),
        ],
      ),
    );
  }
}

class _ActiveSessionCard extends StatelessWidget {
  final CashSession session;
  final int? expected;
  final VoidCallback? onClose;

  const _ActiveSessionCard({
    required this.session,
    required this.expected,
    required this.onClose,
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
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, color: Colors.greenAccent, size: 9),
                    SizedBox(width: 6),
                    Text(
                      'Session ouverte',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                'Depuis ${formatTime(DateTime.parse(session.openedAt))}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Espèces attendues en caisse',
            style: TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          const SizedBox(height: 2),
          Text(
            expected == null ? 'Calcul…' : formatMoney(expected!),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 28,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Dont fond de caisse initial de ${formatMoney(session.openingAmount)}',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.primary,
              ),
              onPressed: onClose,
              icon: const Icon(Icons.lock_outline),
              label: const Text('Clôturer la session'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionHistoryCard extends StatelessWidget {
  final CashSession session;

  const _SessionHistoryCard({required this.session});

  @override
  Widget build(BuildContext context) {
    final difference = session.differenceAmount ?? 0;
    final diffColor = difference == 0
        ? AppColors.success
        : (difference > 0 ? AppColors.info : AppColors.danger);
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Session du ${formatDateTimeIso(session.openedAt)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              StatusBadge(
                label: session.isOpen
                    ? 'Ouverte'
                    : (difference == 0
                        ? 'Équilibrée'
                        : (difference > 0 ? 'Excédent' : 'Manquant')),
                color: session.isOpen
                    ? AppColors.primary
                    : (difference == 0 ? AppColors.success : diffColor),
                background: session.isOpen
                    ? AppColors.primaryLight
                    : (difference == 0
                        ? AppColors.primaryLight
                        : (difference > 0
                            ? const Color(0xFFDBEAFE)
                            : AppColors.dangerSoft)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              Text(
                'Fond : ${formatMoney(session.openingAmount)}',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              if (!session.isOpen && session.expectedAmount != null)
                Text(
                  'Attendu : ${formatMoney(session.expectedAmount!)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              if (!session.isOpen && session.countedAmount != null)
                Text(
                  'Compté : ${formatMoney(session.countedAmount!)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
            ],
          ),
          if (!session.isOpen) ...[
            const SizedBox(height: 4),
            Text(
              difference == 0
                  ? 'Écart : 0 FCFA'
                  : 'Écart : ${difference > 0 ? '+' : ''}${formatMoney(difference)}',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: diffColor,
              ),
            ),
          ],
          if (!session.isOpen && session.closedAt != null)
            Text(
              'Clôturée le ${formatDateTimeIso(session.closedAt!)}',
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
          if (session.note != null && session.note!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Note : ${session.note}',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

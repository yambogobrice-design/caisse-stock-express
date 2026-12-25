import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../domain/entities.dart';
import 'expense_forms.dart';

class ExpensesPage extends ConsumerWidget {
  const ExpensesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shopId = ref.watch(activeShopIdProvider);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Dépenses & recettes'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Dépenses'),
              Tab(text: 'Recettes'),
              Tab(text: 'Budgets'),
            ],
          ),
        ),
        body: shopId == null
            ? const LoadingView()
            : TabBarView(
                children: [
                  _ExpensesTab(shopId: shopId),
                  _IncomesTab(shopId: shopId),
                  _BudgetsTab(shopId: shopId),
                ],
              ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Dépenses
// ---------------------------------------------------------------------------

class _ExpensesTab extends ConsumerWidget {
  final String shopId;

  const _ExpensesTab({required this.shopId});

  Future<void> _addExpense(
    BuildContext context,
    WidgetRef ref,
    List<ExpenseCategory> categories,
  ) =>
      showExpenseFormDialog(
        context,
        ref,
        shopId: shopId,
        categories: categories,
      );

  Future<void> _deleteExpense(
    BuildContext context,
    WidgetRef ref,
    Expense expense,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Supprimer la dépense ?',
      message: '« ${expense.label} » (${formatMoney(expense.amount)}) sera supprimée.',
      confirmLabel: 'Supprimer',
    );
    if (!confirmed) return;
    try {
      await ref.read(appServicesProvider).expenses.deleteExpense(expense.id);
      if (context.mounted) showSuccess(context, 'Dépense supprimée.');
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expensesAsync = ref.watch(expensesStreamProvider(shopId));
    final categoriesAsync = ref.watch(expenseCategoriesStreamProvider(shopId));
    final categories = categoriesAsync.value ?? const <ExpenseCategory>[];
    final categoryNames = {for (final c in categories) c.id: c.name};

    return expensesAsync.when(
      loading: () => const LoadingView(),
      error: (_, _) =>
          const ErrorView(message: 'Impossible de charger les dépenses.'),
      data: (expenses) {
        final total = expenses.fold<int>(0, (sum, e) => sum + e.amount);
        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(expensesStreamProvider(shopId));
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              _TabHeader(
                summaryLabel: 'Total des dépenses',
                summaryValue: formatMoney(total),
                summaryColor: AppColors.danger,
                primaryLabel: 'Nouvelle dépense',
                onPrimary: () => _addExpense(context, ref, categories),
                secondaryLabel: 'Catégories',
                onSecondary: () => showDialog<void>(
                  context: context,
                  builder: (_) => _ExpenseCategoriesDialog(shopId: shopId),
                ),
              ),
              const SizedBox(height: 12),
              if (expenses.isEmpty)
                EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'Aucune dépense',
                  message:
                      'Enregistrez vos charges (loyer, transport, salaires…) pour connaître votre bénéfice réel.',
                  actionLabel: 'Ajouter une dépense',
                  onAction: () => _addExpense(context, ref, categories),
                )
              else
                for (final expense in expenses) ...[
                  AppCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppColors.dangerSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.trending_down,
                              color: AppColors.danger, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                expense.label,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${expense.categoryId == null ? 'Sans catégorie' : (categoryNames[expense.categoryId] ?? 'Catégorie supprimée')} • ${PaymentMethods.label(expense.method)}',
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.textSecondary),
                              ),
                              Text(
                                formatDateTimeIso(expense.spentAt),
                                style: const TextStyle(
                                    fontSize: 11.5, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '- ${formatMoney(expense.amount)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppColors.danger,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Supprimer',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _deleteExpense(context, ref, expense),
                              icon: const Icon(Icons.delete_outline,
                                  size: 20, color: AppColors.danger),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        );
      },
    );
  }
}

class _ExpenseCategoriesDialog extends ConsumerStatefulWidget {
  final String shopId;

  const _ExpenseCategoriesDialog({required this.shopId});

  @override
  ConsumerState<_ExpenseCategoriesDialog> createState() =>
      _ExpenseCategoriesDialogState();
}

class _ExpenseCategoriesDialogState
    extends ConsumerState<_ExpenseCategoriesDialog> {
  final _nameController = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    setState(() => _saving = true);
    try {
      await ref.read(appServicesProvider).expenses.createCategory(
            shopId: widget.shopId,
            name: name,
          );
      _nameController.clear();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(ExpenseCategory category) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Supprimer la catégorie ?',
      message:
          '« ${category.name} » ne sera plus proposée pour les nouvelles dépenses. Les dépenses existantes sont conservées.',
      confirmLabel: 'Supprimer',
    );
    if (!confirmed) return;
    try {
      await ref
          .read(appServicesProvider)
          .expenses
          .deleteCategory(category.id);
      if (mounted) showSuccess(context, 'Catégorie supprimée.');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync =
        ref.watch(expenseCategoriesStreamProvider(widget.shopId));
    return AlertDialog(
      title: const Text('Catégories de dépenses'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (_) => _add(),
                    decoration: const InputDecoration(
                      labelText: 'Nouvelle catégorie',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Ajouter',
                  onPressed: _saving ? null : _add,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: categoriesAsync.when(
                loading: () => const LoadingView(),
                error: (_, _) =>
                    const ErrorView(message: 'Catégories indisponibles.'),
                data: (categories) => categories.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Aucune catégorie.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      )
                    : ListView(
                        shrinkWrap: true,
                        children: [
                          for (final category in categories)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.category_outlined,
                                  color: AppColors.primary, size: 20),
                              title: Text(category.name),
                              trailing: IconButton(
                                tooltip: 'Supprimer',
                                onPressed: () => _delete(category),
                                icon: const Icon(Icons.delete_outline,
                                    color: AppColors.danger, size: 20),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Recettes diverses
// ---------------------------------------------------------------------------

class _IncomesTab extends ConsumerWidget {
  final String shopId;

  const _IncomesTab({required this.shopId});

  Future<void> _addIncome(BuildContext context, WidgetRef ref) =>
      showIncomeFormDialog(context, ref, shopId: shopId);

  Future<void> _deleteIncome(
    BuildContext context,
    WidgetRef ref,
    IncomeTransaction income,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Supprimer la recette ?',
      message:
          '« ${income.source} » (${formatMoney(income.amount)}) sera supprimée.',
      confirmLabel: 'Supprimer',
    );
    if (!confirmed) return;
    try {
      await ref.read(appServicesProvider).expenses.deleteIncome(income.id);
      if (context.mounted) showSuccess(context, 'Recette supprimée.');
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final incomesAsync = ref.watch(incomesStreamProvider(shopId));
    return incomesAsync.when(
      loading: () => const LoadingView(),
      error: (_, _) =>
          const ErrorView(message: 'Impossible de charger les recettes.'),
      data: (incomes) {
        final total = incomes.fold<int>(0, (sum, i) => sum + i.amount);
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(incomesStreamProvider(shopId)),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              _TabHeader(
                summaryLabel: 'Total des recettes diverses',
                summaryValue: formatMoney(total),
                summaryColor: AppColors.success,
                primaryLabel: 'Nouvelle recette',
                onPrimary: () => _addIncome(context, ref),
              ),
              const SizedBox(height: 12),
              if (incomes.isEmpty)
                EmptyState(
                  icon: Icons.savings_outlined,
                  title: 'Aucune recette diverse',
                  message:
                      'Enregistrez ici les encaissements qui ne proviennent pas des ventes (apports, loyers perçus…).',
                  actionLabel: 'Ajouter une recette',
                  onAction: () => _addIncome(context, ref),
                )
              else
                for (final income in incomes) ...[
                  AppCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.savings_outlined,
                              color: AppColors.primary, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                income.source,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${income.category ?? 'Sans catégorie'} • ${PaymentMethods.label(income.method)}',
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.textSecondary),
                              ),
                              Text(
                                formatDateTimeIso(income.receivedAt),
                                style: const TextStyle(
                                    fontSize: 11.5, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '+ ${formatMoney(income.amount)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppColors.success,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Supprimer',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _deleteIncome(context, ref, income),
                              icon: const Icon(Icons.delete_outline,
                                  size: 20, color: AppColors.danger),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Budgets
// ---------------------------------------------------------------------------

class _BudgetsTab extends ConsumerStatefulWidget {
  final String shopId;

  const _BudgetsTab({required this.shopId});

  @override
  ConsumerState<_BudgetsTab> createState() => _BudgetsTabState();
}

class _BudgetsTabState extends ConsumerState<_BudgetsTab> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta, 1);
    });
  }

  String _monthLabel(DateTime date) {
    const months = [
      'Janvier',
      'Février',
      'Mars',
      'Avril',
      'Mai',
      'Juin',
      'Juillet',
      'Août',
      'Septembre',
      'Octobre',
      'Novembre',
      'Décembre',
    ];
    return '${months[date.month - 1]} ${date.year}';
  }

  Future<void> _editBudget(
    BuildContext context,
    BudgetProgress? existing,
    List<ExpenseCategory> categories,
  ) async {
    final formKey = GlobalKey<FormState>();
    final amountController = TextEditingController(
      text: existing?.budget.amount.toString() ?? '',
    );
    String? categoryId = existing?.budget.categoryId;
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null
              ? 'Définir un budget mensuel'
              : 'Modifier le budget'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Mois de ${_monthLabel(_month)}. Un seul budget par catégorie (ou global) est conservé.',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: categoryId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Catégorie de dépense',
                    prefixIcon: Icon(Icons.category_outlined),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Toutes les dépenses (budget global)'),
                    ),
                    for (final category in categories)
                      DropdownMenuItem<String?>(
                        value: category.id,
                        child: Text(category.name),
                      ),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => categoryId = value),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: amountController,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (v) {
                    final parsed = int.tryParse((v ?? '').trim());
                    if (parsed == null || parsed <= 0) {
                      return 'Saisissez un montant supérieur à 0.';
                    }
                    return null;
                  },
                  decoration: const InputDecoration(
                    labelText: 'Montant du budget (FCFA)',
                    prefixIcon: Icon(Icons.account_balance_wallet_outlined),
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
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    try {
      if (submitted == true) {
        await ref.read(appServicesProvider).budgets.setBudget(
              shopId: widget.shopId,
              categoryId: categoryId,
              amount: int.tryParse(amountController.text.trim()) ?? 0,
              startDate: _month,
            );
        if (context.mounted) showSuccess(context, 'Budget enregistré.');
      }
    } catch (error) {
      if (context.mounted) showError(context, error);
    } finally {
      amountController.dispose();
    }
  }

  Future<void> _deleteBudget(BudgetProgress progress) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Supprimer le budget ?',
      message:
          'Le budget « ${progress.categoryName} » de ${formatMoney(progress.budget.amount)} sera supprimé.',
      confirmLabel: 'Supprimer',
    );
    if (!confirmed) return;
    try {
      await ref.read(appServicesProvider).budgets.deleteBudget(progress.budget.id);
      if (mounted) showSuccess(context, 'Budget supprimé.');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final progressAsync = ref.watch(
      budgetsProgressProvider((
        shopId: widget.shopId,
        year: _month.year,
        month: _month.month,
      )),
    );
    final categories = ref
            .watch(expenseCategoriesStreamProvider(widget.shopId))
            .value ??
        const <ExpenseCategory>[];

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(
          budgetsProgressProvider((
            shopId: widget.shopId,
            year: _month.year,
            month: _month.month,
          )),
        );
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Mois précédent',
                  onPressed: () => _shiftMonth(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    _monthLabel(_month),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
                IconButton(
                  tooltip: 'Mois suivant',
                  onPressed: () => _shiftMonth(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Suivez vos dépenses par catégorie et comparez-les à vos objectifs mensuels.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _editBudget(context, null, categories),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Budget'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          progressAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.only(top: 40),
              child: LoadingView(),
            ),
            error: (_, _) =>
                const ErrorView(message: 'Impossible de charger les budgets.'),
            data: (list) {
              if (list.isEmpty) {
                return EmptyState(
                  icon: Icons.pie_chart_outline,
                  title: 'Aucun budget défini',
                  message:
                      'Fixez un plafond mensuel global ou par catégorie pour mieux maîtriser vos charges.',
                  actionLabel: 'Définir un budget',
                  onAction: () => _editBudget(context, null, categories),
                );
              }
              return Column(
                children: [
                  for (final progress in list) ...[
                    _BudgetCard(
                      progress: progress,
                      onEdit: () => _editBudget(context, progress, categories),
                      onDelete: () => _deleteBudget(progress),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  final BudgetProgress progress;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _BudgetCard({
    required this.progress,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = progress.ratio.clamp(0.0, 1.0).toDouble();
    final exceeded = progress.exceeded;
    final warning = !exceeded && progress.ratio >= 0.8;
    final color = exceeded
        ? AppColors.danger
        : (warning ? AppColors.warning : AppColors.primary);
    final background = exceeded
        ? AppColors.dangerSoft
        : (warning ? AppColors.accentSoft : AppColors.primaryLight);
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  progress.categoryName,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              StatusBadge(
                label: exceeded
                    ? 'Dépassé'
                    : (warning ? 'Proche du plafond' : 'Maîtrisé'),
                color: color,
                background: background,
              ),
              PopupMenuButton<String>(
                tooltip: 'Actions',
                onSelected: (value) {
                  if (value == 'edit') onEdit();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Modifier'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_outline, color: AppColors.danger),
                      title: Text('Supprimer',
                          style: TextStyle(color: AppColors.danger)),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 9,
              backgroundColor: AppColors.surfaceGrey,
              color: color,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Dépensé : ${formatMoney(progress.spent)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: exceeded ? AppColors.danger : AppColors.textPrimary,
                  ),
                ),
              ),
              Text(
                'Budget : ${formatMoney(progress.budget.amount)}',
                style: const TextStyle(
                    fontSize: 12.5, color: AppColors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            exceeded
                ? 'Dépassement de ${formatMoney(-progress.remaining)} (${(progress.ratio * 100).toStringAsFixed(0)} %)'
                : 'Reste disponible : ${formatMoney(progress.remaining)} (${(progress.ratio * 100).toStringAsFixed(0)} %)',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Composants partagés
// ---------------------------------------------------------------------------

class _TabHeader extends StatelessWidget {
  final String summaryLabel;
  final String summaryValue;
  final Color summaryColor;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  const _TabHeader({
    required this.summaryLabel,
    required this.summaryValue,
    required this.summaryColor,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                summaryLabel,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                summaryValue,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: summaryColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: onPrimary,
              icon: const Icon(Icons.add, size: 18),
              label: Text(primaryLabel),
            ),
            if (secondaryLabel != null && onSecondary != null)
              OutlinedButton.icon(
                onPressed: onSecondary,
                icon: const Icon(Icons.settings_outlined, size: 18),
                label: Text(secondaryLabel!),
              ),
          ],
        ),
      ],
    );
  }
}

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../domain/entities.dart';

/// Formulaire de création d'une dépense (dialogue), réutilisé par l'onglet
/// Dépenses et par la saisie intelligente (valeurs préremplies).
///
/// Retourne `true` si la dépense a été enregistrée.
Future<bool> showExpenseFormDialog(
  BuildContext context,
  WidgetRef ref, {
  required String shopId,
  required List<ExpenseCategory> categories,
  String? initialLabel,
  int? initialAmount,
  String? initialCategoryId,
  String? initialMethod,
  bool aiPrefilled = false,
}) async {
  final data = await showDialog<_ExpenseFormData>(
    context: context,
    builder: (_) => _ExpenseFormDialog(
      categories: categories,
      initialLabel: initialLabel,
      initialAmount: initialAmount,
      initialCategoryId: initialCategoryId,
      initialMethod: initialMethod,
      aiPrefilled: aiPrefilled,
    ),
  );
  if (data == null) return false;
  try {
    await ref.read(appServicesProvider).expenses.createExpense(
          shopId: shopId,
          categoryId: data.categoryId,
          label: data.label,
          amount: data.amount,
          method: data.method,
          spentAt: data.spentAt,
        );
    if (context.mounted) showSuccess(context, 'Dépense enregistrée.');
    return true;
  } catch (error) {
    if (context.mounted) showError(context, error);
    return false;
  }
}

class _ExpenseFormData {
  final String? categoryId;
  final String label;
  final int amount;
  final String method;
  final DateTime spentAt;

  const _ExpenseFormData({
    required this.categoryId,
    required this.label,
    required this.amount,
    required this.method,
    required this.spentAt,
  });
}

class _ExpenseFormDialog extends StatefulWidget {
  final List<ExpenseCategory> categories;
  final String? initialLabel;
  final int? initialAmount;
  final String? initialCategoryId;
  final String? initialMethod;
  final bool aiPrefilled;

  const _ExpenseFormDialog({
    required this.categories,
    required this.initialLabel,
    required this.initialAmount,
    required this.initialCategoryId,
    required this.initialMethod,
    required this.aiPrefilled,
  });

  @override
  State<_ExpenseFormDialog> createState() => _ExpenseFormDialogState();
}

class _ExpenseFormDialogState extends State<_ExpenseFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelController;
  late final TextEditingController _amountController;
  String? _categoryId;
  String _method = PaymentMethods.cash;
  DateTime _spentAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _labelController = TextEditingController(text: widget.initialLabel ?? '');
    final initialAmount = widget.initialAmount;
    _amountController = TextEditingController(
      text: (initialAmount != null && initialAmount > 0)
          ? '$initialAmount'
          : '',
    );
    final initialCategory = widget.initialCategoryId;
    _categoryId = widget.categories.any((c) => c.id == initialCategory)
        ? initialCategory
        : null;
    if (PaymentMethods.all.contains(widget.initialMethod)) {
      _method = widget.initialMethod!;
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = int.tryParse(_amountController.text.trim()) ?? 0;
    Navigator.of(context).pop(
      _ExpenseFormData(
        categoryId: _categoryId,
        label: _labelController.text.trim(),
        amount: amount,
        method: _method,
        spentAt: _spentAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nouvelle dépense'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.aiPrefilled) const AiPrefillBanner(),
              DropdownButtonFormField<String?>(
                initialValue: _categoryId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Catégorie',
                  prefixIcon: Icon(Icons.category_outlined),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Sans catégorie'),
                  ),
                  for (final category in widget.categories)
                    DropdownMenuItem<String?>(
                      value: category.id,
                      child: Text(category.name),
                    ),
                ],
                onChanged: (value) => setState(() => _categoryId = value),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _labelController,
                autofocus: !widget.aiPrefilled,
                textCapitalization: TextCapitalization.sentences,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Le libellé est obligatoire.'
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Libellé de la dépense',
                  hintText: 'Ex. : Loyer du magasin',
                  prefixIcon: Icon(Icons.receipt_long_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amountController,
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
                  labelText: 'Montant (FCFA)',
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _method,
                decoration: const InputDecoration(
                  labelText: 'Moyen de paiement',
                  prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                ),
                items: [
                  for (final m in PaymentMethods.all)
                    DropdownMenuItem(
                      value: m,
                      child: Text(PaymentMethods.label(m)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _method = value);
                },
              ),
              const SizedBox(height: 12),
              _DateField(
                label: 'Date de la dépense',
                date: _spentAt,
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _spentAt,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      _spentAt = DateTime(
                        picked.year,
                        picked.month,
                        picked.day,
                        DateTime.now().hour,
                        DateTime.now().minute,
                      );
                    });
                  }
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

/// Formulaire de création d'une recette diverse (dialogue), réutilisé par
/// l'onglet Recettes et par la saisie intelligente.
Future<bool> showIncomeFormDialog(
  BuildContext context,
  WidgetRef ref, {
  required String shopId,
  String? initialSource,
  String? initialCategory,
  int? initialAmount,
  String? initialMethod,
  String? initialNote,
  bool aiPrefilled = false,
}) async {
  final data = await showDialog<_IncomeFormData>(
    context: context,
    builder: (_) => _IncomeFormDialog(
      initialSource: initialSource,
      initialCategory: initialCategory,
      initialAmount: initialAmount,
      initialMethod: initialMethod,
      initialNote: initialNote,
      aiPrefilled: aiPrefilled,
    ),
  );
  if (data == null) return false;
  try {
    await ref.read(appServicesProvider).expenses.createIncome(
          shopId: shopId,
          source: data.source,
          category: data.category,
          amount: data.amount,
          method: data.method,
          note: data.note,
          receivedAt: data.receivedAt,
        );
    if (context.mounted) showSuccess(context, 'Recette enregistrée.');
    return true;
  } catch (error) {
    if (context.mounted) showError(context, error);
    return false;
  }
}

class _IncomeFormData {
  final String source;
  final String? category;
  final int amount;
  final String method;
  final String? note;
  final DateTime receivedAt;

  const _IncomeFormData({
    required this.source,
    required this.category,
    required this.amount,
    required this.method,
    required this.note,
    required this.receivedAt,
  });
}

class _IncomeFormDialog extends StatefulWidget {
  final String? initialSource;
  final String? initialCategory;
  final int? initialAmount;
  final String? initialMethod;
  final String? initialNote;
  final bool aiPrefilled;

  const _IncomeFormDialog({
    required this.initialSource,
    required this.initialCategory,
    required this.initialAmount,
    required this.initialMethod,
    required this.initialNote,
    required this.aiPrefilled,
  });

  @override
  State<_IncomeFormDialog> createState() => _IncomeFormDialogState();
}

class _IncomeFormDialogState extends State<_IncomeFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _sourceController;
  late final TextEditingController _categoryController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  String _method = PaymentMethods.cash;
  DateTime _receivedAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _sourceController =
        TextEditingController(text: widget.initialSource ?? '');
    _categoryController =
        TextEditingController(text: widget.initialCategory ?? '');
    final initialAmount = widget.initialAmount;
    _amountController = TextEditingController(
      text: (initialAmount != null && initialAmount > 0)
          ? '$initialAmount'
          : '',
    );
    _noteController = TextEditingController(text: widget.initialNote ?? '');
    if (PaymentMethods.all.contains(widget.initialMethod)) {
      _method = widget.initialMethod!;
    }
  }

  @override
  void dispose() {
    _sourceController.dispose();
    _categoryController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final category = _categoryController.text.trim();
    final note = _noteController.text.trim();
    Navigator.of(context).pop(
      _IncomeFormData(
        source: _sourceController.text.trim(),
        category: category.isEmpty ? null : category,
        amount: int.tryParse(_amountController.text.trim()) ?? 0,
        method: _method,
        note: note.isEmpty ? null : note,
        receivedAt: _receivedAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nouvelle recette diverse'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.aiPrefilled) const AiPrefillBanner(),
              const Text(
                'Recette encaissée en dehors des ventes (apport, loyer perçu, service…). Elle améliore la trésorerie et le bénéfice, sans gonfler le chiffre d’affaires.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _sourceController,
                autofocus: !widget.aiPrefilled,
                textCapitalization: TextCapitalization.sentences,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'La source est obligatoire.'
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Source de la recette',
                  hintText: 'Ex. : Apport personnel',
                  prefixIcon: Icon(Icons.source_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _categoryController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Catégorie (facultatif)',
                  prefixIcon: Icon(Icons.category_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amountController,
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
                  labelText: 'Montant (FCFA)',
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _method,
                decoration: const InputDecoration(
                  labelText: 'Moyen d’encaissement',
                  prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                ),
                items: [
                  for (final m in PaymentMethods.all)
                    DropdownMenuItem(
                      value: m,
                      child: Text(PaymentMethods.label(m)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _method = value);
                },
              ),
              const SizedBox(height: 12),
              _DateField(
                label: 'Date de la recette',
                date: _receivedAt,
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _receivedAt,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      _receivedAt = DateTime(
                        picked.year,
                        picked.month,
                        picked.day,
                        DateTime.now().hour,
                        DateTime.now().minute,
                      );
                    });
                  }
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _noteController,
                textCapitalization: TextCapitalization.sentences,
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
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _DateField extends StatelessWidget {
  final String label;
  final DateTime date;
  final VoidCallback onTap;

  const _DateField({
    required this.label,
    required this.date,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.calendar_today_outlined),
        ),
        child: Text(formatDate(date)),
      ),
    );
  }
}

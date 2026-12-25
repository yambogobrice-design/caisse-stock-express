import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/sync_chip.dart';
import '../domain/entities.dart';

final debtPaymentsProvider =
    StreamProvider.family<List<DebtPayment>, String>((ref, debtId) {
  return ref.watch(appServicesProvider).debts.watchPayments(debtId);
});

// ---------------------------------------------------------------------------
// Dialogues partagés
// ---------------------------------------------------------------------------

Future<Customer?> showCustomerFormDialog(
  BuildContext context,
  WidgetRef ref,
  String shopId, {
  Customer? customer,
}) async {
  final formKey = GlobalKey<FormState>();
  final nameController = TextEditingController(text: customer?.name ?? '');
  final phoneController = TextEditingController(text: customer?.phone ?? '');
  final addressController =
      TextEditingController(text: customer?.address ?? '');
  final noteController = TextEditingController(text: customer?.note ?? '');
  final submitted = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(customer == null ? 'Nouveau client' : 'Modifier le client'),
      content: Form(
        key: formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Le nom du client est obligatoire.'
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Nom complet *',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Téléphone',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: addressController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Adresse / quartier',
                  prefixIcon: Icon(Icons.location_on_outlined),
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
          child: Text(customer == null ? 'Ajouter' : 'Enregistrer'),
        ),
      ],
    ),
  );
  Customer? result;
  try {
    if (submitted == true) {
      final services = ref.read(appServicesProvider);
      if (customer == null) {
        result = await services.customers.createCustomer(
          shopId: shopId,
          name: nameController.text.trim(),
          phone: phoneController.text.trim().isEmpty
              ? null
              : phoneController.text.trim(),
          address: addressController.text.trim().isEmpty
              ? null
              : addressController.text.trim(),
          note: noteController.text.trim().isEmpty
              ? null
              : noteController.text.trim(),
        );
      } else {
        await services.customers.updateCustomer(
          customer: customer,
          name: nameController.text.trim(),
          phone: phoneController.text.trim().isEmpty
              ? null
              : phoneController.text.trim(),
          address: addressController.text.trim().isEmpty
              ? null
              : addressController.text.trim(),
          note: noteController.text.trim().isEmpty
              ? null
              : noteController.text.trim(),
        );
        result = customer;
      }
      if (context.mounted) {
        showSuccess(
          context,
          customer == null ? 'Client ajouté.' : 'Client mis à jour.',
        );
      }
    }
  } catch (error) {
    if (context.mounted) showError(context, error);
  } finally {
    nameController.dispose();
    phoneController.dispose();
    addressController.dispose();
    noteController.dispose();
  }
  return result;
}

Future<bool> showNewDebtDialog(
  BuildContext context,
  WidgetRef ref,
  String shopId,
  Customer customer,
) async {
  final formKey = GlobalKey<FormState>();
  final amountController = TextEditingController();
  final noteController = TextEditingController();
  final submitted = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Crédit pour ${customer.name}'),
      content: Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Enregistrez une avance ou une vente à crédit accordée à ce client.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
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
                labelText: 'Montant du crédit (FCFA)',
                prefixIcon: Icon(Icons.handshake_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: noteController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Motif / note (facultatif)',
                prefixIcon: Icon(Icons.notes_outlined),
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
          child: const Text('Accorder le crédit'),
        ),
      ],
    ),
  );
  try {
    if (submitted == true) {
      await ref.read(appServicesProvider).debts.createDebt(
            shopId: shopId,
            customerId: customer.id,
            principal: int.tryParse(amountController.text.trim()) ?? 0,
            note: noteController.text.trim().isEmpty
                ? null
                : noteController.text.trim(),
          );
      if (context.mounted) showSuccess(context, 'Crédit enregistré.');
      return true;
    }
  } catch (error) {
    if (context.mounted) showError(context, error);
  } finally {
    amountController.dispose();
    noteController.dispose();
  }
  return false;
}

Future<bool> showDebtPaymentDialog(
  BuildContext context,
  WidgetRef ref,
  Debt debt, {
  String? customerName,
}) async {
  final formKey = GlobalKey<FormState>();
  final amountController = TextEditingController(text: '${debt.remaining}');
  final noteController = TextEditingController();
  String method = PaymentMethods.cash;
  final submitted = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Encaisser un remboursement'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${customerName ?? 'Client'} • Restant dû : ${formatMoney(debt.remaining)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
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
                    if (parsed > debt.remaining) {
                      return 'Le montant dépasse le solde restant.';
                    }
                    return null;
                  },
                  decoration: const InputDecoration(
                    labelText: 'Montant reçu (FCFA)',
                    prefixIcon: Icon(Icons.payments_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(
                    labelText: 'Moyen de paiement',
                    prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: PaymentMethods.cash,
                      child: Text('Espèces'),
                    ),
                    DropdownMenuItem(
                      value: PaymentMethods.mobileMoney,
                      child: Text('Mobile Money'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => method = value);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: noteController,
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
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(true);
              }
            },
            child: const Text('Encaisser'),
          ),
        ],
      ),
    ),
  );
  try {
    if (submitted == true) {
      await ref.read(appServicesProvider).debts.recordPayment(
            debtId: debt.id,
            amount: int.tryParse(amountController.text.trim()) ?? 0,
            method: method,
            note: noteController.text.trim().isEmpty
                ? null
                : noteController.text.trim(),
          );
      if (context.mounted) {
        showSuccess(
          context,
          debt.remaining - (int.tryParse(amountController.text.trim()) ?? 0) == 0
              ? 'Crédit intégralement remboursé.'
              : 'Remboursement enregistré.',
        );
      }
      return true;
    }
  } catch (error) {
    if (context.mounted) showError(context, error);
  } finally {
    amountController.dispose();
    noteController.dispose();
  }
  return false;
}

Future<void> showDebtHistorySheet(
  BuildContext context,
  Debt debt, {
  String? customerName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => _DebtHistorySheet(
      debt: debt,
      customerName: customerName,
    ),
  );
}

class _DebtHistorySheet extends ConsumerWidget {
  final Debt debt;
  final String? customerName;

  const _DebtHistorySheet({required this.debt, this.customerName});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paymentsAsync = ref.watch(debtPaymentsProvider(debt.id));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Historique du crédit',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              '${customerName ?? 'Client'} • Accordé le ${formatDateTimeIso(debt.createdAt)}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MiniBox(
                    label: 'Montant initial',
                    value: formatMoney(debt.principal),
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniBox(
                    label: 'Remboursé',
                    value: formatMoney(debt.paidAmount),
                    color: AppColors.success,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniBox(
                    label: 'Restant dû',
                    value: formatMoney(debt.remaining),
                    color: debt.remaining > 0 ? AppColors.danger : AppColors.success,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.45,
              ),
              child: paymentsAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(20),
                  child: LoadingView(),
                ),
                error: (_, _) => const ErrorView(
                  message: 'Historique indisponible.',
                ),
                data: (payments) => payments.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'Aucun remboursement enregistré pour ce crédit.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: payments.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final payment = payments[index];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const CircleAvatar(
                              backgroundColor: AppColors.primaryLight,
                              child: Icon(Icons.south_west,
                                  color: AppColors.primary, size: 18),
                            ),
                            title: Text(
                              '+ ${formatMoney(payment.amount)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.success,
                              ),
                            ),
                            subtitle: Text(
                              '${PaymentMethods.label(payment.method)} • ${formatDateTimeIso(payment.paidAt)}'
                              '${payment.note == null ? '' : '\n${payment.note}'}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Liste des clients
// ---------------------------------------------------------------------------

class CustomersPage extends ConsumerStatefulWidget {
  const CustomersPage({super.key});

  @override
  ConsumerState<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends ConsumerState<CustomersPage> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _deleteCustomer(Customer customer) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Supprimer le client ?',
      message:
          '« ${customer.name} » sera supprimé. Cette action est impossible s’il reste des crédits en cours.',
      confirmLabel: 'Supprimer',
    );
    if (!confirmed) return;
    try {
      await ref.read(appServicesProvider).customers.deleteCustomer(customer.id);
      if (mounted) showSuccess(context, 'Client supprimé.');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shopId = ref.watch(activeShopIdProvider);
    final customersAsync = shopId == null
        ? const AsyncValue<List<Customer>>.data([])
        : ref.watch(customersStreamProvider(shopId));
    final debts = shopId == null
        ? const <Debt>[]
        : (ref.watch(allDebtsStreamProvider(shopId)).value ?? const <Debt>[]);
    final outstanding = <String, int>{};
    for (final debt in debts) {
      if (debt.isOpen) {
        outstanding[debt.customerId] =
            (outstanding[debt.customerId] ?? 0) + debt.remaining;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Clients'),
        actions: const [SyncStatusChip()],
      ),
      floatingActionButton: shopId == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showCustomerFormDialog(context, ref, shopId),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Client'),
            ),
      body: customersAsync.when(
        loading: () => const LoadingView(),
        error: (_, _) =>
            const ErrorView(message: 'Impossible de charger les clients.'),
        data: (customers) {
          final query = _query.trim().toLowerCase();
          final filtered = customers.where((customer) {
            if (query.isEmpty) return true;
            return '${customer.name} ${customer.phone ?? ''}'
                .toLowerCase()
                .contains(query);
          }).toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: SearchField(
                  controller: _searchController,
                  hintText: 'Rechercher un client ou un téléphone…',
                  onChanged: (value) => setState(() => _query = value),
                  onClear: () => setState(() => _query = ''),
                ),
              ),
              Expanded(
                child: customers.isEmpty
                    ? EmptyState(
                        icon: Icons.people_outline,
                        title: 'Aucun client',
                        message:
                            'Ajoutez vos clients fidèles pour suivre leurs achats à crédit et leurs remboursements.',
                        actionLabel: 'Ajouter un client',
                        onAction: shopId == null
                            ? null
                            : () =>
                                showCustomerFormDialog(context, ref, shopId),
                      )
                    : filtered.isEmpty
                        ? const EmptyState(
                            icon: Icons.search_off,
                            title: 'Aucun client trouvé',
                            message: 'Essayez un autre nom ou numéro.',
                          )
                        : RefreshIndicator(
                            onRefresh: () async {
                              if (shopId != null) {
                                ref.invalidate(customersStreamProvider(shopId));
                              }
                            },
                            child: ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding:
                                  const EdgeInsets.fromLTRB(16, 4, 16, 96),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final customer = filtered[index];
                                final due = outstanding[customer.id] ?? 0;
                                return AppCard(
                                  padding: const EdgeInsets.all(12),
                                  onTap: () => context
                                      .push('/customers/${customer.id}'),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 23,
                                        backgroundColor: AppColors.primaryLight,
                                        child: Text(
                                          customer.name.trim().isEmpty
                                              ? '?'
                                              : customer.name
                                                  .trim()[0]
                                                  .toUpperCase(),
                                          style: const TextStyle(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              customer.name,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            if (customer.phone != null)
                                              Text(
                                                customer.phone!,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color:
                                                      AppColors.textSecondary,
                                                ),
                                              ),
                                            if (due > 0)
                                              Text(
                                                'Crédit en cours : ${formatMoney(due)}',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: AppColors.warning,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      PopupMenuButton<String>(
                                        tooltip: 'Actions',
                                        onSelected: (action) {
                                          if (action == 'edit') {
                                            showCustomerFormDialog(
                                              context,
                                              ref,
                                              customer.shopId,
                                              customer: customer,
                                            );
                                          } else if (action == 'delete') {
                                            _deleteCustomer(customer);
                                          }
                                        },
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(
                                            value: 'edit',
                                            child: Text('Modifier'),
                                          ),
                                          PopupMenuItem(
                                            value: 'delete',
                                            child: Text(
                                              'Supprimer',
                                              style: TextStyle(
                                                  color: AppColors.danger),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const Icon(Icons.chevron_right,
                                          color: AppColors.textSecondary),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Fiche client
// ---------------------------------------------------------------------------

class CustomerDetailPage extends ConsumerWidget {
  final String customerId;

  const CustomerDetailPage({super.key, required this.customerId});

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Customer customer,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Supprimer le client ?',
      message:
          '« ${customer.name} » sera supprimé. Les crédits en cours doivent d’abord être soldés.',
      confirmLabel: 'Supprimer',
    );
    if (!confirmed) return;
    try {
      await ref.read(appServicesProvider).customers.deleteCustomer(customer.id);
      if (context.mounted) {
        showSuccess(context, 'Client supprimé.');
        if (context.canPop()) context.pop();
      }
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shopId = ref.watch(activeShopIdProvider);
    if (shopId == null) return const Scaffold(body: LoadingView());
    final customersAsync = ref.watch(customersStreamProvider(shopId));
    final debtsAsync = ref.watch(allDebtsStreamProvider(shopId));
    final customers = customersAsync.value ?? const <Customer>[];
    Customer? customer;
    for (final c in customers) {
      if (c.id == customerId) {
        customer = c;
        break;
      }
    }
    if (customersAsync.isLoading && customer == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Client')),
        body: const LoadingView(),
      );
    }
    if (customer == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Client')),
        body: const EmptyState(
          icon: Icons.person_off_outlined,
          title: 'Client introuvable',
          message: 'Ce client a été supprimé ou n’existe plus.',
        ),
      );
    }
    final debts = (debtsAsync.value ?? const <Debt>[])
        .where((d) => d.customerId == customerId)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final openDebts = debts.where((d) => d.isOpen).toList();
    final remaining = openDebts.fold<int>(0, (sum, d) => sum + d.remaining);
    final repaid = debts.fold<int>(0, (sum, d) => sum + d.paidAmount);
    final current = customer;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fiche client'),
        actions: [
          IconButton(
            tooltip: 'Modifier',
            onPressed: () =>
                showCustomerFormDialog(context, ref, shopId, customer: current),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Supprimer',
            onPressed: () => _delete(context, ref, current),
            icon: const Icon(Icons.delete_outline, color: AppColors.danger),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showNewDebtDialog(context, ref, shopId, current),
        icon: const Icon(Icons.add_card),
        label: const Text('Nouveau crédit'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(customersStreamProvider(shopId));
          ref.invalidate(allDebtsStreamProvider(shopId));
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            ContentConstraint(
              maxWidth: 820,
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: AppColors.primaryLight,
                              child: Text(
                                current.name.trim().isEmpty
                                    ? '?'
                                    : current.name.trim()[0].toUpperCase(),
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 22,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    current.name,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge,
                                  ),
                                  if (current.phone != null)
                                    Text(
                                      current.phone!,
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  if (current.address != null)
                                    Text(
                                      current.address!,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (current.note != null) ...[
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              current.note!,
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
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _MiniBox(
                          label: 'Crédit restant',
                          value: formatMoney(remaining),
                          color: remaining > 0
                              ? AppColors.danger
                              : AppColors.success,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MiniBox(
                          label: 'Total remboursé',
                          value: formatMoney(repaid),
                          color: AppColors.success,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MiniBox(
                          label: 'Crédits en cours',
                          value: '${openDebts.length}',
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SectionHeader('Crédits et remboursements'),
                  if (debts.isEmpty)
                    const AppCard(
                      child: Text(
                        'Ce client n’a aucun crédit. Vous pouvez lui accorder un crédit manuel ou enregistrer une vente à crédit depuis la caisse.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    )
                  else
                    for (final debt in debts) ...[
                      _DebtCard(
                        debt: debt,
                        customerName: current.name,
                        onPay: debt.isOpen
                            ? () => showDebtPaymentDialog(
                                  context,
                                  ref,
                                  debt,
                                  customerName: current.name,
                                )
                            : null,
                        onHistory: () => showDebtHistorySheet(
                          context,
                          debt,
                          customerName: current.name,
                        ),
                      ),
                      const SizedBox(height: 10),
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

// ---------------------------------------------------------------------------
// Écran Crédits
// ---------------------------------------------------------------------------

class DebtsPage extends ConsumerStatefulWidget {
  const DebtsPage({super.key});

  @override
  ConsumerState<DebtsPage> createState() => _DebtsPageState();
}

class _DebtsPageState extends ConsumerState<DebtsPage> {
  bool _onlyOpen = true;

  @override
  Widget build(BuildContext context) {
    final shopId = ref.watch(activeShopIdProvider);
    if (shopId == null) {
      return const Scaffold(body: LoadingView());
    }
    final summaryAsync = ref.watch(debtSummaryStreamProvider(shopId));
    final debtsAsync = ref.watch(allDebtsStreamProvider(shopId));
    final customersAsync = ref.watch(customersStreamProvider(shopId));
    final names = {
      for (final c in customersAsync.value ?? const <Customer>[]) c.id: c.name,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Crédits clients'),
        actions: const [SyncStatusChip()],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(allDebtsStreamProvider(shopId));
          ref.invalidate(debtSummaryStreamProvider(shopId));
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
                  summaryAsync.when(
                    loading: () => const SizedBox(
                      height: 100,
                      child: LoadingView(),
                    ),
                    error: (_, _) => const SizedBox.shrink(),
                    data: (summary) => Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _SummaryCard(
                                label: 'Restant à encaisser',
                                value: formatMoney(summary.totalRemaining),
                                icon: Icons.hourglass_bottom,
                                color: AppColors.danger,
                                background: AppColors.dangerSoft,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _SummaryCard(
                                label: 'Total remboursé',
                                value: formatMoney(summary.totalRepaid),
                                icon: Icons.check_circle_outline,
                                color: AppColors.success,
                                background: AppColors.primaryLight,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _SummaryCard(
                                label: 'Crédits en cours',
                                value: '${summary.openDebtsCount}',
                                icon: Icons.handshake_outlined,
                                color: AppColors.primary,
                                background: AppColors.primaryLight,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _SummaryCard(
                                label: 'Clients débiteurs',
                                value: '${summary.debtorCount}',
                                icon: Icons.people_outline,
                                color: AppColors.warning,
                                background: AppColors.accentSoft,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('En cours'),
                        selected: _onlyOpen,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _onlyOpen = true),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Tous les crédits'),
                        selected: !_onlyOpen,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _onlyOpen = false),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  debtsAsync.when(
                    loading: () => const LoadingView(),
                    error: (_, _) =>
                        const ErrorView(message: 'Impossible de charger les crédits.'),
                    data: (allDebts) {
                      final debts = (_onlyOpen
                              ? allDebts.where((d) => d.isOpen)
                              : allDebts)
                          .toList()
                        ..sort((a, b) {
                          if (a.isOpen != b.isOpen) return a.isOpen ? -1 : 1;
                          return b.createdAt.compareTo(a.createdAt);
                        });
                      if (debts.isEmpty) {
                        return EmptyState(
                          icon: Icons.handshake_outlined,
                          title: _onlyOpen
                              ? 'Aucun crédit en cours'
                              : 'Aucun crédit enregistré',
                          message:
                              'Les ventes à crédit et les crédits accordés aux clients apparaîtront ici. Encaissez leurs remboursements pour solder les dettes.',
                        );
                      }
                      return Column(
                        children: [
                          for (final debt in debts) ...[
                            _DebtCard(
                              debt: debt,
                              customerName:
                                  names[debt.customerId] ?? 'Client supprimé',
                              onPay: debt.isOpen
                                  ? () => showDebtPaymentDialog(
                                        context,
                                        ref,
                                        debt,
                                        customerName: names[debt.customerId],
                                      )
                                  : null,
                              onHistory: () => showDebtHistorySheet(
                                context,
                                debt,
                                customerName: names[debt.customerId],
                              ),
                            ),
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
}

// ---------------------------------------------------------------------------
// Composants
// ---------------------------------------------------------------------------

class _DebtCard extends StatelessWidget {
  final Debt debt;
  final String customerName;
  final VoidCallback? onPay;
  final VoidCallback onHistory;

  const _DebtCard({
    required this.debt,
    required this.customerName,
    required this.onPay,
    required this.onHistory,
  });

  @override
  Widget build(BuildContext context) {
    final progress = debt.principal <= 0 ? 0.0 : debt.paidAmount / debt.principal;
    final open = debt.isOpen;
    final badge = debt.status == DebtStatus.paid
        ? const StatusBadge(
            label: 'Soldé',
            color: AppColors.success,
            background: AppColors.primaryLight,
          )
        : (debt.status == DebtStatus.cancelled
            ? const StatusBadge(
                label: 'Annulé',
                color: AppColors.textSecondary,
                background: AppColors.surfaceGrey,
              )
            : const StatusBadge(
                label: 'En cours',
                color: AppColors.danger,
                background: AppColors.dangerSoft,
              ));
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  customerName,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              badge,
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Accordé le ${formatDateTimeIso(debt.createdAt)}'
            '${debt.saleId != null ? ' • Vente à crédit' : ' • Crédit manuel'}',
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          if (debt.note != null) ...[
            const SizedBox(height: 2),
            Text(
              debt.note!,
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 7,
              backgroundColor: AppColors.surfaceGrey,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Initial : ${formatMoney(debt.principal)}\nRemboursé : ${formatMoney(debt.paidAmount)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'Restant dû',
                    style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                  Text(
                    formatMoney(debt.remaining),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: open ? AppColors.danger : AppColors.success,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              TextButton.icon(
                onPressed: onHistory,
                icon: const Icon(Icons.history, size: 18),
                label: const Text('Historique'),
              ),
              const Spacer(),
              if (onPay != null)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: onPay,
                  icon: const Icon(Icons.payments_outlined, size: 18),
                  label: const Text('Encaisser'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniBox({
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

class _SummaryCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final Color background;

  const _SummaryCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.background,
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
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

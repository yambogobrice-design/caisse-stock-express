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
import '../domain/entities.dart';
import '../domain/tontine_calculator.dart';
import '../domain/tontine_repository.dart';

// ---------------------------------------------------------------------------
// Liste des tontines
// ---------------------------------------------------------------------------

class TontinesPage extends ConsumerWidget {
  const TontinesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shopId = ref.watch(activeShopIdProvider);
    final tontinesAsync = shopId == null
        ? const AsyncValue<List<Tontine>>.data([])
        : ref.watch(tontinesStreamProvider(shopId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tontines'),
        actions: const [SyncStatusChip()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/tontines/new'),
        icon: const Icon(Icons.add),
        label: const Text('Tontine'),
      ),
      body: tontinesAsync.when(
        loading: () => const LoadingView(),
        error: (_, _) =>
            const ErrorView(message: 'Impossible de charger les tontines.'),
        data: (tontines) {
          return RefreshIndicator(
            onRefresh: () async {
              if (shopId != null) ref.invalidate(tontinesStreamProvider(shopId));
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                ContentConstraint(
                  maxWidth: 860,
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
                            Icon(Icons.info_outline,
                                size: 18, color: AppColors.primary),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Les fonds des tontines sont suivis séparément de la caisse commerciale. '
                                'Chaque tontine possède ses membres, ses cotisations, ses distributions et son rapport.',
                                style: TextStyle(
                                    fontSize: 12.5, color: AppColors.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (tontines.isEmpty)
                        EmptyState(
                          icon: Icons.groups_outlined,
                          title: 'Aucune tontine',
                          message:
                              'Créez une tontine pour suivre les cotisations périodiques de vos membres, les retards et les distributions.',
                          actionLabel: 'Créer une tontine',
                          onAction: () => context.push('/tontines/new'),
                        )
                      else
                        for (final tontine in tontines) ...[
                          _TontineCard(
                            tontine: tontine,
                            onTap: () => context.push('/tontines/${tontine.id}'),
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
}

class _TontineCard extends StatelessWidget {
  final Tontine tontine;
  final VoidCallback onTap;

  const _TontineCard({required this.tontine, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final active = tontine.status == TontineStatus.active;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: active ? AppColors.primaryLight : AppColors.surfaceGrey,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              Icons.groups_outlined,
              color: active ? AppColors.primary : AppColors.textSecondary,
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
                        tontine.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ),
                    StatusBadge(
                      label: TontineStatus.label(tontine.status),
                      color: active ? AppColors.primary : AppColors.textSecondary,
                      background: active
                          ? AppColors.primaryLight
                          : AppColors.surfaceGrey,
                    ),
                  ],
                ),
                if (tontine.description != null)
                  Text(
                    tontine.description!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary),
                  ),
                const SizedBox(height: 4),
                Text(
                  '${formatMoney(tontine.contributionAmount)} • ${TontineFrequencies.label(tontine.frequency)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  'Début : ${formatDateIso(tontine.startDate)}'
                  '${tontine.endDate == null ? '' : ' • Fin : ${formatDateIso(tontine.endDate!)}'}',
                  style: const TextStyle(
                      fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.textSecondary),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Formulaire tontine
// ---------------------------------------------------------------------------

class TontineFormPage extends ConsumerStatefulWidget {
  final String? tontineId;

  const TontineFormPage({super.key, this.tontineId});

  @override
  ConsumerState<TontineFormPage> createState() => _TontineFormPageState();
}

class _TontineFormPageState extends ConsumerState<TontineFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _amount = TextEditingController();

  Tontine? _existing;
  String _frequency = TontineFrequencies.weekly;
  DateTime _startDate = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );
  bool _hasEndDate = false;
  DateTime? _endDate;
  bool _loading = false;
  bool _saving = false;
  String? _loadError;

  bool get _isEdit => widget.tontineId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final tontine = await ref
          .read(appServicesProvider)
          .tontines
          .getTontine(widget.tontineId!);
      if (tontine == null) throw const NotFoundFailure('Tontine introuvable.');
      if (!mounted) return;
      setState(() {
        _existing = tontine;
        _name.text = tontine.name;
        _description.text = tontine.description ?? '';
        _amount.text = '${tontine.contributionAmount}';
        _frequency = tontine.frequency;
        _startDate = DateTime.parse(tontine.startDate);
        _hasEndDate = tontine.endDate != null;
        _endDate = tontine.endDate == null ? null : DateTime.parse(tontine.endDate!);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Impossible de charger cette tontine.';
        _loading = false;
      });
    }
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : (_endDate ?? _startDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: isStart ? 'Date de début' : 'Date de fin',
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_hasEndDate) {
      if (_endDate == null) {
        showError(context, const ValidationFailure('Choisissez la date de fin.'));
        return;
      }
      if (!_endDate!.isAfter(_startDate)) {
        showError(
          context,
          const ValidationFailure(
            'La date de fin doit être postérieure à la date de début.',
          ),
        );
        return;
      }
    }
    setState(() => _saving = true);
    final services = ref.read(appServicesProvider);
    try {
      final amount = int.tryParse(_amount.text.trim()) ?? 0;
      if (_existing == null) {
        final shopId = ref.read(activeShopIdProvider);
        if (shopId == null) {
          throw const ValidationFailure('Aucune boutique active.');
        }
        await services.tontines.createTontine(
          shopId: shopId,
          name: _name.text,
          description: _description.text.trim().isEmpty
              ? null
              : _description.text.trim(),
          contributionAmount: amount,
          frequency: _frequency,
          startDate: _startDate,
          endDate: _hasEndDate ? _endDate : null,
        );
      } else {
        await services.tontines.updateTontine(
          tontine: _existing!,
          name: _name.text,
          description: _description.text.trim().isEmpty
              ? null
              : _description.text.trim(),
          contributionAmount: amount,
          frequency: _frequency,
          startDate: _startDate,
          endDate: _hasEndDate ? _endDate : null,
        );
      }
      if (!mounted) return;
      showSuccess(
        context,
        _existing == null ? 'Tontine créée.' : 'Tontine mise à jour.',
      );
      context.pop();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Modifier la tontine' : 'Nouvelle tontine'),
      ),
      body: _loading
          ? const LoadingView()
          : _loadError != null
              ? ErrorView(message: _loadError!, onRetry: _load)
              : SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 700),
                      child: Form(
                        key: _formKey,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                          children: [
                            TextFormField(
                              controller: _name,
                              textCapitalization: TextCapitalization.sentences,
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Le nom de la tontine est obligatoire.'
                                  : null,
                              decoration: const InputDecoration(
                                labelText: 'Nom de la tontine *',
                                hintText: 'Ex. : Tontine des commerçantes',
                                prefixIcon: Icon(Icons.groups_outlined),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _description,
                              maxLines: 2,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                labelText: 'Description (facultatif)',
                                prefixIcon: Icon(Icons.notes_outlined),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _amount,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              validator: (v) {
                                final parsed = int.tryParse((v ?? '').trim());
                                if (parsed == null || parsed <= 0) {
                                  return 'Saisissez un montant supérieur à 0.';
                                }
                                return null;
                              },
                              decoration: const InputDecoration(
                                labelText: 'Montant de la cotisation (FCFA) *',
                                prefixIcon: Icon(Icons.payments_outlined),
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'Fréquence des cotisations',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final frequency in TontineFrequencies.all)
                                  ChoiceChip(
                                    label: Text(
                                        TontineFrequencies.label(frequency)),
                                    selected: _frequency == frequency,
                                    showCheckmark: false,
                                    onSelected: (_) =>
                                        setState(() => _frequency = frequency),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            _DateTile(
                              label: 'Date de début',
                              date: _startDate,
                              onTap: () => _pickDate(isStart: true),
                            ),
                            const SizedBox(height: 8),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Date de fin (facultatif)',
                                style: TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 14),
                              ),
                              subtitle: const Text(
                                'Une fois la date de fin atteinte, les cotisations attendues s’arrêtent.',
                                style: TextStyle(fontSize: 12),
                              ),
                              value: _hasEndDate,
                              onChanged: (value) => setState(() {
                                _hasEndDate = value;
                                if (value && _endDate == null) {
                                  _endDate = _startDate.add(
                                      const Duration(days: 90));
                                }
                              }),
                            ),
                            if (_hasEndDate)
                              _DateTile(
                                label: 'Date de fin',
                                date: _endDate,
                                onTap: () => _pickDate(isStart: false),
                              ),
                            const SizedBox(height: 20),
                            FilledButton.icon(
                              onPressed: _saving ? null : _save,
                              icon: _saving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2.2, color: Colors.white),
                                    )
                                  : const Icon(Icons.check),
                              label: Text(
                                _isEdit
                                    ? 'Enregistrer les modifications'
                                    : 'Créer la tontine',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
    );
  }
}

class _DateTile extends StatelessWidget {
  final String label;
  final DateTime? date;
  final VoidCallback onTap;

  const _DateTile({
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
        child: Text(date == null ? 'Choisir une date' : formatDate(date!)),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Détail de la tontine
// ---------------------------------------------------------------------------

class TontineDetailPage extends ConsumerStatefulWidget {
  final String tontineId;

  const TontineDetailPage({super.key, required this.tontineId});

  @override
  ConsumerState<TontineDetailPage> createState() => _TontineDetailPageState();
}

class _TontineDetailPageState extends ConsumerState<TontineDetailPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _closeTontine(Tontine tontine) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Clôturer la tontine ?',
      message:
          '« ${tontine.name} » passera au statut clôturé. Aucune nouvelle cotisation ni distribution ne pourra être enregistrée.',
      confirmLabel: 'Clôturer',
      destructive: false,
    );
    if (!confirmed) return;
    try {
      await ref.read(appServicesProvider).tontines.closeTontine(tontine.id);
      if (mounted) showSuccess(context, 'Tontine clôturée.');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _deleteTontine(Tontine tontine) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Supprimer la tontine ?',
      message:
          '« ${tontine.name} », ses membres, cotisations et distributions ne seront plus visibles. Cette action est définitive.',
      confirmLabel: 'Supprimer',
    );
    if (!confirmed) return;
    try {
      await ref.read(appServicesProvider).tontines.deleteTontine(tontine.id);
      if (mounted) {
        showSuccess(context, 'Tontine supprimée.');
        context.pop();
      }
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _removeMember(TontineMember member) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Retirer le membre ?',
      message:
          '« ${member.name} » sera retiré de la tontine. Ses cotisations et distributions passées sont conservées dans l’historique.',
      confirmLabel: 'Retirer',
    );
    if (!confirmed) return;
    try {
      await ref.read(appServicesProvider).tontines.removeMember(member.id);
      if (mounted) showSuccess(context, 'Membre retiré.');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _deleteContribution(Contribution contribution) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Supprimer la cotisation ?',
      message:
          'La cotisation de ${formatMoney(contribution.amount)} sera supprimée de l’historique.',
      confirmLabel: 'Supprimer',
    );
    if (!confirmed) return;
    try {
      await ref
          .read(appServicesProvider)
          .tontines
          .deleteContribution(contribution.id);
      if (mounted) showSuccess(context, 'Cotisation supprimée.');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _deleteDistribution(TontineDistribution distribution) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Supprimer la distribution ?',
      message:
          'La distribution de ${formatMoney(distribution.amount)} sera supprimée de l’historique.',
      confirmLabel: 'Supprimer',
    );
    if (!confirmed) return;
    try {
      await ref
          .read(appServicesProvider)
          .tontines
          .deleteDistribution(distribution.id);
      if (mounted) showSuccess(context, 'Distribution supprimée.');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _addMember(Tontine tontine) async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _MemberDialog(tontine: tontine),
    );
    if (created == true && mounted) showSuccess(context, 'Membre ajouté.');
  }

  Future<void> _addContribution(
    Tontine tontine,
    List<TontineMember> members,
  ) async {
    if (members.isEmpty) {
      showError(
        context,
        const ValidationFailure('Ajoutez d’abord un membre à la tontine.'),
      );
      _tabController.animateTo(1);
      return;
    }
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _ContributionDialog(tontine: tontine, members: members),
    );
    if (created == true && mounted) showSuccess(context, 'Cotisation enregistrée.');
  }

  Future<void> _addDistribution(
    Tontine tontine,
    List<TontineMember> members,
    int balance,
  ) async {
    if (members.isEmpty) {
      showError(
        context,
        const ValidationFailure('Ajoutez d’abord un membre à la tontine.'),
      );
      _tabController.animateTo(1);
      return;
    }
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _DistributionDialog(
        tontine: tontine,
        members: members,
        balance: balance,
      ),
    );
    if (created == true && mounted) {
      showSuccess(context, 'Distribution enregistrée.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final shopId = ref.watch(activeShopIdProvider);
    if (shopId == null) return const Scaffold(body: LoadingView());
    final tontinesAsync = ref.watch(tontinesStreamProvider(shopId));
    final membersAsync = ref.watch(tontineMembersStreamProvider(widget.tontineId));
    final contributionsAsync =
        ref.watch(contributionsStreamProvider(widget.tontineId));
    final distributionsAsync =
        ref.watch(distributionsStreamProvider(widget.tontineId));

    Tontine? tontine;
    for (final t in tontinesAsync.value ?? const <Tontine>[]) {
      if (t.id == widget.tontineId) {
        tontine = t;
        break;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(tontine?.name ?? 'Tontine'),
        actions: [
          if (tontine != null)
            PopupMenuButton<String>(
              tooltip: 'Actions',
              onSelected: (action) {
                switch (action) {
                  case 'edit':
                    context.push('/tontines/${tontine!.id}/edit');
                    break;
                  case 'close':
                    _closeTontine(tontine!);
                    break;
                  case 'delete':
                    _deleteTontine(tontine!);
                    break;
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'edit',
                  child: Text('Modifier'),
                ),
                if (tontine!.status == TontineStatus.active)
                  const PopupMenuItem(
                    value: 'close',
                    child: Text('Clôturer'),
                  ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Supprimer', style: TextStyle(color: AppColors.danger)),
                ),
              ],
            ),
        ],
      ),
      body: tontine == null
          ? (tontinesAsync.isLoading
              ? const LoadingView()
              : const EmptyState(
                  icon: Icons.groups_outlined,
                  title: 'Tontine introuvable',
                  message: 'Cette tontine a été supprimée ou n’existe plus.',
                ))
          : _buildContent(
              tontine,
              membersAsync,
              contributionsAsync,
              distributionsAsync,
            ),
    );
  }

  Widget _buildContent(
    Tontine tontine,
    AsyncValue<List<TontineMember>> membersAsync,
    AsyncValue<List<Contribution>> contributionsAsync,
    AsyncValue<List<TontineDistribution>> distributionsAsync,
  ) {
    if (membersAsync.isLoading ||
        contributionsAsync.isLoading ||
        distributionsAsync.isLoading) {
      return const LoadingView();
    }
    if (membersAsync.hasError || contributionsAsync.hasError || distributionsAsync.hasError) {
      return const ErrorView(message: 'Impossible de charger les données de la tontine.');
    }
    final members = membersAsync.value ?? const <TontineMember>[];
    final contributions = contributionsAsync.value ?? const <Contribution>[];
    final distributions =
        distributionsAsync.value ?? const <TontineDistribution>[];
    final report = TontineCalculator.buildReport(
      tontine: tontine,
      members: members,
      contributions: contributions,
      distributions: distributions,
      asOf: DateTime.now(),
    );
    final active = tontine.status == TontineStatus.active;
    final nameById = {for (final m in members) m.id: m.name};

    return NestedScrollView(
      headerSliverBuilder: (context, _) => [
        SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TontineHeaderCard(tontine: tontine),
                    const SizedBox(height: 12),
                    _TontineStatsGrid(stats: report.stats),
                    if (!active) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.lock_outline,
                                size: 18, color: AppColors.textSecondary),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Tontine clôturée : consultation uniquement. Aucune nouvelle cotisation ni distribution ne peut être ajoutée.',
                                style: TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ),
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: _TabBarDelegate(
            TabBar(
              controller: _tabController,
              tabs: const [
                Tab(text: 'Aperçu'),
                Tab(text: 'Membres'),
                Tab(text: 'Cotisations'),
                Tab(text: 'Distributions'),
              ],
            ),
          ),
        ),
      ],
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildOverview(report, active),
          _buildMembers(
            tontine,
            members,
            active,
            nameById,
          ),
          _buildContributions(
            tontine,
            contributions,
            nameById,
            active,
            members,
          ),
          _buildDistributions(
            tontine,
            distributions,
            nameById,
            active,
            members,
            report.stats.balance,
          ),
        ],
      ),
    );
  }

  Widget _buildOverview(TontineReport report, bool active) {
    if (report.memberDues.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          EmptyState(
            icon: Icons.person_add_alt_1_outlined,
            title: 'Aucun membre',
            message:
                'Ajoutez les membres de la tontine pour calculer les cotisations attendues et les retards de chacun.',
            actionLabel: active ? 'Ajouter un membre' : null,
            onAction: active ? () => _addMember(report.tontine) : null,
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Situation des membres',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Les cotisations attendues sont calculées depuis la date de début (ou l’ajout du membre) selon la fréquence choisie.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 10),
                for (final due in report.memberDues) ...[
                  _MemberDueCard(due: due),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMembers(
    Tontine tontine,
    List<TontineMember> members,
    bool active,
    Map<String, String> nameById,
  ) {
    return Stack(
      children: [
        if (members.isEmpty)
          EmptyState(
            icon: Icons.people_outline,
            title: 'Aucun membre inscrit',
            message: 'Ajoutez les participants à cette tontine.',
            actionLabel: active ? 'Ajouter un membre' : null,
            onAction: active ? () => _addMember(tontine) : null,
          )
        else
          ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: members.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final member = members[index];
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: AppCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: AppColors.primaryLight,
                          child: Text(
                            member.name.trim().isEmpty
                                ? '?'
                                : member.name.trim()[0].toUpperCase(),
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                member.name,
                                style:
                                    const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              if (member.phone != null)
                                Text(
                                  member.phone!,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary),
                                ),
                              Text(
                                'Ajouté le ${formatDateIso(member.createdAt)}',
                                style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        if (active)
                          IconButton(
                            tooltip: 'Retirer',
                            onPressed: () => _removeMember(member),
                            icon: const Icon(Icons.person_remove_outlined,
                                color: AppColors.danger),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        if (active)
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              heroTag: 'add_member',
              onPressed: () => _addMember(tontine),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Membre'),
            ),
          ),
      ],
    );
  }

  Widget _buildContributions(
    Tontine tontine,
    List<Contribution> contributions,
    Map<String, String> nameById,
    bool active,
    List<TontineMember> members,
  ) {
    final sorted = [...contributions]
      ..sort((a, b) => b.paidAt.compareTo(a.paidAt));
    return Stack(
      children: [
        if (sorted.isEmpty)
          EmptyState(
            icon: Icons.savings_outlined,
            title: 'Aucune cotisation',
            message:
                'Enregistrez les versements des membres pour suivre le montant collecté et les retards.',
            actionLabel: active ? 'Enregistrer une cotisation' : null,
            onAction: active ? () => _addContribution(tontine, members) : null,
          )
        else
          ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: sorted.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final contribution = sorted[index];
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: AppCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.south_west,
                              color: AppColors.primary, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                nameById[contribution.memberId] ??
                                    'Membre supprimé',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                formatDateTimeIso(contribution.paidAt),
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.textSecondary),
                              ),
                              if (contribution.note != null)
                                Text(
                                  contribution.note!,
                                  style: const TextStyle(
                                      fontSize: 12, color: AppColors.textSecondary),
                                ),
                            ],
                          ),
                        ),
                        Text(
                          '+ ${formatMoney(contribution.amount)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.success,
                          ),
                        ),
                        if (active)
                          IconButton(
                            tooltip: 'Supprimer',
                            onPressed: () => _deleteContribution(contribution),
                            icon: const Icon(Icons.delete_outline,
                                color: AppColors.danger, size: 20),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        if (active)
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              heroTag: 'add_contribution',
              onPressed: () => _addContribution(tontine, members),
              icon: const Icon(Icons.add),
              label: const Text('Cotisation'),
            ),
          ),
      ],
    );
  }

  Widget _buildDistributions(
    Tontine tontine,
    List<TontineDistribution> distributions,
    Map<String, String> nameById,
    bool active,
    List<TontineMember> members,
    int balance,
  ) {
    final sorted = [...distributions]
      ..sort((a, b) => b.distributedAt.compareTo(a.distributedAt));
    return Stack(
      children: [
        if (sorted.isEmpty)
          EmptyState(
            icon: Icons.card_giftcard_outlined,
            title: 'Aucune distribution',
            message:
                'Enregistrez les versements effectués aux membres bénéficiaires (le solde disponible est de ${formatMoney(balance)}).',
            actionLabel: active ? 'Enregistrer une distribution' : null,
            onAction: active
                ? () => _addDistribution(tontine, members, balance)
                : null,
          )
        else
          ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: sorted.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final distribution = sorted[index];
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: AppCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.accentSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.north_east,
                              color: AppColors.accent, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                nameById[distribution.memberId] ??
                                    'Membre supprimé',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                formatDateTimeIso(distribution.distributedAt),
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.textSecondary),
                              ),
                              if (distribution.note != null)
                                Text(
                                  distribution.note!,
                                  style: const TextStyle(
                                      fontSize: 12, color: AppColors.textSecondary),
                                ),
                            ],
                          ),
                        ),
                        Text(
                          '- ${formatMoney(distribution.amount)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.accent,
                          ),
                        ),
                        if (active)
                          IconButton(
                            tooltip: 'Supprimer',
                            onPressed: () => _deleteDistribution(distribution),
                            icon: const Icon(Icons.delete_outline,
                                color: AppColors.danger, size: 20),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        if (active)
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              heroTag: 'add_distribution',
              onPressed: () => _addDistribution(tontine, members, balance),
              icon: const Icon(Icons.card_giftcard),
              label: const Text('Distribution'),
            ),
          ),
      ],
    );
  }
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;

  _TabBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(covariant _TabBarDelegate oldDelegate) =>
      oldDelegate.tabBar != tabBar;
}

class _TontineHeaderCard extends StatelessWidget {
  final Tontine tontine;

  const _TontineHeaderCard({required this.tontine});

  @override
  Widget build(BuildContext context) {
    final active = tontine.status == TontineStatus.active;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: active
              ? [AppColors.primary, AppColors.primaryDark]
              : [const Color(0xFF5B6B62), const Color(0xFF3D4A43)],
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
              Expanded(
                child: Text(
                  tontine.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  TontineStatus.label(tontine.status),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          if (tontine.description != null) ...[
            const SizedBox(height: 4),
            Text(
              tontine.description!,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.82),
                fontSize: 13,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              _headerInfo(Icons.payments_outlined,
                  '${formatMoney(tontine.contributionAmount)} / échéance'),
              _headerInfo(Icons.repeat,
                  TontineFrequencies.label(tontine.frequency)),
              _headerInfo(Icons.calendar_today_outlined,
                  'Début ${formatDateIso(tontine.startDate)}'),
              if (tontine.endDate != null)
                _headerInfo(Icons.event_busy_outlined,
                    'Fin ${formatDateIso(tontine.endDate!)}'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerInfo(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white70, size: 15),
        const SizedBox(width: 5),
        Text(
          text,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.9),
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _TontineStatsGrid extends StatelessWidget {
  final TontineStats stats;

  const _TontineStatsGrid({required this.stats});

  @override
  Widget build(BuildContext context) {
    Widget item(String label, String value, Color color) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                    fontSize: 11.5, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        );
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 640 ? 5 : 2;
        final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            SizedBox(
              width: width,
              child: item('Collecté', formatMoney(stats.totalCollected),
                  AppColors.primary),
            ),
            SizedBox(
              width: width,
              child: item('Distribué', formatMoney(stats.totalDistributed),
                  AppColors.accent),
            ),
            SizedBox(
              width: width,
              child: item(
                'Solde',
                formatMoney(stats.balance),
                stats.balance < 0 ? AppColors.danger : AppColors.info,
              ),
            ),
            SizedBox(
              width: width,
              child: item('Cotisations attendues',
                  formatMoney(stats.expectedTotal), AppColors.textPrimary),
            ),
            SizedBox(
              width: width,
              child: item(
                'Retards (${stats.lateMembersCount})',
                formatMoney(stats.lateTotal),
                stats.lateTotal > 0 ? AppColors.danger : AppColors.success,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MemberDueCard extends StatelessWidget {
  final MemberDue due;

  const _MemberDueCard({required this.due});

  @override
  Widget build(BuildContext context) {
    final ratio = due.expected <= 0
        ? 1.0
        : (due.paid / due.expected).clamp(0.0, 1.0).toDouble();
    final late = due.isLate;
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  due.member.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              StatusBadge(
                label: late
                    ? 'Retard ${formatMoney(due.lateAmount)}'
                    : (due.paid > due.expected ? 'À jour (+)': 'À jour'),
                color: late ? AppColors.danger : AppColors.success,
                background: late ? AppColors.dangerSoft : AppColors.primaryLight,
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: AppColors.surfaceGrey,
              color: late ? AppColors.danger : AppColors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Versé : ${formatMoney(due.paid)}',
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                'Attendu : ${formatMoney(due.expected)} (${due.periodsDue} éch.)',
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Dialogues d'ajout
// ---------------------------------------------------------------------------

class _MemberDialog extends ConsumerStatefulWidget {
  final Tontine tontine;

  const _MemberDialog({required this.tontine});

  @override
  ConsumerState<_MemberDialog> createState() => _MemberDialogState();
}

class _MemberDialogState extends ConsumerState<_MemberDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(appServicesProvider).tontines.addMember(
            shopId: widget.tontine.shopId,
            tontineId: widget.tontine.id,
            name: _name.text,
            phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ajouter un membre'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Le nom du membre est obligatoire.'
                  : null,
              decoration: const InputDecoration(
                labelText: 'Nom du membre *',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Téléphone (facultatif)',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
            ),
            FormErrorText(_error),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Ajouter'),
        ),
      ],
    );
  }
}

class _ContributionDialog extends ConsumerStatefulWidget {
  final Tontine tontine;
  final List<TontineMember> members;

  const _ContributionDialog({required this.tontine, required this.members});

  @override
  ConsumerState<_ContributionDialog> createState() => _ContributionDialogState();
}

class _ContributionDialogState extends ConsumerState<_ContributionDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  final _note = TextEditingController();
  late String _memberId;
  DateTime _paidAt = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _memberId = widget.members.first.id;
    _amount = TextEditingController(
      text: '${widget.tontine.contributionAmount}',
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(appServicesProvider).tontines.addContribution(
            shopId: widget.tontine.shopId,
            tontineId: widget.tontine.id,
            memberId: _memberId,
            amount: int.tryParse(_amount.text.trim()) ?? 0,
            paidAt: _paidAt,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Enregistrer une cotisation'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _memberId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Membre',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                items: [
                  for (final member in widget.members)
                    DropdownMenuItem(value: member.id, child: Text(member.name)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _memberId = value);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amount,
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
                  labelText: 'Montant (FCFA) *',
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
              ),
              const SizedBox(height: 12),
              _DateTile(
                label: 'Date du versement',
                date: _paidAt,
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _paidAt,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                  );
                  if (picked != null) {
                    setState(() => _paidAt = DateTime(
                          picked.year,
                          picked.month,
                          picked.day,
                          DateTime.now().hour,
                          DateTime.now().minute,
                        ));
                  }
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Note (facultatif)',
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
              ),
              FormErrorText(_error),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _DistributionDialog extends ConsumerStatefulWidget {
  final Tontine tontine;
  final List<TontineMember> members;
  final int balance;

  const _DistributionDialog({
    required this.tontine,
    required this.members,
    required this.balance,
  });

  @override
  ConsumerState<_DistributionDialog> createState() =>
      _DistributionDialogState();
}

class _DistributionDialogState extends ConsumerState<_DistributionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late String _memberId;
  DateTime _distributedAt = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _memberId = widget.members.first.id;
    if (widget.balance > 0) _amount.text = '${widget.balance}';
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(appServicesProvider).tontines.addDistribution(
            shopId: widget.tontine.shopId,
            tontineId: widget.tontine.id,
            memberId: _memberId,
            amount: int.tryParse(_amount.text.trim()) ?? 0,
            distributedAt: _distributedAt,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Enregistrer une distribution'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Solde disponible de la tontine : ${formatMoney(widget.balance)}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _memberId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Membre bénéficiaire',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                items: [
                  for (final member in widget.members)
                    DropdownMenuItem(value: member.id, child: Text(member.name)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _memberId = value);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amount,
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
                  labelText: 'Montant distribué (FCFA) *',
                  prefixIcon: Icon(Icons.card_giftcard),
                ),
              ),
              const SizedBox(height: 12),
              _DateTile(
                label: 'Date de la distribution',
                date: _distributedAt,
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _distributedAt,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                  );
                  if (picked != null) {
                    setState(() => _distributedAt = DateTime(
                          picked.year,
                          picked.month,
                          picked.day,
                          DateTime.now().hour,
                          DateTime.now().minute,
                        ));
                  }
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Note (facultatif)',
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
              ),
              FormErrorText(_error),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_services.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../expenses/presentation/expense_forms.dart';
import '../../inventory/presentation/stock_action_dialog.dart';
import '../../sales/domain/entities.dart';
import '../domain/assistant_backend.dart';
import '../domain/quick_entry.dart';
import '../domain/quick_entry_resolver.dart';
import 'assistant_providers.dart';

/// Exemples affichés sous le champ de saisie.
const List<String> quickEntryExamples = [
  'J’ai payé 5 000 FCFA de carburant',
  'Awa a pris 3 savons à crédit, elle a donné 1 000',
  'Reçu 20 cartons de lait à 12 500 FCFA l’unité',
  '2 cafés et 1 sucre payés en mobile money',
];

/// Saisie intelligente : Gemma 4 E2B (local, hors ligne) transforme une phrase
/// en formulaire prérempli que l'utilisateur vérifie avant d'enregistrer.
class QuickEntryPage extends ConsumerStatefulWidget {
  const QuickEntryPage({super.key});

  @override
  ConsumerState<QuickEntryPage> createState() => _QuickEntryPageState();
}

class _QuickEntryPageState extends ConsumerState<QuickEntryPage> {
  final _controller = TextEditingController();

  bool _checking = true;
  bool _supported = true;
  bool _installed = false;

  bool _downloading = false;
  int _progress = 0;
  String? _downloadError;

  bool _interpreting = false;
  String? _analysisError;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final backend = ref.read(assistantBackendProvider);
    if (!backend.isDeviceSupported) {
      if (!mounted) return;
      setState(() {
        _supported = false;
        _installed = false;
        _checking = false;
      });
      return;
    }
    if (mounted) {
      setState(() {
        _checking = true;
        _downloadError = null;
      });
    }
    try {
      final installed = await backend.isModelInstalled();
      if (!mounted) return;
      setState(() {
        _supported = true;
        _installed = installed;
        _checking = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _supported = true;
        _installed = false;
        _checking = false;
        _downloadError = failureMessage(error);
      });
    }
  }

  Future<void> _download() async {
    if (_downloading) return;
    final backend = ref.read(assistantBackendProvider);
    setState(() {
      _downloading = true;
      _progress = 0;
      _downloadError = null;
    });
    try {
      await backend.downloadModel(
        onProgress: (percent) {
          if (!mounted) return;
          setState(() {
            final next = percent.clamp(0, 100);
            if (next >= _progress) _progress = next;
          });
        },
      );
      final installed = await backend.isModelInstalled();
      ref.invalidate(assistantAvailabilityProvider);
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _installed = installed;
        _progress = installed ? 100 : 0;
      });
      if (installed) {
        showSuccess(context, 'Modèle ${AssistantModelInfo.displayName} prêt.');
      }
    } on AssistantCancelled {
      ref.invalidate(assistantAvailabilityProvider);
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _progress = 0;
      });
    } catch (error) {
      ref.invalidate(assistantAvailabilityProvider);
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _progress = 0;
        _downloadError = failureMessage(error);
      });
    }
  }

  void _cancelDownload() {
    ref.read(assistantBackendProvider).cancelDownload();
  }

  Future<void> _openModelManager() async {
    final delete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Modèle local'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.auto_awesome, color: AppColors.primary),
              title: const Text(
                AssistantModelInfo.displayName,
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Installé sur cet appareil • ${AssistantModelInfo.sizeLabel}',
                style: TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Le modèle fonctionne uniquement sur ce téléphone, sans Internet. '
              'Le supprimer libère environ ${AssistantModelInfo.sizeLabel} ; '
              'vos ventes, produits et clients ne sont pas concernés.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Fermer'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Supprimer le modèle'),
          ),
        ],
      ),
    );
    if (delete != true || !mounted) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Supprimer le modèle ?',
      message:
          'La saisie intelligente ne sera plus disponible tant que vous ne '
          'l’aurez pas retéléchargé (${AssistantModelInfo.sizeLabel}). '
          'Vos données (ventes, stock, clients…) ne sont pas concernées.',
      confirmLabel: 'Supprimer',
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(assistantBackendProvider).deleteModel();
      ref.invalidate(assistantAvailabilityProvider);
      if (!mounted) return;
      setState(() {
        _installed = false;
        _progress = 0;
        _analysisError = null;
      });
      showSuccess(context, 'Modèle supprimé.');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _analyse() async {
    final sentence = _controller.text.trim();
    if (sentence.isEmpty) {
      setState(() {
        _analysisError =
            'Écrivez une phrase décrivant l’opération (ex. : « Dépense 5 000 FCFA de carburant »).';
      });
      return;
    }
    if (sentence.length > 280) {
      setState(() {
        _analysisError =
            'La phrase est trop longue. Utilisez une seule phrase courte.';
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _interpreting = true;
      _analysisError = null;
    });
    QuickEntryDraft draft;
    try {
      draft = await ref.read(assistantBackendProvider).interpret(sentence);
    } on QuickEntryException catch (error) {
      if (mounted) {
        setState(() {
          _interpreting = false;
          _analysisError = error.message;
        });
      }
      return;
    } catch (error) {
      if (mounted) {
        setState(() {
          _interpreting = false;
          _analysisError = failureMessage(error);
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => _interpreting = false);
    await _applyDraft(draft);
  }

  Future<void> _applyDraft(QuickEntryDraft draft) async {
    final shopId = ref.read(activeShopIdProvider);
    if (shopId == null) {
      setState(() => _analysisError = 'Aucune boutique active.');
      return;
    }
    final services = ref.read(appServicesProvider);

    switch (draft.intent) {
      case QuickEntryIntent.unknown:
        setState(() {
          _analysisError =
              'Je n’ai pas compris d’opération de gestion dans cette phrase. '
              'Reformulez-la, par exemple : « J’ai payé 5 000 FCFA de carburant ».';
        });
        return;

      case QuickEntryIntent.expense:
        final categories = await services.expenses.getCategories(shopId);
        final resolution =
            resolveQuickEntry(draft: draft, categories: categories);
        if (!mounted) return;
        final saved = await showExpenseFormDialog(
          context,
          ref,
          shopId: shopId,
          categories: categories,
          initialLabel: draft.label,
          initialAmount: draft.amount,
          initialCategoryId: resolution.expenseCategory?.id,
          initialMethod: draft.paymentMethod,
          aiPrefilled: true,
        );
        if (saved && mounted) _leaveAfterSave();
        return;

      case QuickEntryIntent.income:
        final saved = await showIncomeFormDialog(
          context,
          ref,
          shopId: shopId,
          initialSource: draft.label,
          initialCategory: draft.category,
          initialAmount: draft.amount,
          initialMethod: draft.paymentMethod,
          initialNote: draft.note,
          aiPrefilled: true,
        );
        if (saved && mounted) _leaveAfterSave();
        return;

      case QuickEntryIntent.stockIn:
        final products = await services.products.getProducts(shopId);
        final resolution = resolveQuickEntry(draft: draft, products: products);
        if (!mounted) return;
        final product = resolution.product;
        if (product == null) {
          final name = draft.productName ?? draft.label ?? '';
          setState(() {
            _analysisError =
                'Produit « $name » introuvable dans le catalogue. '
                'Ajoutez-le dans Produits, puis réessayez.';
          });
          return;
        }
        final note = _stockInNote(draft);
        final saved = await showStockActionDialog(
          context,
          ref,
          shopId: shopId,
          product: product,
          initialType: StockMovementTypes.entry,
          initialQuantity: draft.quantity,
          initialNote: note,
          aiPrefilled: true,
        );
        if (saved && mounted) {
          showSuccess(context, 'Mouvement de stock enregistré.');
          _leaveAfterSave();
        }
        return;

      case QuickEntryIntent.sale:
        await _applySaleDraft(draft, shopId, services);
        return;
    }
  }

  String? _stockInNote(QuickEntryDraft draft) {
    final parts = <String>[];
    if (draft.unitCost != null) {
      parts.add('Coût unitaire indiqué : ${formatMoney(draft.unitCost!)}');
    }
    if (draft.note != null) parts.add(draft.note!);
    return parts.isEmpty ? null : parts.join(' — ');
  }

  Future<void> _applySaleDraft(
    QuickEntryDraft draft,
    String shopId,
    AppServices services,
  ) async {
    final products = await services.products.getProducts(shopId);
    final customers = await services.customers.getCustomers(shopId);
    final resolution = resolveQuickEntry(
      draft: draft,
      products: products,
      customers: customers,
    );
    if (!mounted) return;

    if (resolution.saleLines.isEmpty) {
      final names = draft.items.map((i) => i.productName).join(', ');
      setState(() {
        _analysisError =
            'Aucun produit reconnu dans le catalogue ($names). '
            'Ajoutez les produits ou vérifiez leurs noms, puis réessayez.';
      });
      return;
    }

    final existingCart = ref.read(cartProvider);
    if (existingCart.lines.isNotEmpty) {
      final replace = await showConfirmDialog(
        context,
        title: 'Remplacer le panier ?',
        message:
            'Le panier en cours contient ${existingCart.itemCount} article(s). '
            'Il sera remplacé par la vente préparée (${resolution.saleLines.length} ligne(s)).',
        confirmLabel: 'Remplacer',
        destructive: false,
      );
      if (!replace || !mounted) return;
    }

    final cartLines = [
      for (final line in resolution.saleLines)
        CartLine(
          productId: line.product.id,
          productName: line.product.name,
          unitPrice: line.unitPrice,
          purchasePrice: line.product.purchasePrice,
          quantity: line.quantity,
          availableStock: line.product.stockQty,
        ),
    ];
    final total = resolution.saleTotal;
    final paid = draft.amountPaid;
    final isCredit = draft.isCredit || (paid != null && paid < total);

    int? tenderedCash;
    int? tenderedMobile;
    if (paid != null && paid > 0) {
      if (draft.paymentMethod == PaymentMethods.mobileMoney) {
        tenderedMobile = paid;
      } else {
        tenderedCash = paid;
      }
    } else if (!isCredit && draft.paymentMethod == PaymentMethods.cash) {
      tenderedCash = total;
    } else if (!isCredit && draft.paymentMethod == PaymentMethods.mobileMoney) {
      tenderedMobile = total;
    }

    final warnings = <String>[];
    if (resolution.missingProducts.isNotEmpty) {
      warnings.add(
        'Produit(s) ignoré(s) car introuvable(s) : ${resolution.missingProducts.join(', ')}.',
      );
    }
    final customerName = draft.customerName;
    if (customerName != null && resolution.customer == null) {
      warnings.add(
        'Client « $customerName » introuvable : sélectionnez-le dans le panier.',
      );
    } else if (isCredit && resolution.customer == null) {
      warnings.add('Vente à crédit : sélectionnez un client dans le panier.');
    }
    if (warnings.isNotEmpty) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Vérifiez avant d’encaisser'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final warning in warnings)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline,
                          size: 18, color: AppColors.warning),
                      const SizedBox(width: 8),
                      Expanded(child: Text(warning)),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              const Text(
                'Le panier sera prérempli avec les éléments reconnus ; vous '
                'pourrez le corriger dans la caisse.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Ouvrir la caisse'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }

    ref.read(cartProvider.notifier).prefillFromAssistant(
          lines: cartLines,
          customerId: resolution.customer?.id,
          note: draft.note,
          tenderedCash: tenderedCash,
          tenderedMobile: tenderedMobile,
        );
    context.go('/pos');
  }

  void _leaveAfterSave() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop(true);
    } else {
      _controller.clear();
      setState(() => _analysisError = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Saisie rapide'),
        actions: [
          if (!_checking && _supported && _installed)
            IconButton(
              tooltip: 'Gérer le modèle local',
              onPressed: _openModelManager,
              icon: const Icon(Icons.settings_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: _checking
            ? const LoadingView(label: 'Vérification du modèle local…')
            : !_supported
                ? _buildUnsupportedView()
                : !_installed
                    ? _buildDownloadView()
                    : _buildInputView(),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Appareil non compatible
  // -------------------------------------------------------------------------

  Widget _buildUnsupportedView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
      children: [
        Center(
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: AppColors.accentSoft,
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Icon(Icons.auto_awesome_outlined,
                size: 36, color: AppColors.accent),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Saisie intelligente indisponible',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text(
          'L’IA locale fonctionne entièrement sur le téléphone et nécessite :',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        const AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RequirementRow(
                icon: Icons.phone_android_outlined,
                text: 'Un téléphone Android 11 ou plus récent',
              ),
              SizedBox(height: 10),
              _RequirementRow(
                icon: Icons.memory,
                text: 'Un processeur arm64 (téléphones Android récents)',
              ),
              SizedBox(height: 10),
              _RequirementRow(
                icon: Icons.sd_storage_outlined,
                text: 'Environ 3 Go d’espace libre et 8 Go de RAM conseillés',
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Cet appareil (émulateur ou architecture non arm64) ne peut pas exécuter '
          'Gemma 4 E2B. Toutes les autres fonctions de l’application restent '
          'disponibles : vous pouvez saisir vos opérations avec les formulaires habituels.',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/dashboard');
            }
          },
          icon: const Icon(Icons.arrow_back),
          label: const Text('Retour'),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Téléchargement du modèle
  // -------------------------------------------------------------------------

  Widget _buildDownloadView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Container(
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
              const Icon(Icons.auto_awesome, color: AppColors.accent, size: 28),
              const SizedBox(height: 10),
              const Text(
                'Écrivez une phrase, l’application remplit le formulaire',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Ex. : « Awa a pris 3 savons à crédit, elle a donné 1 000 ». '
                'Tout se passe sur votre téléphone, sans Internet.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.memory, color: AppColors.primary),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Modèle ${AssistantModelInfo.displayName}',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                        ),
                        Text(
                          'Téléchargement unique • ${AssistantModelInfo.sizeLabel}',
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const _RequirementRow(
                icon: Icons.wifi,
                text: 'Wi-Fi fortement conseillé (2,6 Go)',
              ),
              const SizedBox(height: 8),
              const _RequirementRow(
                icon: Icons.lock_outline,
                text: 'Fonctionne ensuite hors ligne, aucune donnée envoyée',
              ),
              const SizedBox(height: 8),
              const _RequirementRow(
                icon: Icons.sd_storage_outlined,
                text: 'Environ 3 Go d’espace libre nécessaires',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_downloading) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Téléchargement du modèle… $_progress %',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: _progress / 100,
                    minHeight: 8,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Gardez l’application ouverte pendant le téléchargement. '
                  'En cas de coupure, vous pourrez relancer le téléchargement.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _cancelDownload,
                  icon: const Icon(Icons.close),
                  label: const Text('Annuler le téléchargement'),
                ),
              ],
            ),
          ),
        ] else ...[
          if (_downloadError != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.dangerSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline,
                      color: AppColors.danger, size: 19),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _downloadError!,
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.danger),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            onPressed: _download,
            icon: const Icon(Icons.download_outlined),
            label: const Text(
              'Télécharger le modèle (${AssistantModelInfo.sizeLabel})',
            ),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/dashboard');
              }
            },
            child: const Text('Plus tard'),
          ),
        ],
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Saisie
  // -------------------------------------------------------------------------

  Widget _buildInputView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.offline_bolt_outlined,
                      size: 15, color: AppColors.primary),
                  SizedBox(width: 6),
                  Text(
                    '${AssistantModelInfo.displayName} • hors ligne',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Que voulez-vous enregistrer ?',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 6),
        const Text(
          'Décrivez l’opération en une phrase. Le formulaire correspondant '
          's’ouvrira prérempli : vous pourrez le corriger avant d’enregistrer.',
          style: TextStyle(color: AppColors.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _controller,
          enabled: !_interpreting,
          minLines: 2,
          maxLines: 4,
          maxLength: 280,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (_) {
            if (!_interpreting) _analyse();
          },
          decoration: const InputDecoration(
            hintText:
                'Ex. : J’ai payé 5 000 FCFA de carburant\nou : Awa a pris 3 savons à crédit, elle a donné 1 000',
            hintMaxLines: 2,
            prefixIcon: Icon(Icons.edit_note_outlined),
          ),
        ),
        const SizedBox(height: 6),
        FilledButton.icon(
          onPressed: _interpreting ? null : _analyse,
          icon: _interpreting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.auto_awesome),
          label: Text(_interpreting ? 'Analyse locale…' : 'Analyser la phrase'),
        ),
        if (_interpreting) ...[
          const SizedBox(height: 10),
          const Text(
            'Le modèle se charge sur le téléphone, cela peut prendre quelques secondes.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
        if (_analysisError != null) ...[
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
                const Icon(Icons.error_outline,
                    color: AppColors.danger, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _analysisError!,
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.danger, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        const Text(
          'Exemples',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final example in quickEntryExamples)
              ActionChip(
                avatar: const Icon(Icons.lightbulb_outline,
                    size: 16, color: AppColors.accent),
                label: Text(
                  example,
                  style: const TextStyle(fontSize: 12),
                ),
                onPressed: _interpreting
                    ? null
                    : () {
                        _controller.text = example;
                        _controller.selection = TextSelection.collapsed(
                          offset: example.length,
                        );
                        setState(() => _analysisError = null);
                      },
              ),
          ],
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.privacy_tip_outlined,
                  size: 18, color: AppColors.primary),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'L’analyse se fait entièrement sur votre téléphone. '
                  'Le modèle peut se tromper : vérifiez toujours le formulaire '
                  'avant d’enregistrer.',
                  style: TextStyle(
                      fontSize: 12, color: AppColors.textSecondary, height: 1.35),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RequirementRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _RequirementRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 13, height: 1.35),
          ),
        ),
      ],
    );
  }
}

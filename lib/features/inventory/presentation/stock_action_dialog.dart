import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../products/domain/entities.dart';

/// Dialogue de mouvement de stock (entrée, sortie, ajustement), réutilisé par
/// l'écran Stock et par la saisie intelligente (entrée préremplie).
///
/// Retourne `true` si le mouvement a été enregistré.
Future<bool> showStockActionDialog(
  BuildContext context,
  WidgetRef ref, {
  required String shopId,
  required Product product,
  String initialType = StockMovementTypes.entry,
  int? initialQuantity,
  String? initialNote,
  bool aiPrefilled = false,
}) async {
  final applied = await showDialog<bool>(
    context: context,
    builder: (_) => _StockActionDialog(
      shopId: shopId,
      product: product,
      initialType: initialType,
      initialQuantity: initialQuantity,
      initialNote: initialNote,
      aiPrefilled: aiPrefilled,
    ),
  );
  return applied == true;
}

class _StockActionDialog extends ConsumerStatefulWidget {
  final String shopId;
  final Product product;
  final String initialType;
  final int? initialQuantity;
  final String? initialNote;
  final bool aiPrefilled;

  const _StockActionDialog({
    required this.shopId,
    required this.product,
    required this.initialType,
    required this.initialQuantity,
    required this.initialNote,
    required this.aiPrefilled,
  });

  @override
  ConsumerState<_StockActionDialog> createState() => _StockActionDialogState();
}

class _StockActionDialogState extends ConsumerState<_StockActionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController();
  final _note = TextEditingController();
  String _type = StockMovementTypes.entry;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    if (widget.initialQuantity != null && widget.initialQuantity! > 0) {
      _quantity.text = '${widget.initialQuantity}';
    }
    _note.text = widget.initialNote ?? '';
  }

  @override
  void dispose() {
    _quantity.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final quantity = int.tryParse(_quantity.text.trim());
    if (quantity == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final services = ref.read(appServicesProvider);
    final shopId = widget.shopId;
    try {
      switch (_type) {
        case StockMovementTypes.entry:
          await services.inventory.recordEntry(
            shopId: shopId,
            productId: widget.product.id,
            quantity: quantity,
            note: _note.text,
          );
          break;
        case StockMovementTypes.exit:
          await services.inventory.recordExit(
            shopId: shopId,
            productId: widget.product.id,
            quantity: quantity,
            note: _note.text,
          );
          break;
        default:
          await services.inventory.adjustStock(
            shopId: shopId,
            productId: widget.product.id,
            newQuantity: quantity,
            note: _note.text,
          );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final isAdjustment = _type == StockMovementTypes.adjustment;
    return AlertDialog(
      title: Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.aiPrefilled)
                const AiPrefillBanner(
                  text:
                      'Prérempli par la saisie intelligente — vérifiez avant de valider.',
                ),
              Text(
                'Stock actuel : ${product.stockQty} • Prix d’achat ${formatMoney(product.purchasePrice)}',
                style: const TextStyle(
                    fontSize: 12.5, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Entrée'),
                    selected: _type == StockMovementTypes.entry,
                    showCheckmark: false,
                    onSelected: (_) {
                      setState(() {
                        _type = StockMovementTypes.entry;
                        _quantity.clear();
                      });
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Sortie'),
                    selected: _type == StockMovementTypes.exit,
                    showCheckmark: false,
                    onSelected: (_) {
                      setState(() {
                        _type = StockMovementTypes.exit;
                        _quantity.clear();
                      });
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Ajustement'),
                    selected: isAdjustment,
                    showCheckmark: false,
                    onSelected: (_) {
                      setState(() {
                        _type = StockMovementTypes.adjustment;
                        _quantity.clear();
                      });
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _quantity,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (value) {
                  final parsed = int.tryParse((value ?? '').trim());
                  if (parsed == null) {
                    return isAdjustment
                        ? 'Saisissez la quantité réelle constatée.'
                        : 'Saisissez une quantité.';
                  }
                  if (!isAdjustment && parsed <= 0) {
                    return 'La quantité doit être supérieure à 0.';
                  }
                  return null;
                },
                decoration: InputDecoration(
                  labelText: isAdjustment
                      ? 'Nouvelle quantité réelle en stock'
                      : 'Quantité',
                  prefixIcon: Icon(
                    isAdjustment ? Icons.fact_check_outlined : Icons.numbers,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Note (facultatif)',
                  hintText: isAdjustment
                      ? 'Ex. : inventaire de fin de mois'
                      : (_type == StockMovementTypes.entry
                          ? 'Ex. : réapprovisionnement fournisseur'
                          : 'Ex. : casse, produit périmé'),
                  prefixIcon: const Icon(Icons.notes_outlined),
                ),
              ),
              if (isAdjustment) ...[
                const SizedBox(height: 10),
                Text(
                  'L’ajustement enregistre la différence entre le stock actuel '
                  '(${product.stockQty}) et la quantité réelle constatée.',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                FormErrorText(_error),
              ],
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
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.2, color: Colors.white),
                )
              : const Text('Valider'),
        ),
      ],
    );
  }
}

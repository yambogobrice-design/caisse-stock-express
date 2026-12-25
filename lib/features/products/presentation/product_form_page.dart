import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/providers.dart';
import '../../../core/services/id_generator.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../domain/entities.dart';

class ProductFormPage extends ConsumerStatefulWidget {
  final String? productId;

  const ProductFormPage({super.key, this.productId});

  @override
  ConsumerState<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends ConsumerState<ProductFormPage> {
  static const _noCategory = '__none__';

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _reference = TextEditingController();
  final _description = TextEditingController();
  final _purchasePrice = TextEditingController();
  final _salePrice = TextEditingController();
  final _alertThreshold = TextEditingController(text: '5');
  final _initialStock = TextEditingController(text: '0');

  Product? _existing;
  String? _categoryId;
  String? _imagePath;
  bool _loading = false;
  bool _saving = false;
  bool _pickingImage = false;
  String? _loadError;

  bool get _isEdit => widget.productId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) {
      _load();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _reference.dispose();
    _description.dispose();
    _purchasePrice.dispose();
    _salePrice.dispose();
    _alertThreshold.dispose();
    _initialStock.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final product = await ref
          .read(appServicesProvider)
          .products
          .getProduct(widget.productId!);
      if (product == null) {
        throw StateError('Produit introuvable.');
      }
      if (!mounted) return;
      setState(() {
        _existing = product;
        _name.text = product.name;
        _reference.text = product.reference ?? '';
        _description.text = product.description ?? '';
        _purchasePrice.text = product.purchasePrice.toString();
        _salePrice.text = product.salePrice.toString();
        _alertThreshold.text = product.alertThreshold.toString();
        _categoryId = product.categoryId;
        _imagePath = product.imagePath;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Impossible de charger ce produit.';
        _loading = false;
      });
    }
  }

  Future<void> _pickImage() async {
    if (_pickingImage) return;
    setState(() => _pickingImage = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 82,
      );
      if (picked == null) return;
      final docs = await getApplicationDocumentsDirectory();
      final directory = Directory(p.join(docs.path, 'product_images'));
      if (!await directory.exists()) await directory.create(recursive: true);
      final extension = p.extension(picked.path).toLowerCase();
      final target = p.join(
        directory.path,
        '${IdGenerator.newId()}${extension.isEmpty ? '.jpg' : extension}',
      );
      final saved = await File(picked.path).copy(target);
      if (mounted) setState(() => _imagePath = saved.path);
    } catch (_) {
      if (mounted) {
        showError(
          context,
          StateError(
            'Impossible de sélectionner cette image. Vérifiez les autorisations de l’appareil.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _pickingImage = false);
    }
  }

  String? _validateAmount(String? value, {String field = 'Le prix'}) {
    final parsed = int.tryParse((value ?? '').trim());
    if (parsed == null || parsed < 0) return '$field est invalide.';
    return null;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final services = ref.read(appServicesProvider);
    try {
      final purchase = int.tryParse(_purchasePrice.text.trim()) ?? 0;
      final sale = int.tryParse(_salePrice.text.trim()) ?? 0;
      final threshold = int.tryParse(_alertThreshold.text.trim()) ?? 0;
      final category = _categoryId;
      if (_existing == null) {
        final shopId = ref.read(activeShopIdProvider);
        if (shopId == null) {
          throw StateError('Aucune boutique active.');
        }
        await services.products.createProduct(
          shopId: shopId,
          categoryId: category,
          name: _name.text,
          reference: _reference.text,
          description: _description.text,
          imagePath: _imagePath,
          purchasePrice: purchase,
          salePrice: sale,
          initialStock: int.tryParse(_initialStock.text.trim()) ?? 0,
          alertThreshold: threshold,
        );
      } else {
        await services.products.updateProduct(
          product: _existing!,
          categoryId: category,
          name: _name.text,
          reference: _reference.text,
          description: _description.text,
          imagePath: _imagePath,
          purchasePrice: purchase,
          salePrice: sale,
          alertThreshold: threshold,
        );
      }
      if (!mounted) return;
      showSuccess(
        context,
        _existing == null ? 'Produit ajouté au catalogue.' : 'Produit mis à jour.',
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
    final shopId = ref.watch(activeShopIdProvider);
    final categoriesAsync = shopId == null
        ? const AsyncValue<List<Category>>.data([])
        : ref.watch(categoriesStreamProvider(shopId));
    final categories = categoriesAsync.value ?? const <Category>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Modifier le produit' : 'Nouveau produit'),
      ),
      body: _loading
          ? const LoadingView()
          : _loadError != null
              ? ErrorView(message: _loadError!, onRetry: _load)
              : SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Form(
                        key: _formKey,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                          children: [
                            _buildImagePicker(),
                            const SizedBox(height: 18),
                            const _FieldLabel('Informations générales'),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _name,
                              textCapitalization: TextCapitalization.sentences,
                              textInputAction: TextInputAction.next,
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Le nom du produit est obligatoire.'
                                  : null,
                              decoration: const InputDecoration(
                                labelText: 'Nom du produit *',
                                prefixIcon: Icon(Icons.label_outline),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _reference,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Référence ou code-barres',
                                prefixIcon: Icon(Icons.qr_code_2),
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
                            DropdownButtonFormField<String>(
                              initialValue: (_categoryId != null &&
                                      categories.any((c) => c.id == _categoryId))
                                  ? _categoryId!
                                  : _noCategory,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Catégorie',
                                prefixIcon: Icon(Icons.category_outlined),
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: _noCategory,
                                  child: Text('Sans catégorie'),
                                ),
                                for (final category in categories)
                                  DropdownMenuItem(
                                    value: category.id,
                                    child: Text(category.name),
                                  ),
                              ],
                              onChanged: (value) => setState(() {
                                _categoryId =
                                    (value == null || value == _noCategory)
                                        ? null
                                        : value;
                              }),
                            ),
                            const SizedBox(height: 20),
                            const _FieldLabel('Prix et marge (FCFA)'),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _purchasePrice,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                    onChanged: (_) => setState(() {}),
                                    validator: (v) =>
                                        _validateAmount(v, field: 'Le prix d’achat'),
                                    decoration: const InputDecoration(
                                      labelText: 'Prix d’achat *',
                                      prefixIcon: Icon(Icons.shopping_cart_outlined),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _salePrice,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                    onChanged: (_) => setState(() {}),
                                    validator: (v) =>
                                        _validateAmount(v, field: 'Le prix de vente'),
                                    decoration: const InputDecoration(
                                      labelText: 'Prix de vente *',
                                      prefixIcon: Icon(Icons.sell_outlined),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            _MarginPreview(
                              purchasePrice:
                                  int.tryParse(_purchasePrice.text) ?? 0,
                              salePrice: int.tryParse(_salePrice.text) ?? 0,
                            ),
                            const SizedBox(height: 20),
                            const _FieldLabel('Stock'),
                            const SizedBox(height: 8),
                            if (!_isEdit) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _initialStock,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                      ],
                                      validator: (v) {
                                        final parsed = int.tryParse((v ?? '').trim());
                                        if (parsed == null || parsed < 0) {
                                          return 'Quantité invalide.';
                                        }
                                        return null;
                                      },
                                      decoration: const InputDecoration(
                                        labelText: 'Stock initial',
                                        prefixIcon: Icon(Icons.add_box_outlined),
                                        helperText:
                                            'Un mouvement d’entrée sera créé',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _alertThreshold,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                      ],
                                      validator: (v) {
                                        final parsed = int.tryParse((v ?? '').trim());
                                        if (parsed == null || parsed < 0) {
                                          return 'Seuil invalide.';
                                        }
                                        return null;
                                      },
                                      decoration: const InputDecoration(
                                        labelText: 'Seuil d’alerte',
                                        prefixIcon: Icon(Icons.warning_amber_rounded),
                                        helperText: 'Alerte de stock faible',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ] else ...[
                              if (_existing != null)
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryLight,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.inventory_2_outlined,
                                          color: AppColors.primary),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'Stock actuel : ${_existing!.stockQty}. '
                                          'Le stock ne se modifie pas ici : utilisez les entrées, sorties ou ajustements de stock.',
                                          style: const TextStyle(fontSize: 12.5),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _alertThreshold,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                validator: (v) {
                                  final parsed = int.tryParse((v ?? '').trim());
                                  if (parsed == null || parsed < 0) {
                                    return 'Seuil invalide.';
                                  }
                                  return null;
                                },
                                decoration: const InputDecoration(
                                  labelText: 'Seuil d’alerte',
                                  prefixIcon: Icon(Icons.warning_amber_rounded),
                                  helperText:
                                      'Alerte lorsque le stock atteint ce niveau',
                                ),
                              ),
                            ],
                            const SizedBox(height: 24),
                            FilledButton.icon(
                              onPressed: _saving ? null : _save,
                              icon: _saving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.check),
                              label: Text(
                                _isEdit
                                    ? 'Enregistrer les modifications'
                                    : 'Ajouter le produit',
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

  Widget _buildImagePicker() {
    final path = _imagePath;
    final hasImage = path != null && path.isNotEmpty;
    return Center(
      child: Column(
        children: [
          GestureDetector(
            onTap: _pickImage,
            child: Container(
              width: 112,
              height: 112,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: _pickingImage
                  ? const Center(child: CircularProgressIndicator())
                  : hasImage
                      ? Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.file(
                              File(path),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.image_outlined,
                                size: 36,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            Positioned(
                              right: 6,
                              bottom: 6,
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: const BoxDecoration(
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.edit,
                                    color: Colors.white, size: 14),
                              ),
                            ),
                          ],
                        )
                      : const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_a_photo_outlined,
                                color: AppColors.primary, size: 30),
                            SizedBox(height: 6),
                            Text(
                              'Ajouter une photo',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
            ),
          ),
          if (hasImage)
            TextButton(
              onPressed: () => setState(() => _imagePath = null),
              child: const Text('Retirer la photo'),
            ),
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;

  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.onSurface,
        fontSize: 13.5,
      ),
    );
  }
}

class _MarginPreview extends StatelessWidget {
  final int purchasePrice;
  final int salePrice;

  const _MarginPreview({required this.purchasePrice, required this.salePrice});

  @override
  Widget build(BuildContext context) {
    final margin = salePrice - purchasePrice;
    final percent = purchasePrice > 0 ? margin / purchasePrice * 100 : null;
    final positive = margin >= 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: positive ? AppColors.primaryLight : AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            positive ? Icons.trending_up : Icons.trending_down,
            size: 18,
            color: positive ? AppColors.primary : AppColors.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Marge unitaire : ${formatMoney(margin)}'
              '${percent == null ? '' : ' (${percent.toStringAsFixed(1)} %)'}',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: positive ? AppColors.primary : AppColors.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

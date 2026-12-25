import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../domain/entities.dart';

// ---------------------------------------------------------------------------
// Première boutique (onboarding)
// ---------------------------------------------------------------------------

class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _signOut() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Se déconnecter ?',
      message: 'Vous pourrez vous reconnecter pour créer votre boutique.',
      confirmLabel: 'Se déconnecter',
    );
    if (!confirmed) return;
    await ref.read(appServicesProvider).auth.signOut();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final user = ref.read(sessionProvider).user;
    if (user == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(activeShopProvider.notifier).createShop(
            ownerId: user.id,
            name: _name.text,
            address: _address.text.trim().isEmpty ? null : _address.text.trim(),
            phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
          );
      if (mounted) context.go('/dashboard');
    } catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).user;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.storefront,
                          color: Colors.white, size: 25),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Caisse & Stock Express',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _signOut,
                      child: const Text('Déconnexion'),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Text(
                  user == null || user.fullName.trim().isEmpty
                      ? 'Bienvenue !'
                      : 'Bienvenue, ${user.fullName.trim().split(' ').first} !',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Créez votre première boutique pour commencer à encaisser, gérer votre stock et suivre votre activité.',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 22),
                AppCard(
                  padding: const EdgeInsets.all(18),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _name,
                          autofocus: true,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.next,
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Le nom de la boutique est obligatoire.'
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Nom de la boutique *',
                            hintText: 'Ex. : Boutique Chez Awa',
                            prefixIcon: Icon(Icons.store_mall_directory_outlined),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _address,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Adresse / quartier (facultatif)',
                            prefixIcon: Icon(Icons.location_on_outlined),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _saving ? null : _submit(),
                          decoration: const InputDecoration(
                            labelText: 'Téléphone de la boutique (facultatif)',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                        ),
                        FormErrorText(_error),
                        const SizedBox(height: 18),
                        FilledButton.icon(
                          onPressed: _saving ? null : _submit,
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.arrow_forward),
                          label: const Text('Créer ma boutique et commencer'),
                        ),
                        const SizedBox(height: 12),
                        const Row(
                          children: [
                            Icon(Icons.offline_bolt_outlined,
                                size: 16, color: AppColors.success),
                            SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Vos données sont enregistrées immédiatement sur votre appareil, même sans connexion.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Dialogues boutique
// ---------------------------------------------------------------------------

Future<bool> showShopFormDialog(
  BuildContext context,
  WidgetRef ref, {
  Shop? shop,
  String? ownerId,
  bool createAsActive = true,
}) async {
  final formKey = GlobalKey<FormState>();
  final nameController = TextEditingController(text: shop?.name ?? '');
  final addressController = TextEditingController(text: shop?.address ?? '');
  final phoneController = TextEditingController(text: shop?.phone ?? '');
  var allowNegativeStock = shop?.allowNegativeStock ?? false;
  final submitted = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(shop == null ? 'Nouvelle boutique' : 'Modifier la boutique'),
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
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Le nom de la boutique est obligatoire.'
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Nom de la boutique *',
                    prefixIcon: Icon(Icons.storefront_outlined),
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
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Téléphone',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Autoriser la vente en stock négatif',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Permet de vendre un produit dont la quantité en stock est épuisée (le stock deviendra négatif et devra être régularisé).',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  value: allowNegativeStock,
                  onChanged: (value) =>
                      setDialogState(() => allowNegativeStock = value),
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
            child: Text(shop == null ? 'Créer' : 'Enregistrer'),
          ),
        ],
      ),
    ),
  );
  try {
    if (submitted == true) {
      final address = addressController.text.trim();
      final phone = phoneController.text.trim();
      if (shop == null) {
        if (ownerId == null) {
          throw const ValidationFailure('Utilisateur introuvable.');
        }
        if (createAsActive) {
          await ref.read(activeShopProvider.notifier).createShop(
                ownerId: ownerId,
                name: nameController.text,
                address: address.isEmpty ? null : address,
                phone: phone.isEmpty ? null : phone,
              );
        } else {
          await ref.read(appServicesProvider).shops.createShop(
                ownerId: ownerId,
                name: nameController.text,
                address: address.isEmpty ? null : address,
                phone: phone.isEmpty ? null : phone,
              );
        }
        if (context.mounted) showSuccess(context, 'Boutique créée.');
      } else {
        await ref.read(activeShopProvider.notifier).updateShop(
              shop: shop,
              name: nameController.text,
              address: address.isEmpty ? null : address,
              phone: phone.isEmpty ? null : phone,
              allowNegativeStock: allowNegativeStock,
            );
        if (context.mounted) showSuccess(context, 'Boutique mise à jour.');
      }
      return true;
    }
  } catch (error) {
    if (context.mounted) showError(context, error);
  } finally {
    nameController.dispose();
    addressController.dispose();
    phoneController.dispose();
  }
  return false;
}

// ---------------------------------------------------------------------------
// Mes boutiques
// ---------------------------------------------------------------------------

class ShopsPage extends ConsumerWidget {
  const ShopsPage({super.key});

  Future<void> _selectShop(
    BuildContext context,
    WidgetRef ref,
    Shop shop,
  ) async {
    try {
      await ref.read(activeShopProvider.notifier).selectShop(shop);
      if (context.mounted) {
        showSuccess(context, 'Boutique active : ${shop.name}');
      }
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    final shopsAsync = ref.watch(shopsProvider);
    final activeShop = ref.watch(activeShopProvider).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Mes boutiques')),
      floatingActionButton: user == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showShopFormDialog(context, ref, ownerId: user.id),
              icon: const Icon(Icons.add),
              label: const Text('Boutique'),
            ),
      body: shopsAsync.when(
        loading: () => const LoadingView(),
        error: (_, _) =>
            const ErrorView(message: 'Impossible de charger les boutiques.'),
        data: (shops) {
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(shopsProvider),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                ContentConstraint(
                  maxWidth: 760,
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Vous pouvez gérer plusieurs boutiques sur le même compte. Chaque boutique possède ses propres produits, ventes, stocks, clients et tontines.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (final shop in shops) ...[
                        _ShopCard(
                          shop: shop,
                          active: shop.id == activeShop?.id,
                          onSelect: () => _selectShop(context, ref, shop),
                          onEdit: () =>
                              showShopFormDialog(context, ref, shop: shop),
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

class _ShopCard extends StatelessWidget {
  final Shop shop;
  final bool active;
  final VoidCallback onSelect;
  final VoidCallback onEdit;

  const _ShopCard({
    required this.shop,
    required this.active,
    required this.onSelect,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: active ? AppColors.primary : AppColors.surfaceGrey,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.storefront_outlined,
                  color: active ? Colors.white : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            shop.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (active) ...[
                          const SizedBox(width: 8),
                          const StatusBadge(label: 'Active'),
                        ],
                      ],
                    ),
                    if (shop.address != null)
                      Text(
                        shop.address!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    if (shop.phone != null)
                      Text(
                        shop.phone!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    Text(
                      'Créée le ${formatDateIso(shop.createdAt)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Modifier',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                shop.allowNegativeStock
                    ? Icons.warning_amber_rounded
                    : Icons.verified_outlined,
                size: 15,
                color: shop.allowNegativeStock
                    ? AppColors.warning
                    : AppColors.success,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  shop.allowNegativeStock
                      ? 'Vente en stock négatif autorisée'
                      : 'Stock négatif bloqué à la vente',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              if (!active)
                FilledButton.tonalIcon(
                  onPressed: onSelect,
                  icon: const Icon(Icons.check_circle_outline, size: 17),
                  label: const Text('Activer'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Profil
// ---------------------------------------------------------------------------

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _fullName;
  late final TextEditingController _phone;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = ref.read(sessionProvider).user;
    _fullName = TextEditingController(text: user?.fullName ?? '');
    _phone = TextEditingController(text: user?.phone ?? '');
  }

  @override
  void dispose() {
    _fullName.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final user = ref.read(sessionProvider).user;
    if (user == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final phone = _phone.text.trim();
      final name = _fullName.text.trim();
      await ref.read(appServicesProvider).auth.updateProfile(
            userId: user.id,
            fullName: name,
            phone: phone.isEmpty ? null : phone,
          );
      ref.read(sessionProvider.notifier).updateUser(
            user.copyWith(fullName: name, phone: phone.isEmpty ? null : phone),
          );
      if (mounted) showSuccess(context, 'Profil mis à jour.');
    } catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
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
    final user = ref.watch(sessionProvider).user;
    final services = ref.read(appServicesProvider);
    final localMode = services.auth.mode == AuthMode.local;
    return Scaffold(
      appBar: AppBar(title: const Text('Mon profil')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          ContentConstraint(
            maxWidth: 640,
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: AppColors.primary,
                        child: Text(
                          (user?.fullName.trim().isNotEmpty ?? false)
                              ? user!.fullName.trim()[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            color: Colors.white,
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
                              user?.fullName ?? 'Utilisateur',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                              ),
                            ),
                            Text(
                              user?.email ?? '',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            StatusBadge(
                              label: localMode
                                  ? 'Compte local (cet appareil)'
                                  : 'Compte Supabase (cloud)',
                              color: localMode
                                  ? AppColors.info
                                  : AppColors.primary,
                              background: localMode
                                  ? const Color(0xFFDBEAFE)
                                  : AppColors.primaryLight,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                AppCard(
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          initialValue: user?.email ?? '',
                          readOnly: true,
                          enabled: false,
                          decoration: const InputDecoration(
                            labelText: 'Adresse e-mail',
                            prefixIcon: Icon(Icons.mail_outline),
                            helperText: 'L’adresse e-mail ne peut pas être modifiée ici.',
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _fullName,
                          textCapitalization: TextCapitalization.words,
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Le nom complet est obligatoire.'
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Nom complet *',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Téléphone',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                        ),
                        FormErrorText(_error),
                        const SizedBox(height: 18),
                        FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('Enregistrer le profil'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                  ),
                  onPressed: _signOut,
                  icon: const Icon(Icons.logout),
                  label: const Text('Se déconnecter'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

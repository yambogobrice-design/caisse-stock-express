import 'package:caisse_stock_express/app.dart';
import 'package:caisse_stock_express/core/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Finder _textField(String label) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == label,
    );

Future<void> _pumpApp(WidgetTester tester, TestEnv env) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appServicesProvider.overrideWithValue(env.services)],
      child: const CaisseStockExpressApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text, {bool last = false}) async {
  final finder = last ? find.text(text).last : find.text(text).first;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _registerCleanup(WidgetTester tester, TestEnv env) {
  addTearDown(() async {
    // Démonter l'arbre pour libérer les écouteurs Drift avant de fermer les
    // services de synchronisation. La base en mémoire est libérée avec le
    // processus de test (db.close() attend les flux dans la zone fake async).
    await tester.pumpWidget(const SizedBox.shrink());
    // Laisse Drift nettoyer ses flux (minuterie zéro) après le démontage.
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 1));
    await env.services.sync.dispose();
    await env.services.enqueuer.dispose();
  });
}

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final finder = _textField(label);
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.enterText(finder.first, value);
  await tester.pump();
}

void main() {
  testWidgets('parcours complet : inscription, onboarding, tableau de bord et navigation',
      (tester) async {
    final env = await createTestEnv();
    _registerCleanup(tester, env);
    await _pumpApp(tester, env);

    // Sans session : l'écran de connexion est affiché.
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.text('Se connecter'), findsOneWidget);
    expect(find.textContaining('Mode local :'), findsOneWidget);

    // Aller vers l'inscription.
    await _tapText(tester, 'Créer un compte');
    expect(find.text('Créer un compte'), findsWidgets);

    await _enter(tester, 'Nom complet', 'Awa Traoré');
    await _enter(tester, 'Adresse e-mail', 'awa@example.com');
    await _enter(tester, 'Téléphone (facultatif)', '+226 70 00 00 00');
    await _enter(tester, 'Mot de passe', 'secret123');
    await _enter(tester, 'Confirmer le mot de passe', 'secret123');
    await _tapText(tester, 'Créer mon compte');

    // Connectée sans boutique : onboarding obligatoire.
    expect(find.text('Créer ma boutique et commencer'), findsOneWidget);
    expect(find.textContaining('Bienvenue'), findsOneWidget);

    await _enter(tester, 'Nom de la boutique *', 'Boutique Awa');
    await _tapText(tester, 'Créer ma boutique et commencer');

    // Tableau de bord réel avec la boutique active.
    expect(find.text('Tableau de bord'), findsOneWidget);
    expect(find.text('Boutique Awa'), findsWidgets);
    expect(find.text("Chiffre d'affaires"), findsOneWidget);
    expect(find.text('Bénéfice net'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(
      find.descendant(of: find.byType(NavigationBar), matching: find.text('Produits')),
      findsOneWidget,
    );

    // Navigation onglet Produits.
    await tester.tap(
      find.descendant(of: find.byType(NavigationBar), matching: find.text('Produits')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Produits'), findsWidgets);
    expect(find.text('Aucun produit'), findsOneWidget);

    // Navigation onglet Caisse (POS).
    await tester.tap(
      find.descendant(of: find.byType(NavigationBar), matching: find.text('Caisse')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aucun produit à vendre'), findsOneWidget);

    // Navigation onglet Menu puis ouverture des Tontines.
    await tester.tap(
      find.descendant(of: find.byType(NavigationBar), matching: find.text('Menu')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ventes'), findsOneWidget);
    expect(find.text('Tontines'), findsOneWidget);

    await _tapText(tester, 'Tontines');
    expect(find.text('Aucune tontine'), findsOneWidget);

    // Retour à l'accueil via le menu puis Pages Rapports.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _tapText(tester, 'Rapports');
    expect(find.text('Rapports'), findsWidgets);
    expect(find.text('Aucune boutique active'), findsNothing);
  });

  testWidgets('création d’un produit via le formulaire puis affichage dans la liste',
      (tester) async {
    final env = await createTestEnv();
    _registerCleanup(tester, env);
    final seeded = await seedAccountAndShop(env.services, shopName: 'Boutique Test');
    await _pumpApp(tester, env);

    expect(find.text('Tableau de bord'), findsOneWidget);

    await tester.tap(
      find.descendant(of: find.byType(NavigationBar), matching: find.text('Produits')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Produit'));
    await tester.pumpAndSettle();
    expect(find.text('Nouveau produit'), findsOneWidget);

    await _enter(tester, 'Nom du produit *', 'Savon parfumé');
    await _enter(tester, 'Référence ou code-barres', 'SAV-001');
    await _enter(tester, 'Prix d’achat *', '600');
    await _enter(tester, 'Prix de vente *', '1000');
    await _enter(tester, 'Stock initial', '10');

    final form = find.byType(Form);
    await tester.dragUntilVisible(
      find.text('Ajouter le produit'),
      form,
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter le produit'));
    await tester.pumpAndSettle();

    // Retour à la liste avec le produit créé et son stock initial (10 par défaut).
    expect(find.text('Savon parfumé'), findsOneWidget);
    expect(find.textContaining('Stock : 10'), findsOneWidget);

    final products = await env.services.products.getProducts(seeded.shop.id);
    expect(products, hasLength(1));
    expect(products.single.name, 'Savon parfumé');
    expect(products.single.purchasePrice, 600);
    expect(products.single.salePrice, 1000);
    expect(products.single.reference, 'SAV-001');
    expect(products.single.stockQty, 10);
  });

  testWidgets('vente comptant depuis la caisse : panier, encaissement et stock',
      (tester) async {
    final env = await createTestEnv();
    _registerCleanup(tester, env);
    final seeded = await seedAccountAndShop(env.services, shopName: 'Boutique Test');
    final product = await env.services.products.createProduct(
      shopId: seeded.shop.id,
      name: 'Café moulu',
      purchasePrice: 500,
      salePrice: 800,
      initialStock: 5,
      alertThreshold: 2,
    );
    await _pumpApp(tester, env);

    await tester.tap(
      find.descendant(of: find.byType(NavigationBar), matching: find.text('Caisse')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Café moulu'), findsOneWidget);

    // Deux ajouts au panier depuis la grille produits.
    await tester.tap(find.text('Café moulu'));
    await tester.pump();
    await tester.tap(find.text('Café moulu'));
    await tester.pumpAndSettle();
    expect(find.text('×2'), findsOneWidget);
    expect(find.text('1 600 FCFA'), findsWidgets);

    // Ouverture du panier (feuille modale) puis encaissement en espèces.
    await tester.tap(find.text('Encaisser'));
    await tester.pumpAndSettle();
    expect(find.text('Total à payer'), findsOneWidget);
    await tester.tap(find.text('Compléter en espèces'));
    await tester.pumpAndSettle();
    expect(_textField('Espèces reçues'), findsOneWidget);

    final scrollable = find.byType(SingleChildScrollView).last;
    await tester.dragUntilVisible(
      find.textContaining('Valider •'),
      scrollable,
      const Offset(0, -250),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Valider •'));
    await tester.pumpAndSettle();

    // Confirmation réelle de la vente.
    expect(find.text('Vente enregistrée'), findsOneWidget);
    expect(find.textContaining('Reçu V-'), findsOneWidget);
    expect(find.text('1 600 FCFA'), findsWidgets);

    final sales = await env.services.sales.watchSales(seeded.shop.id).first;
    expect(sales, hasLength(1));
    expect(sales.single.total, 1600);
    expect(sales.single.amountPaid, 1600);
    expect(sales.single.paymentMethod, 'cash');
    final updated = (await env.services.products.getProduct(product.id))!;
    expect(updated.stockQty, 3);

    // Fermeture du dialogue : le panier est vidé.
    await _tapText(tester, 'Nouvelle vente');
    expect(find.text('Vente enregistrée'), findsNothing);
    expect(find.text('Panier vide'), findsOneWidget);
  });

  testWidgets('déconnexion depuis les paramètres ramène à la connexion',
      (tester) async {
    final env = await createTestEnv();
    _registerCleanup(tester, env);
    await seedAccountAndShop(env.services, shopName: 'Boutique Test');
    await _pumpApp(tester, env);

    await tester.tap(
      find.descendant(of: find.byType(NavigationBar), matching: find.text('Menu')),
    );
    await tester.pumpAndSettle();
    await _tapText(tester, 'Paramètres');
    expect(find.text('Paramètres'), findsWidgets);

    await tester.dragUntilVisible(
      find.text('Se déconnecter'),
      find.byType(Scrollable).first,
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    await _tapText(tester, 'Se déconnecter');
    // Confirmation de déconnexion.
    expect(find.text('Se déconnecter ?'), findsOneWidget);
    await _tapText(tester, 'Se déconnecter', last: true);
    await tester.pumpAndSettle();

    expect(find.text('Connexion'), findsOneWidget);
    expect(await env.services.auth.currentUser(), isNull);
  });
}

import 'package:caisse_stock_express/app.dart';
import 'package:caisse_stock_express/core/app_services.dart';
import 'package:caisse_stock_express/core/database/app_database.dart';
import 'package:caisse_stock_express/core/network/connectivity_service.dart';
import 'package:caisse_stock_express/core/providers.dart';
import 'package:caisse_stock_express/core/services/key_value_store.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// Test d'intégration exécuté sur un appareil ou un émulateur Android :
///   flutter test integration_test/app_test.dart
///
/// Il démarre l'application complète en mode local avec une base SQLite en
/// mémoire (aucune donnée réelle n'est modifiée) et déroule le parcours clé :
/// inscription -> création de la boutique -> création d'un produit ->
/// vente comptant depuis la caisse.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Finder textField(String label) => find.byWidgetPredicate(
        (widget) => widget is TextField && widget.decoration?.labelText == label,
      );

  /// Fait défiler la liste de formulaires si le widget n'est pas encore
  /// construit (ListView paresseux sur petit écran), puis le rend visible.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      final lists = find.byType(ListView);
      if (lists.evaluate().isNotEmpty) {
        await tester.scrollUntilVisible(
          finder,
          200,
          scrollable: find
              .descendant(of: lists.first, matching: find.byType(Scrollable))
              .first,
        );
        await tester.pumpAndSettle();
      }
    }
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final finder = find.text(text);
    await reveal(tester, finder);
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester, String label, String value) async {
    final finder = textField(label);
    await reveal(tester, finder);
    await tester.enterText(finder.first, value);
    await tester.pump();
  }

  testWidgets('parcours réel : inscription, boutique, produit et vente',
      (tester) async {
    final services = await AppServices.create(
      database: AppDatabase.forTesting(NativeDatabase.memory()),
      keyValueStore: MemoryKeyValueStore(),
      connectivity: FixedConnectivityService(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appServicesProvider.overrideWithValue(services)],
        child: const CaisseStockExpressApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Inscription locale.
    expect(find.text('Connexion'), findsOneWidget);
    await tapText(tester, 'Créer un compte');
    await enter(tester, 'Nom complet', 'Awa Traoré');
    await enter(tester, 'Adresse e-mail', 'awa.integration@example.com');
    await enter(tester, 'Mot de passe', 'secret123');
    await enter(tester, 'Confirmer le mot de passe', 'secret123');
    await tapText(tester, 'Créer mon compte');

    // 2. Création de la boutique (onboarding).
    expect(find.text('Créer ma boutique et commencer'), findsOneWidget);
    await enter(tester, 'Nom de la boutique *', 'Boutique Intégration');
    await tapText(tester, 'Créer ma boutique et commencer');
    expect(find.text('Tableau de bord'), findsOneWidget);

    // 3. Création d'un produit via le formulaire.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Produits'),
      ),
    );
    await tester.pumpAndSettle();
    await tapText(tester, 'Produit');
    expect(find.text('Nouveau produit'), findsOneWidget);
    await enter(tester, 'Nom du produit *', 'Café moulu');
    await enter(tester, 'Prix d’achat *', '500');
    await enter(tester, 'Prix de vente *', '800');
    await enter(tester, 'Stock initial', '5');
    await tapText(tester, 'Ajouter le produit');
    expect(find.text('Café moulu'), findsOneWidget);

    // Le message de confirmation (« Produit ajouté ») reste quelques secondes
    // en bas de l'écran et masquerait la barre de panier : on le ferme.
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
        .clearSnackBars();
    await tester.pumpAndSettle();

    // 4. Vente comptant depuis la caisse.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Caisse'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Café moulu'));
    await tester.pump();
    await tester.tap(find.text('Café moulu'));
    await tester.pumpAndSettle();
    expect(find.text('×2'), findsOneWidget);

    await tester.tap(find.text('Encaisser'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compléter en espèces'));
    await tester.pumpAndSettle();
    final sheetScroll = find.byType(SingleChildScrollView).last;
    await tester.dragUntilVisible(
      find.textContaining('Valider •'),
      sheetScroll,
      const Offset(0, -250),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Valider •'));
    await tester.pumpAndSettle();

    expect(find.text('Vente enregistrée'), findsOneWidget);
    expect(find.textContaining('Reçu V-'), findsOneWidget);

    // 5. Vérification dans la base locale : une vente, stock décrémenté.
    final user = await services.auth.currentUser();
    expect(user, isNotNull);
    final shops = await services.shops.getShops(user!.id);
    expect(shops, hasLength(1));
    final sales = await services.sales.watchSales(shops.single.id).first;
    expect(sales, hasLength(1));
    expect(sales.single.total, 1600);
    expect(sales.single.amountPaid, 1600);
    final products = await services.products.getProducts(shops.single.id);
    expect(products, hasLength(1));
    expect(products.single.stockQty, 3);

    // Démontage propre avant la fermeture des services.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await services.dispose();
  });
}

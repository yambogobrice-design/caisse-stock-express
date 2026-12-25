import 'package:caisse_stock_express/app.dart';
import 'package:caisse_stock_express/core/constants/app_constants.dart';
import 'package:caisse_stock_express/core/providers.dart';
import 'package:caisse_stock_express/features/assistant/domain/quick_entry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Finder _textField(String label) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == label,
    );

String? _fieldText(WidgetTester tester, String label) {
  final finder = _textField(label);
  expect(finder, findsWidgets, reason: 'Champ « $label » introuvable');
  return tester.widget<TextField>(finder.first).controller?.text;
}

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

void _registerCleanup(WidgetTester tester, TestEnv env) {
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 1));
    await env.services.sync.dispose();
    await env.services.enqueuer.dispose();
  });
}

Future<void> _openAssistant(WidgetTester tester) async {
  final banner = find.text('Saisie rapide').first;
  await tester.ensureVisible(banner);
  await tester.pumpAndSettle();
  await tester.tap(banner);
  await tester.pumpAndSettle();
}

Future<void> _analyse(WidgetTester tester, String sentence) async {
  await tester.enterText(find.byType(TextField).first, sentence);
  await tester.pump();
  await tester.tap(find.text('Analyser la phrase'));
  await tester.pumpAndSettle();
}

ProviderContainer _containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(
      tester.element(find.byType(CaisseStockExpressApp)),
    );

void main() {
  testWidgets('appareil non compatible : la saisie rapide explique pourquoi',
      (tester) async {
    final fake = FakeAssistantBackend(isDeviceSupported: false);
    final env = await createTestEnv(assistant: fake);
    _registerCleanup(tester, env);
    await seedAccountAndShop(env.services, shopName: 'Boutique IA');
    await _pumpApp(tester, env);

    await _openAssistant(tester);
    expect(find.text('Saisie intelligente indisponible'), findsOneWidget);
    expect(find.textContaining('Android 11'), findsWidgets);
    expect(find.textContaining('Télécharger le modèle'), findsNothing);

    final back = find.text('Retour');
    await tester.ensureVisible(back);
    await tester.pumpAndSettle();
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.text('Tableau de bord'), findsOneWidget);
  });

  testWidgets('téléchargement du modèle avec progression puis suppression',
      (tester) async {
    final fake = FakeAssistantBackend(installed: false)..prepareDownloadGate();
    final env = await createTestEnv(assistant: fake);
    _registerCleanup(tester, env);
    await seedAccountAndShop(env.services, shopName: 'Boutique IA');
    await _pumpApp(tester, env);

    await _openAssistant(tester);
    final downloadButton = find.textContaining('Télécharger le modèle');
    expect(downloadButton, findsOneWidget);
    await tester.ensureVisible(downloadButton);
    await tester.pumpAndSettle();
    await tester.tap(downloadButton);
    await tester.pump();

    expect(fake.downloadCalls, 1);
    expect(find.textContaining('Téléchargement du modèle…'), findsOneWidget);
    expect(find.textContaining('5 %'), findsOneWidget);

    fake.emitProgress(42);
    await tester.pump();
    expect(find.textContaining('42 %'), findsOneWidget);

    fake.completeDownload();
    await tester.pumpAndSettle();
    expect(fake.installed, isTrue);
    expect(find.text('Analyser la phrase'), findsOneWidget);

    // Gestion du modèle : suppression avec confirmation.
    await tester.tap(find.byTooltip('Gérer le modèle local'));
    await tester.pumpAndSettle();
    expect(find.text('Modèle local'), findsOneWidget);
    await tester.tap(find.text('Supprimer le modèle'));
    await tester.pumpAndSettle();
    expect(find.text('Supprimer le modèle ?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
    await tester.pumpAndSettle();

    expect(fake.deleteCalls, 1);
    expect(fake.installed, isFalse);
    expect(find.textContaining('Télécharger le modèle'), findsOneWidget);
  });

  testWidgets('dépense : la phrase préremplit le formulaire puis enregistre',
      (tester) async {
    final fake = FakeAssistantBackend(
      installed: true,
      interpreter: (_) => const QuickEntryDraft(
        intent: QuickEntryIntent.expense,
        label: 'Carburant',
        amount: 5000,
        category: 'Transport',
        paymentMethod: 'cash',
        confidence: 0.95,
      ),
    );
    final env = await createTestEnv(assistant: fake);
    _registerCleanup(tester, env);
    final seeded = await seedAccountAndShop(env.services, shopName: 'Boutique IA');
    await _pumpApp(tester, env);

    await _openAssistant(tester);
    await _analyse(tester, 'J’ai payé 5 000 FCFA de carburant');

    expect(find.text('Nouvelle dépense'), findsOneWidget);
    expect(
      find.textContaining('Prérempli par la saisie intelligente'),
      findsOneWidget,
    );
    expect(_fieldText(tester, 'Libellé de la dépense'), 'Carburant');
    expect(_fieldText(tester, 'Montant (FCFA)'), '5000');
    expect(find.text('Transport'), findsWidgets);

    await tester.tap(find.widgetWithText(FilledButton, 'Enregistrer'));
    await tester.pumpAndSettle();

    // Retour automatique au tableau de bord après enregistrement.
    expect(find.text('Tableau de bord'), findsOneWidget);

    final expenseRows = await env.db.select(env.db.expenses).get();
    expect(expenseRows, hasLength(1));
    final expense = expenseRows.single;
    expect(expense.label, 'Carburant');
    expect(expense.amount, 5000);
    expect(expense.method, PaymentMethods.cash);
    final categories = await env.services.expenses.getCategories(seeded.shop.id);
    final transport = categories.firstWhere((c) => c.name == 'Transport');
    expect(expense.categoryId, transport.id);
  });

  testWidgets('recette : préremplissage du formulaire puis enregistrement',
      (tester) async {
    final fake = FakeAssistantBackend(
      installed: true,
      interpreter: (_) => const QuickEntryDraft(
        intent: QuickEntryIntent.income,
        label: 'Apport personnel',
        amount: 10000,
        category: 'Apport',
        paymentMethod: 'mobile_money',
        confidence: 0.9,
      ),
    );
    final env = await createTestEnv(assistant: fake);
    _registerCleanup(tester, env);
    await seedAccountAndShop(env.services, shopName: 'Boutique IA');
    await _pumpApp(tester, env);

    await _openAssistant(tester);
    await _analyse(tester, 'J’ai reçu 10 000 FCFA d’apport par mobile money');

    expect(find.text('Nouvelle recette diverse'), findsOneWidget);
    expect(_fieldText(tester, 'Source de la recette'), 'Apport personnel');
    expect(_fieldText(tester, 'Montant (FCFA)'), '10000');
    expect(_fieldText(tester, 'Catégorie (facultatif)'), 'Apport');

    await tester.tap(find.widgetWithText(FilledButton, 'Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Tableau de bord'), findsOneWidget);

    final incomeRows = await env.db.select(env.db.incomeTransactions).get();
    expect(incomeRows, hasLength(1));
    expect(incomeRows.single.source, 'Apport personnel');
    expect(incomeRows.single.amount, 10000);
    expect(incomeRows.single.category, 'Apport');
    expect(incomeRows.single.method, PaymentMethods.mobileMoney);
  });

  testWidgets('vente à crédit : panier et acompte préremplis, vente validée',
      (tester) async {
    final fake = FakeAssistantBackend(
      installed: true,
      interpreter: (_) => const QuickEntryDraft(
        intent: QuickEntryIntent.sale,
        customerName: 'Awa',
        items: [QuickEntryItem(productName: 'savons', quantity: 3)],
        amountPaid: 1000,
        isCredit: true,
        paymentMethod: 'cash',
        confidence: 0.92,
      ),
    );
    final env = await createTestEnv(assistant: fake);
    _registerCleanup(tester, env);
    final seeded = await seedAccountAndShop(env.services, shopName: 'Boutique IA');
    final savon = await env.services.products.createProduct(
      shopId: seeded.shop.id,
      name: 'Savon parfumé',
      purchasePrice: 600,
      salePrice: 1000,
      initialStock: 20,
      alertThreshold: 3,
    );
    final awa = await env.services.customers.createCustomer(
      shopId: seeded.shop.id,
      name: 'Awa Traoré',
    );
    await _pumpApp(tester, env);

    await _openAssistant(tester);
    await _analyse(tester, 'Awa a pris 3 savons à crédit, elle a donné 1 000');

    // La caisse s'ouvre avec le panier prérempli.
    expect(find.text('Prérempli • 1 article(s)'), findsOneWidget);
    final container = _containerOf(tester);
    final cart = container.read(cartProvider);
    expect(cart.prefilledByAssistant, isTrue);
    expect(cart.lines, hasLength(1));
    expect(cart.lines.single.productName, 'Savon parfumé');
    expect(cart.lines.single.quantity, 3);
    expect(cart.total, 3000);
    expect(cart.customerId, awa.id);
    expect(cart.tenderedCash, 1000);
    expect(cart.tenderedMobile, isNull);

    // Ouverture du panier : acompte et client repris dans le formulaire.
    await tester.tap(find.text('Encaisser'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Panier prérempli par la saisie intelligente'),
      findsOneWidget,
    );
    expect(_fieldText(tester, 'Espèces reçues'), '1000');
    expect(find.text('Reste à crédit'), findsOneWidget);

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

    final saleRows = await env.db.select(env.db.sales).get();
    expect(saleRows, hasLength(1));
    expect(saleRows.single.total, 3000);
    expect(saleRows.single.amountPaid, 1000);
    expect(saleRows.single.customerId, awa.id);
    final debtRows = await env.db.select(env.db.debts).get();
    expect(debtRows, hasLength(1));
    // La dette correspond au crédit accordé : 3 000 - 1 000 = 2 000 FCFA.
    expect(debtRows.single.principal, 2000);
    expect(debtRows.single.remaining, 2000);
    expect(debtRows.single.customerId, awa.id);
    expect(debtRows.single.status, 'open');
    final updated = (await env.services.products.getProduct(savon.id))!;
    expect(updated.stockQty, 17);
  });

  testWidgets('entrée de stock : produit et quantité préremplis puis validés',
      (tester) async {
    final fake = FakeAssistantBackend(
      installed: true,
      interpreter: (_) => const QuickEntryDraft(
        intent: QuickEntryIntent.stockIn,
        productName: 'lait',
        quantity: 20,
        unitCost: 12500,
        confidence: 0.9,
      ),
    );
    final env = await createTestEnv(assistant: fake);
    _registerCleanup(tester, env);
    final seeded = await seedAccountAndShop(env.services, shopName: 'Boutique IA');
    final lait = await env.services.products.createProduct(
      shopId: seeded.shop.id,
      name: 'Lait en poudre',
      purchasePrice: 10000,
      salePrice: 12000,
      initialStock: 5,
      alertThreshold: 2,
    );
    await _pumpApp(tester, env);

    await _openAssistant(tester);
    await _analyse(tester, 'Reçu 20 cartons de lait à 12 500 FCFA l’unité');

    expect(find.text('Lait en poudre'), findsWidgets);
    expect(_fieldText(tester, 'Quantité'), '20');
    expect(
      _fieldText(tester, 'Note (facultatif)'),
      contains('Coût unitaire indiqué : 12 500 FCFA'),
    );
    expect(
      find.textContaining('Prérempli par la saisie intelligente'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Valider'));
    await tester.pumpAndSettle();

    expect(find.text('Tableau de bord'), findsOneWidget);
    final updated = (await env.services.products.getProduct(lait.id))!;
    expect(updated.stockQty, 25);
    final movements = await env.db.select(env.db.stockMovements).get();
    final entry = movements.where(
      (m) =>
          m.productId == lait.id &&
          m.type == StockMovementTypes.entry &&
          m.quantityChange == 20,
    );
    expect(entry, hasLength(1));
  });

  testWidgets('phrase incomprise : message clair, aucun formulaire ouvert',
      (tester) async {
    final fake = FakeAssistantBackend(installed: true);
    final env = await createTestEnv(assistant: fake);
    _registerCleanup(tester, env);
    await seedAccountAndShop(env.services, shopName: 'Boutique IA');
    await _pumpApp(tester, env);

    await _openAssistant(tester);
    await _analyse(tester, 'Il fait très beau aujourd’hui');

    expect(find.byType(AlertDialog), findsNothing);
    expect(
      find.textContaining('Je n’ai pas compris d’opération'),
      findsOneWidget,
    );
    expect(find.text('Analyser la phrase'), findsOneWidget);
  });

  testWidgets('vente avec client inconnu : avertissement avant la caisse',
      (tester) async {
    final fake = FakeAssistantBackend(
      installed: true,
      interpreter: (_) => const QuickEntryDraft(
        intent: QuickEntryIntent.sale,
        customerName: 'Client Inconnu',
        items: [QuickEntryItem(productName: 'café', quantity: 2)],
        isCredit: true,
      ),
    );
    final env = await createTestEnv(assistant: fake);
    _registerCleanup(tester, env);
    final seeded = await seedAccountAndShop(env.services, shopName: 'Boutique IA');
    await env.services.products.createProduct(
      shopId: seeded.shop.id,
      name: 'Café moulu',
      purchasePrice: 500,
      salePrice: 800,
      initialStock: 10,
      alertThreshold: 2,
    );
    await _pumpApp(tester, env);

    await _openAssistant(tester);
    await _analyse(tester, 'Client Inconnu a pris 2 cafés à crédit');

    expect(find.text('Vérifiez avant d’encaisser'), findsOneWidget);
    expect(
      find.textContaining('Client « Client Inconnu » introuvable'),
      findsOneWidget,
    );

    // Annuler laisse l'utilisateur sur la saisie sans toucher au panier.
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('Analyser la phrase'), findsOneWidget);
    final container = _containerOf(tester);
    expect(container.read(cartProvider).lines, isEmpty);

    // Relancer puis ouvrir la caisse : le panier est prérempli sans client.
    await tester.tap(find.text('Analyser la phrase'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ouvrir la caisse'));
    await tester.pumpAndSettle();
    final cart = container.read(cartProvider);
    expect(cart.lines, hasLength(1));
    expect(cart.lines.single.productName, 'Café moulu');
    expect(cart.customerId, isNull);
    expect(cart.total, 1600);
  });
}

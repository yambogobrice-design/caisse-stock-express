import 'dart:convert';

import 'package:caisse_stock_express/features/assistant/data/quick_entry_parser.dart';
import 'package:caisse_stock_express/features/assistant/data/quick_entry_prompt.dart';
import 'package:caisse_stock_express/features/assistant/domain/quick_entry.dart';
import 'package:caisse_stock_express/features/assistant/domain/quick_entry_matcher.dart';
import 'package:caisse_stock_express/features/assistant/domain/quick_entry_resolver.dart';
import 'package:caisse_stock_express/features/customers/domain/entities.dart';
import 'package:caisse_stock_express/features/expenses/domain/entities.dart';
import 'package:caisse_stock_express/features/products/domain/entities.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart' show ResponseFormat;
import 'package:flutter_test/flutter_test.dart';

const _stamp = '2026-01-01T00:00:00.000Z';

Map<String, Object?> _raw({
  String intent = 'inconnu',
  String label = '',
  Object? amount = 0,
  String category = '',
  String paymentMethod = '',
  String productName = '',
  Object? quantity = 0,
  Object? unitCost = 0,
  String customerName = '',
  List<Map<String, Object?>> items = const [],
  Object? amountPaid = 0,
  Object? isCredit = false,
  String note = '',
  Object? confidence = 0.9,
}) =>
    {
      'intent': intent,
      'label': label,
      'amount': amount,
      'category': category,
      'payment_method': paymentMethod,
      'product_name': productName,
      'quantity': quantity,
      'unit_cost': unitCost,
      'customer_name': customerName,
      'items': items,
      'amount_paid': amountPaid,
      'is_credit': isCredit,
      'note': note,
      'confidence': confidence,
    };

Product _product(
  String id,
  String name, {
  int salePrice = 1000,
  int purchasePrice = 600,
  int stockQty = 10,
}) =>
    Product(
      id: id,
      shopId: 'shop1',
      name: name,
      purchasePrice: purchasePrice,
      salePrice: salePrice,
      stockQty: stockQty,
      alertThreshold: 2,
      archived: false,
      createdAt: _stamp,
      updatedAt: _stamp,
    );

Customer _customer(String id, String name) => Customer(
      id: id,
      shopId: 'shop1',
      name: name,
      createdAt: _stamp,
      updatedAt: _stamp,
    );

ExpenseCategory _category(String id, String name) => ExpenseCategory(
      id: id,
      shopId: 'shop1',
      name: name,
      createdAt: _stamp,
      updatedAt: _stamp,
    );

void main() {
  group('Schéma et prompt Gemma', () {
    test('le schéma JSON est valide dans le dialecte flutter_edge_ai', () {
      expect(
        () => ResponseFormat.jsonSchema(quickEntryJsonSchema,
            name: 'quick_entry'),
        returnsNormally,
      );
    });

    test('le schéma impose toutes les clés et aucune clé supplémentaire', () {
      expect(quickEntryJsonSchema['additionalProperties'], isFalse);
      final required = quickEntryJsonSchema['required'] as List<Object?>;
      final properties =
          (quickEntryJsonSchema['properties'] as Map).keys.toSet();
      expect(required.toSet(), properties);
    });

    test('le prompt couvre les quatre intentions et des exemples', () {
      for (final intent in ['depense', 'recette', 'entree_stock', 'vente']) {
        expect(quickEntrySystemPrompt, contains('"$intent"'));
      }
      expect(quickEntrySystemPrompt, contains('J\'ai payé 5 000 FCFA de carburant'));
      expect(quickEntrySystemPrompt, contains('à crédit'));
    });
  });

  group('QuickEntryParser', () {
    test('dépense : libellé, montant, catégorie et moyen de paiement', () {
      final draft = parseQuickEntryJson(jsonEncode(_raw(
        intent: 'depense',
        label: 'Carburant',
        amount: 5000,
        category: 'Transport',
        paymentMethod: 'cash',
        confidence: 0.95,
      )));
      expect(draft.intent, QuickEntryIntent.expense);
      expect(draft.label, 'Carburant');
      expect(draft.amount, 5000);
      expect(draft.category, 'Transport');
      expect(draft.paymentMethod, 'cash');
      expect(draft.confidence, closeTo(0.95, 0.0001));
    });

    test('vente à crédit avec client, lignes et acompte', () {
      final draft = parseQuickEntryJson(jsonEncode(_raw(
        intent: 'vente',
        customerName: 'Awa',
        items: [
          {'product_name': 'savons', 'quantity': 3, 'unit_price': 0},
        ],
        amountPaid: 1000,
        isCredit: true,
        confidence: 0.92,
      )));
      expect(draft.intent, QuickEntryIntent.sale);
      expect(draft.customerName, 'Awa');
      expect(draft.items, hasLength(1));
      expect(draft.items.single.productName, 'savons');
      expect(draft.items.single.quantity, 3);
      expect(draft.items.single.unitPrice, isNull);
      expect(draft.amountPaid, 1000);
      expect(draft.isCredit, isTrue);
    });

    test('tolère un JSON entouré de texte ou de balises Markdown', () {
      final raw = 'Voici le résultat :\n```json\n${jsonEncode(_raw(
        intent: 'recette',
        label: 'Apport personnel',
        amount: 10000,
        paymentMethod: 'mobile_money',
      ))}\n```\nMerci.';
      final draft = parseQuickEntryJson(raw);
      expect(draft.intent, QuickEntryIntent.income);
      expect(draft.label, 'Apport personnel');
      expect(draft.amount, 10000);
      expect(draft.paymentMethod, 'mobile_money');
    });

    test('convertit les montants textuels et les alias de moyens de paiement', () {
      final draft = parseQuickEntryJson(jsonEncode(_raw(
        intent: 'expense',
        label: 'Électricité',
        amount: '6 500 FCFA',
        paymentMethod: 'Orange Money',
        confidence: '0,88',
      )));
      expect(draft.intent, QuickEntryIntent.expense);
      expect(draft.amount, 6500);
      expect(draft.paymentMethod, 'mobile_money');
      expect(draft.confidence, closeTo(0.88, 0.0001));

      final bank = parseQuickEntryJson(jsonEncode(_raw(
        intent: 'depense',
        label: 'Loyer',
        amount: 50000,
        paymentMethod: 'virement bancaire',
      )));
      expect(bank.paymentMethod, 'bank');
    });

    test('entrée de stock : produit, quantité et coût unitaire', () {
      final draft = parseQuickEntryJson(jsonEncode(_raw(
        intent: 'entree_stock',
        productName: 'lait',
        quantity: 20,
        unitCost: 12500,
      )));
      expect(draft.intent, QuickEntryIntent.stockIn);
      expect(draft.productName, 'lait');
      expect(draft.quantity, 20);
      expect(draft.unitCost, 12500);
    });

    test('entrée de stock sans quantité refusée avec un message clair', () {
      expect(
        () => parseQuickEntryJson(jsonEncode(_raw(
          intent: 'entree_stock',
          productName: 'lait',
          quantity: 0,
        ))),
        throwsA(isA<QuickEntryException>().having(
          (e) => e.message,
          'message',
          contains('quantité'),
        )),
      );
    });

    test('dépense sans montant refusée avec un message clair', () {
      expect(
        () => parseQuickEntryJson(jsonEncode(_raw(
          intent: 'depense',
          label: 'Carburant',
          amount: 0,
        ))),
        throwsA(isA<QuickEntryException>().having(
          (e) => e.message,
          'message',
          contains('montant'),
        )),
      );
    });

    test('vente sans article reconnu refusée', () {
      expect(
        () => parseQuickEntryJson(jsonEncode(_raw(intent: 'vente'))),
        throwsA(isA<QuickEntryException>().having(
          (e) => e.message,
          'message',
          contains('produits'),
        )),
      );
    });

    test('vente : repli sur product_name et quantity si la liste est vide', () {
      final draft = parseQuickEntryJson(jsonEncode(_raw(
        intent: 'vente',
        productName: 'Savon',
        quantity: 2,
        paymentMethod: 'cash',
      )));
      expect(draft.items, hasLength(1));
      expect(draft.items.single.productName, 'Savon');
      expect(draft.items.single.quantity, 2);
    });

    test('intention inconnue ou réponse illisible', () {
      final unknown =
          parseQuickEntryJson(jsonEncode(_raw(intent: 'inconnu', confidence: 0.2)));
      expect(unknown.intent, QuickEntryIntent.unknown);
      expect(unknown.isUnknown, isTrue);

      expect(() => parseQuickEntryJson('bonjour'),
          throwsA(isA<QuickEntryException>()));
      expect(() => parseQuickEntryJson(''),
          throwsA(isA<QuickEntryException>()));
    });

    test('les quantités et montants sont bornés', () {
      final draft = parseQuickEntryJson(jsonEncode(_raw(
        intent: 'vente',
        items: [
          {'product_name': 'Savon', 'quantity': -3, 'unit_price': -10},
          {'product_name': '', 'quantity': 5, 'unit_price': 0},
        ],
        confidence: 4,
      )));
      expect(draft.items, hasLength(1));
      expect(draft.items.single.quantity, 1); // quantité invalide → 1
      expect(draft.items.single.unitPrice, isNull);
      expect(draft.confidence, 1.0);
    });
  });

  group('Rapprochement flou', () {
    test('normalizeForMatch retire accents, casse et ponctuation', () {
      expect(normalizeForMatch('  ÉLÈVE  Awa-Traoré!! '), 'eleve awa traore');
      expect(normalizeForMatch('Cœur d’œuf'), 'coeur d oeuf');
      expect(normalizeForMatch(''), '');
    });

    test('matchScore : exact, pluriel, faute de frappe, inclusion', () {
      expect(matchScore('savon', 'savon'), 1);
      expect(matchScore('savons', 'Savon parfumé'), greaterThan(0.85));
      expect(matchScore('cafe', 'Café moulu'), greaterThan(0.85));
      expect(matchScore('savn', 'Savon parfumé'), greaterThan(0.6));
      expect(matchScore('lait', 'Lait en poudre'), greaterThan(0.85));
      expect(matchScore('', 'Savon'), 0);
    });

    test('bestMatch choisit le bon produit, ou refuse si ambigu', () {
      final products = [
        _product('p1', 'Savon parfumé'),
        _product('p2', 'Café moulu'),
        _product('p3', 'Lait en poudre'),
      ];
      expect(bestMatch('savons', products, (p) => p.name)?.id, 'p1');
      expect(bestMatch('café', products, (p) => p.name)?.id, 'p2');
      expect(bestMatch('lait', products, (p) => p.name)?.id, 'p3');
      expect(bestMatch('chocolat', products, (p) => p.name), isNull);
      expect(bestMatch('', products, (p) => p.name), isNull);

      // Deux « savon » différents → ambigu, l'utilisateur choisit.
      final ambiguous = [
        _product('p1', 'Savon parfumé'),
        _product('p2', 'Savon liquide'),
      ];
      expect(bestMatch('savon', ambiguous, (p) => p.name), isNull);
      expect(bestMatch('savon liquide', ambiguous, (p) => p.name)?.id, 'p2');
    });

    test('bestMatch retrouve un client par son prénom', () {
      final customers = [
        _customer('c1', 'Awa Traoré'),
        _customer('c2', 'Mamadou Sawadogo'),
      ];
      expect(bestMatch('Awa', customers, (c) => c.name)?.id, 'c1');
      expect(bestMatch('mamadou', customers, (c) => c.name)?.id, 'c2');
    });
  });

  group('QuickEntryResolver', () {
    test('associe une catégorie de dépense sans tenir compte des accents', () {
      final resolution = resolveQuickEntry(
        draft: const QuickEntryDraft(
          intent: QuickEntryIntent.expense,
          label: 'Facture',
          amount: 12000,
          category: 'electricite',
        ),
        categories: [
          _category('cat1', 'Transport'),
          _category('cat2', 'Électricité'),
          _category('cat3', 'Loyer'),
        ],
      );
      expect(resolution.expenseCategory?.id, 'cat2');
    });

    test('associe un produit pour une entrée de stock', () {
      final resolution = resolveQuickEntry(
        draft: const QuickEntryDraft(
          intent: QuickEntryIntent.stockIn,
          productName: 'savons',
          quantity: 5,
        ),
        products: [
          _product('p1', 'Savon parfumé'),
          _product('p2', 'Café moulu'),
        ],
      );
      expect(resolution.product?.id, 'p1');

      final unknown = resolveQuickEntry(
        draft: const QuickEntryDraft(
          intent: QuickEntryIntent.stockIn,
          productName: 'Chocolat',
          quantity: 5,
        ),
        products: [_product('p1', 'Savon parfumé')],
      );
      expect(unknown.product, isNull);
    });

    test('vente : prix catalogue par défaut, prix dicté, fusion et manquants', () {
      final resolution = resolveQuickEntry(
        draft: const QuickEntryDraft(
          intent: QuickEntryIntent.sale,
          customerName: 'Awa',
          items: [
            QuickEntryItem(productName: 'savons', quantity: 3),
            QuickEntryItem(productName: 'café', quantity: 2, unitPrice: 750),
            QuickEntryItem(productName: 'chocolat', quantity: 1),
            QuickEntryItem(productName: 'savon', quantity: 1),
          ],
          amountPaid: 2000,
          isCredit: true,
        ),
        products: [
          _product('p1', 'Savon parfumé', salePrice: 1000, purchasePrice: 600),
          _product('p2', 'Café moulu', salePrice: 800, purchasePrice: 500),
        ],
        customers: [_customer('c1', 'Awa Traoré')],
      );
      expect(resolution.customer?.id, 'c1');
      expect(resolution.missingProducts, ['chocolat']);
      expect(resolution.saleLines, hasLength(2));
      final savonLine = resolution.saleLines[0];
      expect(savonLine.product.id, 'p1');
      expect(savonLine.quantity, 4); // 3 + 1 fusionnés
      expect(savonLine.unitPrice, 1000);
      final cafeLine = resolution.saleLines[1];
      expect(cafeLine.product.id, 'p2');
      expect(cafeLine.quantity, 2);
      expect(cafeLine.unitPrice, 750); // prix dicté conservé
      expect(resolution.saleTotal, 4 * 1000 + 2 * 750);
    });

    test('client non reconnu : aucun client associé', () {
      final resolution = resolveQuickEntry(
        draft: const QuickEntryDraft(
          intent: QuickEntryIntent.sale,
          customerName: 'Inconnu',
          items: [QuickEntryItem(productName: 'café', quantity: 1)],
          isCredit: true,
        ),
        products: [_product('p2', 'Café moulu')],
        customers: [_customer('c1', 'Awa Traoré')],
      );
      expect(resolution.customer, isNull);
      expect(resolution.saleLines, hasLength(1));
    });
  });
}

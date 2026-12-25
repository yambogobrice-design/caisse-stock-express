import 'package:caisse_stock_express/core/constants/app_constants.dart';
import 'package:caisse_stock_express/core/errors/app_failure.dart';
import 'package:caisse_stock_express/core/utils/date_ranges.dart';
import 'package:caisse_stock_express/features/auth/domain/entities.dart' show AuthMode;
import 'package:caisse_stock_express/features/products/domain/entities.dart';
import 'package:caisse_stock_express/features/sales/domain/entities.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Produits, catégories et inventaire', () {
    late TestEnv env;
    late SeededShop seeded;

    setUp(() async {
      env = await createTestEnv();
      seeded = await seedAccountAndShop(env.services);
    });

    tearDown(() async => env.dispose());

    test('création produit : stock initial + mouvement initial', () async {
      final category = await env.services.products
          .createCategory(seeded.shop.id, 'Hygiène');
      final product = await env.services.products.createProduct(
        shopId: seeded.shop.id,
        categoryId: category.id,
        name: 'Savon',
        reference: 'SAV-01',
        purchasePrice: 600,
        salePrice: 1000,
        initialStock: 10,
        alertThreshold: 3,
      );

      expect(product.stockQty, 10);
      expect(product.stockLevel, StockLevel.ok);
      expect(product.margin, 400);
      expect(product.stockValue, 6000);

      final movements =
          await env.services.inventory.watchMovements(seeded.shop.id).first;
      expect(movements, hasLength(1));
      expect(movements.single.type, StockMovementTypes.initial);
      expect(movements.single.quantityChange, 10);

      final categories =
          await env.services.products.watchCategories(seeded.shop.id).first;
      expect(categories.map((c) => c.name), contains('Hygiène'));
    });

    test('la modification de la fiche produit ne change jamais le stock', () async {
      final product = await env.services.products.createProduct(
        shopId: seeded.shop.id,
        name: 'Riz 1 kg',
        purchasePrice: 500,
        salePrice: 800,
        initialStock: 20,
        alertThreshold: 5,
      );
      final updated = await env.services.products.updateProduct(
        product: product,
        name: 'Riz 1 kg premium',
        purchasePrice: 550,
        salePrice: 900,
        alertThreshold: 4,
      );
      expect(updated.name, 'Riz 1 kg premium');
      expect(updated.salePrice, 900);
      expect(updated.stockQty, 20, reason: 'Le stock ne bouge pas via la fiche.');
    });

    test('entrées, sorties et ajustements historisent le stock', () async {
      final product = await env.services.products.createProduct(
        shopId: seeded.shop.id,
        name: 'Huile 1 L',
        purchasePrice: 900,
        salePrice: 1400,
        initialStock: 10,
        alertThreshold: 4,
      );

      await env.services.inventory.recordEntry(
        shopId: seeded.shop.id,
        productId: product.id,
        quantity: 5,
        note: 'Livraison',
      );
      expect((await env.services.products.getProduct(product.id))!.stockQty, 15);

      await env.services.inventory.adjustStock(
        shopId: seeded.shop.id,
        productId: product.id,
        newQuantity: 12,
        note: 'Inventaire',
      );
      expect((await env.services.products.getProduct(product.id))!.stockQty, 12);

      await env.services.inventory.recordExit(
        shopId: seeded.shop.id,
        productId: product.id,
        quantity: 2,
        note: 'Casse',
      );
      final after = (await env.services.products.getProduct(product.id))!;
      expect(after.stockQty, 10);
      expect(after.stockLevel, StockLevel.ok);

      final movements =
          await env.services.inventory.watchMovements(seeded.shop.id).first;
      // initial +5, ajustement -3, sortie -2
      expect(movements, hasLength(4));
      expect(movements.map((m) => m.type), containsAll([
        StockMovementTypes.initial,
        StockMovementTypes.entry,
        StockMovementTypes.adjustment,
        StockMovementTypes.exit,
      ]));

      await expectLater(
        env.services.inventory.recordExit(
          shopId: seeded.shop.id,
          productId: product.id,
          quantity: 999,
        ),
        throwsA(isA<InsufficientStockFailure>()),
      );
    });
  });

  group('Ventes, paiements, crédits et annulations', () {
    late TestEnv env;
    late SeededShop seeded;
    late Product savon;
    late Product riz;

    setUp(() async {
      env = await createTestEnv();
      seeded = await seedAccountAndShop(env.services);
      savon = await env.services.products.createProduct(
        shopId: seeded.shop.id,
        name: 'Savon',
        purchasePrice: 600,
        salePrice: 1000,
        initialStock: 10,
        alertThreshold: 3,
      );
      riz = await env.services.products.createProduct(
        shopId: seeded.shop.id,
        name: 'Riz 1 kg',
        purchasePrice: 1200,
        salePrice: 2000,
        initialStock: 5,
        alertThreshold: 2,
      );
    });

    tearDown(() async => env.dispose());

    test('vente comptant : remise, rendu de monnaie, stock et reçu séquentiel',
        () async {
      final sale = await env.services.sales.createSale(CreateSaleRequest(
        shopId: seeded.shop.id,
        userId: seeded.user.id,
        lines: [
          CartLine(
            productId: savon.id,
            productName: savon.name,
            unitPrice: savon.salePrice,
            purchasePrice: savon.purchasePrice,
            quantity: 3,
            discount: 200,
            availableStock: savon.stockQty,
          ),
        ],
        payments: const [
          SalePaymentInput(method: PaymentMethods.cash, amount: 3000),
        ],
      ));

      final day = DateTime.now();
      final dayKey =
          '${day.year}${day.month.toString().padLeft(2, '0')}${day.day.toString().padLeft(2, '0')}';
      expect(sale.receiptNumber, 'V-$dayKey-0001');
      expect(sale.subtotal, 2800, reason: 'Sous-total net après remise ligne.');
      expect(sale.total, 2800);
      expect(sale.amountPaid, 2800);
      expect(sale.changeGiven, 200);
      expect(sale.paymentMethod, SalePaymentMethods.cash);
      expect(sale.status, SaleStatus.completed);

      final updatedSavon = (await env.services.products.getProduct(savon.id))!;
      expect(updatedSavon.stockQty, 7);

      final details = (await env.services.sales.getSaleDetails(sale.id))!;
      expect(details.items, hasLength(1));
      expect(details.items.single.lineTotal, 2800);
      expect(details.items.single.costTotal, 1800);
      expect(details.payments, hasLength(1));
      expect(details.payments.single.amount, 3000);

      // Deuxième vente : la séquence continue.
      final second = await env.services.sales.createSale(CreateSaleRequest(
        shopId: seeded.shop.id,
        lines: [
          CartLine(
            productId: riz.id,
            productName: riz.name,
            unitPrice: riz.salePrice,
            purchasePrice: riz.purchasePrice,
            quantity: 1,
            availableStock: riz.stockQty,
          ),
        ],
        payments: const [
          SalePaymentInput(method: PaymentMethods.mobileMoney, amount: 2000),
        ],
      ));
      expect(second.receiptNumber, 'V-$dayKey-0002');
      expect(second.paymentMethod, SalePaymentMethods.mobileMoney);
    });

    test('stock insuffisant et panier vide sont refusés sans écriture',
        () async {
      await expectLater(
        env.services.sales.createSale(CreateSaleRequest(
          shopId: seeded.shop.id,
          lines: [
            CartLine(
              productId: savon.id,
              productName: savon.name,
              unitPrice: savon.salePrice,
              purchasePrice: savon.purchasePrice,
              quantity: 11,
              availableStock: savon.stockQty,
            ),
          ],
          payments: const [
            SalePaymentInput(method: PaymentMethods.cash, amount: 11000),
          ],
        )),
        throwsA(isA<InsufficientStockFailure>()),
      );
      expect(
        (await env.services.products.getProduct(savon.id))!.stockQty,
        10,
        reason: 'Aucun stock ne doit être décrémenté en cas d’échec.',
      );
      final sales = await env.services.sales.watchSales(seeded.shop.id).first;
      expect(sales, isEmpty);

      await expectLater(
        env.services.sales.createSale(CreateSaleRequest(
          shopId: seeded.shop.id,
          lines: const [],
        )),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('vente à crédit : client obligatoire, dette créée, remboursement suivi',
        () async {
      // Sans client, le crédit est refusé.
      await expectLater(
        env.services.sales.createSale(CreateSaleRequest(
          shopId: seeded.shop.id,
          lines: [
            CartLine(
              productId: savon.id,
              productName: savon.name,
              unitPrice: savon.salePrice,
              purchasePrice: savon.purchasePrice,
              quantity: 2,
              availableStock: savon.stockQty,
            ),
          ],
          payments: const [],
        )),
        throwsA(isA<ValidationFailure>()),
      );

      final customer = await env.services.customers.createCustomer(
        shopId: seeded.shop.id,
        name: 'Awa Cliente',
        phone: '+226 70 00 00 00',
      );

      final sale = await env.services.sales.createSale(CreateSaleRequest(
        shopId: seeded.shop.id,
        customerId: customer.id,
        lines: [
          CartLine(
            productId: riz.id,
            productName: riz.name,
            unitPrice: riz.salePrice,
            purchasePrice: riz.purchasePrice,
            quantity: 2,
            availableStock: riz.stockQty,
          ),
        ],
        payments: const [
          SalePaymentInput(method: PaymentMethods.cash, amount: 1500),
          SalePaymentInput(method: PaymentMethods.mobileMoney, amount: 500),
        ],
      ));

      expect(sale.total, 4000);
      expect(sale.amountPaid, 2000);
      expect(sale.paymentMethod, SalePaymentMethods.mixed);
      expect(sale.creditAmount, 2000);
      expect((await env.services.products.getProduct(riz.id))!.stockQty, 3);

      final debts =
          await env.services.debts.watchDebts(seeded.shop.id, onlyOpen: true).first;
      expect(debts, hasLength(1));
      final debt = debts.single;
      expect(debt.principal, 2000);
      expect(debt.remaining, 2000);
      expect(debt.saleId, sale.id);
      expect(debt.customerId, customer.id);

      // Un remboursement supérieur au solde est refusé.
      await expectLater(
        env.services.debts.recordPayment(
          debtId: debt.id,
          amount: 2500,
          method: PaymentMethods.cash,
        ),
        throwsA(isA<ValidationFailure>()),
      );

      final payment = await env.services.debts.recordPayment(
        debtId: debt.id,
        amount: 500,
        method: PaymentMethods.cash,
      );
      expect(payment.amount, 500);
      final partial = (await env.services.debts.getDebt(debt.id))!;
      expect(partial.remaining, 1500);
      expect(partial.status, DebtStatus.open);

      // Vente à crédit déjà partiellement remboursée : annulation bloquée.
      await expectLater(
        env.services.sales.cancelSale(sale.id),
        throwsA(isA<ValidationFailure>()),
      );

      await env.services.debts.recordPayment(
        debtId: debt.id,
        amount: 1500,
        method: PaymentMethods.mobileMoney,
      );
      final paid = (await env.services.debts.getDebt(debt.id))!;
      expect(paid.remaining, 0);
      expect(paid.status, DebtStatus.paid);

      final summary = await env.services.debts.getSummary(seeded.shop.id);
      expect(summary.totalPrincipal, 2000);
      expect(summary.totalRemaining, 0);
      expect(summary.openDebtsCount, 0);

      // Crédit soldé : l'annulation reste bloquée (des remboursements ont été
      // encaissés et devraient être remboursés au client).
      await expectLater(
        env.services.sales.cancelSale(sale.id, reason: 'Erreur de saisie'),
        throwsA(isA<ValidationFailure>()),
      );
      expect((await env.services.products.getProduct(riz.id))!.stockQty, 3);

      // Vente à crédit non remboursée : l'annulation restaure le stock et
      // annule la dette.
      final creditSale = await env.services.sales.createSale(CreateSaleRequest(
        shopId: seeded.shop.id,
        customerId: customer.id,
        lines: [
          CartLine(
            productId: riz.id,
            productName: riz.name,
            unitPrice: riz.salePrice,
            purchasePrice: riz.purchasePrice,
            quantity: 1,
            availableStock: riz.stockQty,
          ),
        ],
      ));
      expect(creditSale.paymentMethod, SalePaymentMethods.credit);
      expect(creditSale.amountPaid, 0);
      expect((await env.services.products.getProduct(riz.id))!.stockQty, 2);
      final creditDebt =
          (await env.services.debts.watchDebts(seeded.shop.id, onlyOpen: true).first)
              .single;
      expect(creditDebt.saleId, creditSale.id);

      await env.services.sales.cancelSale(creditSale.id, reason: 'Erreur de saisie');
      final cancelled = (await env.services.sales.getSale(creditSale.id))!;
      expect(cancelled.isCancelled, isTrue);
      expect((await env.services.products.getProduct(riz.id))!.stockQty, 3);
      final cancelledDebt = (await env.services.debts.getDebt(creditDebt.id))!;
      expect(cancelledDebt.status, DebtStatus.cancelled);
      expect(
        await env.services.debts.watchDebts(seeded.shop.id, onlyOpen: true).first,
        isEmpty,
      );
    });

    test('annulation d’une vente comptant : stock restauré, caisse neutre',
        () async {
      final sale = await env.services.sales.createSale(CreateSaleRequest(
        shopId: seeded.shop.id,
        lines: [
          CartLine(
            productId: savon.id,
            productName: savon.name,
            unitPrice: savon.salePrice,
            purchasePrice: savon.purchasePrice,
            quantity: 4,
            availableStock: savon.stockQty,
          ),
        ],
        payments: const [
          SalePaymentInput(method: PaymentMethods.cash, amount: 4000),
        ],
      ));
      expect((await env.services.products.getProduct(savon.id))!.stockQty, 6);

      final now = DateTime.now();
      final today = DatePeriod.today(now);
      final flowBefore = await env.services.cashRegister.getCashFlow(
        seeded.shop.id,
        from: today.start,
        to: today.end,
      );
      expect(flowBefore.salesCash, 4000);
      expect(flowBefore.net, 4000);

      await env.services.sales.cancelSale(sale.id);

      final flowAfter = await env.services.cashRegister.getCashFlow(
        seeded.shop.id,
        from: today.start,
        to: today.end,
      );
      expect(flowAfter.salesCash, 0, reason: 'Les ventes annulées sortent de la caisse.');
      expect(flowAfter.net, 0);
      expect((await env.services.products.getProduct(savon.id))!.stockQty, 10);

      final movements =
          await env.services.inventory.watchMovements(seeded.shop.id).first;
      expect(
        movements.where((m) => m.type == StockMovementTypes.saleCancel),
        hasLength(1),
      );

      await expectLater(
        env.services.sales.cancelSale(sale.id),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('session de caisse : ouverture, clôture et écart de caisse', () async {
      final session = await env.services.cashRegister.openSession(
        shopId: seeded.shop.id,
        openingAmount: 10000,
        userId: seeded.user.id,
      );
      expect(session.isOpen, isTrue);
      expect(session.openingAmount, 10000);

      await expectLater(
        env.services.cashRegister.openSession(
          shopId: seeded.shop.id,
          openingAmount: 5000,
        ),
        throwsA(isA<ValidationFailure>()),
      );

      await env.services.sales.createSale(CreateSaleRequest(
        shopId: seeded.shop.id,
        lines: [
          CartLine(
            productId: savon.id,
            productName: savon.name,
            unitPrice: savon.salePrice,
            purchasePrice: savon.purchasePrice,
            quantity: 2,
            availableStock: savon.stockQty,
          ),
        ],
        payments: const [
          SalePaymentInput(method: PaymentMethods.cash, amount: 2000),
        ],
      ));
      await env.services.expenses.createExpense(
        shopId: seeded.shop.id,
        label: 'Transport',
        amount: 500,
        method: PaymentMethods.cash,
        spentAt: DateTime.now(),
      );

      final closed = await env.services.cashRegister.closeSession(
        sessionId: session.id,
        countedAmount: 11000,
        note: 'Comptage du soir',
      );
      expect(closed.status, 'closed');
      expect(closed.expectedAmount, 11500);
      expect(closed.countedAmount, 11000);
      expect(closed.differenceAmount, -500);
      expect(closed.closedAt, isNotNull);

      final open =
          await env.services.cashRegister.watchOpenSession(seeded.shop.id).first;
      expect(open, isNull);
    });
  });

  group('Dépenses, budgets, recettes et tableau de bord', () {
    late TestEnv env;
    late SeededShop seeded;

    setUp(() async {
      env = await createTestEnv();
      seeded = await seedAccountAndShop(env.services);
    });

    tearDown(() async => env.dispose());

    test('le CA, les encaissements et le bénéfice restent distincts', () async {
      final now = DateTime.now();
      final period = DatePeriod.today(now);

      final savon = await env.services.products.createProduct(
        shopId: seeded.shop.id,
        name: 'Savon',
        purchasePrice: 600,
        salePrice: 1000,
        initialStock: 20,
        alertThreshold: 3,
      );
      final customer = await env.services.customers.createCustomer(
        shopId: seeded.shop.id,
        name: 'Client Crédit',
      );

      // Vente 1 : 4 savons = 4 000, remise 500 => 3 500, payé 2 000, crédit 1 500.
      final creditSale = await env.services.sales.createSale(CreateSaleRequest(
        shopId: seeded.shop.id,
        customerId: customer.id,
        lines: [
          CartLine(
            productId: savon.id,
            productName: savon.name,
            unitPrice: savon.salePrice,
            purchasePrice: savon.purchasePrice,
            quantity: 4,
            discount: 500,
            availableStock: savon.stockQty,
          ),
        ],
        payments: const [
          SalePaymentInput(method: PaymentMethods.cash, amount: 2000),
        ],
      ));
      expect(creditSale.total, 3500);
      expect(creditSale.creditAmount, 1500);

      // Vente 2 : 2 savons = 2 000, payé 2 000 en mobile money.
      await env.services.sales.createSale(CreateSaleRequest(
        shopId: seeded.shop.id,
        lines: [
          CartLine(
            productId: savon.id,
            productName: savon.name,
            unitPrice: savon.salePrice,
            purchasePrice: savon.purchasePrice,
            quantity: 2,
            availableStock: savon.stockQty,
          ),
        ],
        payments: const [
          SalePaymentInput(method: PaymentMethods.mobileMoney, amount: 2000),
        ],
      ));

      // Remboursement partiel du crédit : 700 en espèces.
      final debt =
          (await env.services.debts.watchDebts(seeded.shop.id, onlyOpen: true).first)
              .single;
      await env.services.debts.recordPayment(
        debtId: debt.id,
        amount: 700,
        method: PaymentMethods.cash,
      );

      final category = await env.services.expenses
          .createCategory(shopId: seeded.shop.id, name: 'Fournitures bureau');
      await env.services.expenses.createExpense(
        shopId: seeded.shop.id,
        categoryId: category.id,
        label: 'Carburant',
        amount: 800,
        method: PaymentMethods.cash,
        spentAt: now,
      );
      await env.services.expenses.createExpense(
        shopId: seeded.shop.id,
        label: 'Électricité',
        amount: 400,
        method: PaymentMethods.mobileMoney,
        spentAt: now,
      );
      await env.services.expenses.createIncome(
        shopId: seeded.shop.id,
        source: 'Apport associé',
        amount: 1000,
        method: PaymentMethods.cash,
        receivedAt: now,
      );

      final report = await env.services.reports.buildReport(
        shop: seeded.shop,
        period: period,
        now: now,
      );
      final s = report.summary;
      expect(s.revenue, 5500); // 3 500 + 2 000
      expect(s.cogs, 3600); // 6 savons × 600
      expect(s.grossMargin, 1900);
      expect(s.expenses, 1200);
      expect(s.otherIncome, 1000);
      expect(s.netProfit, 1700); // 1900 + 1000 - 1200
      expect(s.salesCollected, 4000); // 2 000 + 2 000
      expect(s.debtsCollected, 700);
      expect(s.totalCollected, 5700); // 4 000 + 700 + 1 000
      expect(s.creditGranted, 1500);
      expect(s.salesCount, 2);

      // Caisse : ventes espèces 2 000 + remboursement 700 + apport 1 000 - dépenses espèces 800
      expect(report.cashFlow.salesCash, 2000);
      expect(report.cashFlow.debtRepaymentsCash, 700);
      expect(report.cashFlow.otherIncomeCash, 1000);
      expect(report.cashFlow.expensesCash, 800);
      expect(report.cashFlow.net, 2900);
      expect(report.summary.netProfit, isNot(report.summary.totalCollected));

      final bundle = await env.services.reports.buildReport(
        shop: seeded.shop,
        period: period,
        now: now,
      );
      final dashboard = await env.services.dashboard
          .getStats(seeded.shop.id, DatePeriod.today(now));
      expect(dashboard.revenue, bundle.summary.revenue);
      expect(dashboard.netProfit, bundle.summary.netProfit);
      expect(dashboard.expenses, 1200);
      expect(dashboard.salesCount, 2);
      expect(dashboard.cashBalance, 2900);
      expect(dashboard.productCount, 1);
      expect(dashboard.creditOutstanding, 800); // 1500 - 700
      expect(dashboard.recentSales, hasLength(2));
      expect(dashboard.topProducts.first.name, 'Savon');
      expect(dashboard.topProducts.first.quantity, 6);

      // Budget mensuel : 1 000 sur la catégorie Transport, 800 dépensés.
      final budget = await env.services.budgets.setBudget(
        shopId: seeded.shop.id,
        categoryId: category.id,
        amount: 1000,
        startDate: now,
      );
      expect(budget.amount, 1000);
      final progress = await env.services.budgets
          .watchBudgetProgress(seeded.shop.id, DatePeriod.month(now))
          .first;
      expect(progress, hasLength(1));
      expect(progress.single.categoryName, 'Fournitures bureau');
      expect(progress.single.spent, 800);
      expect(progress.single.exceeded, isFalse);
      expect(progress.single.remaining, 200);

      // Recalcul du même budget (upsert par catégorie) : pas de doublon.
      await env.services.budgets.setBudget(
        shopId: seeded.shop.id,
        categoryId: category.id,
        amount: 600,
        startDate: now,
      );
      final progress2 = await env.services.budgets
          .watchBudgetProgress(seeded.shop.id, DatePeriod.month(now))
          .first;
      expect(progress2, hasLength(1));
      expect(progress2.single.exceeded, isTrue);
    });

    test('suppression logique d’une dépense : sort des calculs', () async {
      final now = DateTime.now();
      final expense = await env.services.expenses.createExpense(
        shopId: seeded.shop.id,
        label: 'Loyer',
        amount: 5000,
        method: PaymentMethods.cash,
        spentAt: now,
      );
      var report = await env.services.reports.buildReport(
        shop: seeded.shop,
        period: DatePeriod.today(now),
      );
      expect(report.summary.expenses, 5000);

      await env.services.expenses.deleteExpense(expense.id);
      report = await env.services.reports.buildReport(
        shop: seeded.shop,
        period: DatePeriod.today(now),
      );
      expect(report.summary.expenses, 0);
      final expenses =
          await env.services.expenses.watchExpenses(seeded.shop.id).first;
      expect(expenses, isEmpty);
      // Les champs supprimés restent accessibles pour l'audit (soft delete).
      expect(expense.deletedAt, isNull);
    });
  });

  group('Tontines', () {
    late TestEnv env;
    late SeededShop seeded;

    setUp(() async {
      env = await createTestEnv();
      seeded = await seedAccountAndShop(env.services);
    });

    tearDown(() async => env.dispose());

    test('cotisations, distributions et rapport complet', () async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final start = today.subtract(const Duration(days: 7));
      final tontine = await env.services.tontines.createTontine(
        shopId: seeded.shop.id,
        name: 'Tontine des commerçantes',
        contributionAmount: 5000,
        frequency: TontineFrequencies.weekly,
        startDate: start,
      );
      expect(tontine.status, TontineStatus.active);

      final awa = await env.services.tontines.addMember(
        shopId: seeded.shop.id,
        tontineId: tontine.id,
        name: 'Awa',
        phone: '+226 70 11 22 33',
      );
      final boubacar = await env.services.tontines.addMember(
        shopId: seeded.shop.id,
        tontineId: tontine.id,
        name: 'Boubacar',
      );

      // Awa cotise pour l'échéance du jour ; Boubacar est en retard.
      await env.services.tontines.addContribution(
        shopId: seeded.shop.id,
        tontineId: tontine.id,
        memberId: awa.id,
        amount: 5000,
        paidAt: now,
      );
      final distribution = await env.services.tontines.addDistribution(
        shopId: seeded.shop.id,
        tontineId: tontine.id,
        memberId: awa.id,
        amount: 3000,
        distributedAt: now,
      );
      expect(distribution.amount, 3000);

      // Distribution supérieure à la caisse disponible refusée.
      await expectLater(
        env.services.tontines.addDistribution(
          shopId: seeded.shop.id,
          tontineId: tontine.id,
          memberId: awa.id,
          amount: 4000,
          distributedAt: now,
        ),
        throwsA(isA<ValidationFailure>()),
      );

      final report = await env.services.tontines.getReport(
        tontine.id,
        asOf: now.add(const Duration(minutes: 1)),
      );
      expect(report.memberDues, hasLength(2));
      final dueA = report.memberDues.firstWhere((d) => d.member.id == awa.id);
      final dueB =
          report.memberDues.firstWhere((d) => d.member.id == boubacar.id);
      // Membre ajouté aujourd'hui : une seule échéance due (5 000 FCFA).
      expect(dueA.periodsDue, 1);
      expect(dueA.expected, 5000);
      expect(dueA.paid, 5000);
      expect(dueA.lateAmount, 0);
      expect(dueA.isLate, isFalse);
      expect(dueB.periodsDue, 1);
      expect(dueB.paid, 0);
      expect(dueB.lateAmount, 5000);
      expect(dueB.isLate, isTrue);

      expect(report.stats.totalCollected, 5000);
      expect(report.stats.totalDistributed, 3000);
      expect(report.stats.balance, 2000);
      expect(report.stats.membersCount, 2);
      expect(report.stats.lateMembersCount, 1);

      // Suppression de la cotisation : le solde collecté diminue d'autant.
      final contributions = await env.services.tontines
          .watchContributions(tontine.id)
          .first;
      await env.services.tontines.deleteContribution(contributions.single.id);
      final afterDelete = await env.services.tontines.getReport(tontine.id);
      expect(afterDelete.stats.totalCollected, 0);

      await env.services.tontines.closeTontine(tontine.id);
      final closed = (await env.services.tontines.getTontine(tontine.id))!;
      expect(closed.status, TontineStatus.closed);
    });
  });

  group('Authentification locale et boutiques', () {
    test('inscription, connexion, mauvais mot de passe et réinitialisation',
        () async {
      final env = await createTestEnv();
      addTearDown(env.dispose);

      final result = await env.services.auth.signUp(
        email: 'Awa@Example.com',
        password: 'secret123',
        fullName: 'Awa Traoré',
        phone: '+226 70 00 00 00',
      );
      expect(result.user.email, 'awa@example.com');
      expect(env.services.auth.mode, AuthMode.local);
      expect(await env.services.auth.currentUser(), isNotNull);

      await env.services.auth.signOut();
      expect(await env.services.auth.currentUser(), isNull);

      await expectLater(
        env.services.auth.signIn(email: 'awa@example.com', password: 'mauvais'),
        throwsA(isA<AuthFailure>()),
      );
      final login = await env.services.auth.signIn(
        email: 'awa@example.com',
        password: 'secret123',
      );
      expect(login.user.fullName, 'Awa Traoré');

      await expectLater(
        env.services.auth.signUp(
          email: 'awa@example.com',
          password: 'secret123',
          fullName: 'Doublon',
        ),
        throwsA(isA<AuthFailure>()),
      );

      await env.services.auth.resetLocalPassword(
        email: 'awa@example.com',
        newPassword: 'nouveau123',
      );
      await env.services.auth.signOut();
      await expectLater(
        env.services.auth.signIn(email: 'awa@example.com', password: 'secret123'),
        throwsA(isA<AuthFailure>()),
      );
      final relogin = await env.services.auth.signIn(
        email: 'awa@example.com',
        password: 'nouveau123',
      );
      expect(relogin.user.id, result.user.id);

      await env.services.auth.updateProfile(
        userId: result.user.id,
        fullName: 'Awa Traoré épouse',
        phone: '+226 71 00 00 00',
      );
      final updated = await env.services.auth.currentUser();
      expect(updated!.fullName, 'Awa Traoré épouse');
    });
  });
}

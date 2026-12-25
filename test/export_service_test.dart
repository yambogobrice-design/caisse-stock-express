import 'dart:convert';
import 'dart:io';

import 'package:caisse_stock_express/core/constants/app_constants.dart';
import 'package:caisse_stock_express/core/utils/date_ranges.dart';
import 'package:caisse_stock_express/features/sales/domain/entities.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reçu PDF, rapport PDF et export CSV sont générés avec les vraies données',
      () async {
    // Simule le dossier temporaire fourni par Android (path_provider).
    const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
    final tempDir = Directory.systemTemp.createTempSync('cse_exports_');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pathProviderChannel, (call) async {
      if (call.method == 'getTemporaryDirectory') return tempDir.path;
      return null;
    });
    addTearDown(() async {
      messenger.setMockMethodCallHandler(pathProviderChannel, null);
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    final env = await createTestEnv();
    addTearDown(env.dispose);
    final seeded = await seedAccountAndShop(
      env.services,
      shopName: 'Boutique Export',
    );
    final now = DateTime.now();

    final savon = await env.services.products.createProduct(
      shopId: seeded.shop.id,
      name: 'Savon parfumé',
      reference: 'SAV-01',
      purchasePrice: 600,
      salePrice: 1000,
      initialStock: 20,
      alertThreshold: 3,
    );
    final customer = await env.services.customers.createCustomer(
      shopId: seeded.shop.id,
      name: 'Awa Cliente',
      phone: '+226 70 00 00 00',
    );
    final category = await env.services.expenses.createCategory(
      shopId: seeded.shop.id,
      name: 'Fournitures bureau',
    );
    await env.services.expenses.createExpense(
      shopId: seeded.shop.id,
      categoryId: category.id,
      label: 'Carburant',
      amount: 800,
      method: PaymentMethods.cash,
      spentAt: now,
    );
    await env.services.expenses.createIncome(
      shopId: seeded.shop.id,
      source: 'Apport associé',
      amount: 1000,
      method: PaymentMethods.cash,
      receivedAt: now,
    );

    // Vente mixte avec crédit : 3 savons = 3 000, 2 000 en espèces, 1 000 à crédit.
    final sale = await env.services.sales.createSale(CreateSaleRequest(
      shopId: seeded.shop.id,
      userId: seeded.user.id,
      customerId: customer.id,
      lines: [
        CartLine(
          productId: savon.id,
          productName: savon.name,
          unitPrice: savon.salePrice,
          purchasePrice: savon.purchasePrice,
          quantity: 3,
          availableStock: savon.stockQty,
        ),
      ],
      payments: const [
        SalePaymentInput(method: PaymentMethods.cash, amount: 2000),
      ],
    ));
    expect(sale.creditAmount, 1000);

    final details = (await env.services.sales.getSaleDetails(sale.id))!;
    final report = await env.services.reports.buildReport(
      shop: seeded.shop,
      period: DatePeriod.today(now),
      now: now,
    );

    final files = <File>[];
    addTearDown(() async {
      for (final file in files) {
        if (await file.exists()) await file.delete();
      }
    });

    // 1. Reçu PDF.
    final receipt = await env.services.exporter.buildReceiptPdf(
      details: details,
      shop: seeded.shop,
      customer: customer,
    );
    files.add(receipt);
    expect(receipt.path, endsWith('.pdf'));
    expect(receipt.path, contains('recu_'));
    final receiptBytes = await receipt.readAsBytes();
    expect(String.fromCharCodes(receiptBytes.take(5)), '%PDF-');
    expect(receiptBytes.length, greaterThan(2000));

    // 2. Rapport PDF complet.
    final reportPdf = await env.services.exporter.buildReportPdf(report);
    files.add(reportPdf);
    expect(reportPdf.path, endsWith('.pdf'));
    expect(reportPdf.path, contains('rapport_boutique_export_'));
    final reportPdfBytes = await reportPdf.readAsBytes();
    expect(String.fromCharCodes(reportPdfBytes.take(5)), '%PDF-');
    expect(reportPdfBytes.length, greaterThan(2000));

    // 3. Export CSV : BOM UTF-8 (Excel), séparateur `;`, accents et chiffres réels.
    final csv = await env.services.exporter.buildReportCsv(report);
    files.add(csv);
    expect(csv.path, endsWith('.csv'));
    expect(csv.path, contains('rapport_boutique_export_'));
    final csvBytes = await csv.readAsBytes();
    expect(csvBytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
    final csvText = utf8.decode(csvBytes.sublist(3));
    expect(csvText, contains('RAPPORT ACTIVITE - Boutique Export'));
    expect(csvText, contains("Chiffre d'affaires;3000"));
    // 3000 (CA) - 1800 (COGS) + 1000 (recette) - 800 (dépense) = 1400.
    expect(csvText, contains('Bénéfice net;1400'));
    expect(csvText, contains('Total encaissé;3000')); // 2000 ventes + 1000 apport
    expect(csvText, contains('Carburant;Espèces;800'));
    expect(csvText, contains('Savon parfumé;SAV-01;600;1000;17;3;10200;Non'));
    expect(csvText, contains('Awa Cliente;1000;0;1000'));
    // Le CSV contient bien les accents (UTF-8) et le séparateur point-virgule.
    expect(csvText, contains('Dépenses espèces;800'));
    expect(csvText.split('\n').length, greaterThan(20));
  });
}

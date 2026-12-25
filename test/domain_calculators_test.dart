import 'package:caisse_stock_express/core/constants/app_constants.dart';
import 'package:caisse_stock_express/features/expenses/domain/entities.dart';
import 'package:caisse_stock_express/features/reports/domain/report_calculator.dart';
import 'package:caisse_stock_express/features/sales/domain/entities.dart';
import 'package:caisse_stock_express/features/tontines/domain/entities.dart';
import 'package:caisse_stock_express/features/tontines/domain/tontine_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

SaleDetails _details({
  required String id,
  required int total,
  required int amountPaid,
  required int quantity,
  required int purchasePrice,
  int unitPrice = 1000,
  int discount = 0,
  bool cancelled = false,
}) {
  const shopId = 'shop-1';
  const iso = '2026-12-01T10:00:00.000Z';
  final sale = Sale(
    id: id,
    shopId: shopId,
    receiptNumber: 'V-20261201-0001',
    subtotal: unitPrice * quantity,
    discount: discount,
    total: total,
    amountPaid: amountPaid,
    changeGiven: 0,
    paymentMethod: amountPaid == 0 ? 'credit' : 'cash',
    status: cancelled ? 'cancelled' : 'completed',
    saleDate: iso,
    createdAt: iso,
    updatedAt: iso,
  );
  final item = SaleItem(
    id: 'item-$id',
    shopId: shopId,
    saleId: id,
    productId: 'p-1',
    productName: 'Savon',
    quantity: quantity,
    unitPrice: unitPrice,
    purchasePrice: purchasePrice,
    discount: discount,
    lineTotal: total,
    createdAt: iso,
    updatedAt: iso,
  );
  return SaleDetails(sale: sale, items: [item], payments: const []);
}

Expense _expense(int amount) => Expense(
      id: 'e-$amount',
      shopId: 'shop-1',
      label: 'Charge',
      amount: amount,
      method: 'cash',
      spentAt: '2026-12-01T09:00:00.000Z',
      createdAt: '2026-12-01T09:00:00.000Z',
      updatedAt: '2026-12-01T09:00:00.000Z',
    );

IncomeTransaction _income(int amount) => IncomeTransaction(
      id: 'i-$amount',
      shopId: 'shop-1',
      source: 'Apport',
      amount: amount,
      method: 'cash',
      receivedAt: '2026-12-01T09:00:00.000Z',
      createdAt: '2026-12-01T09:00:00.000Z',
      updatedAt: '2026-12-01T09:00:00.000Z',
    );

void main() {
  group('FinancialCalculator', () {
    test('distingue chiffre d’affaires, encaissements et bénéfice', () {
      // Vente 1 : 3 savons à 1 000 (prix d'achat 600), remise 200 => total 2 800, payé 2 000.
      final sale1 = _details(
        id: 's1',
        total: 2800,
        amountPaid: 2000,
        quantity: 3,
        purchasePrice: 600,
        discount: 200,
      );
      // Vente 2 : 1 article à 1 000, payé 1 000, coût 400.
      final sale2 = _details(
        id: 's2',
        total: 1000,
        amountPaid: 1000,
        quantity: 1,
        purchasePrice: 400,
      );
      // Vente annulée : ne compte nulle part.
      final cancelled = _details(
        id: 's3',
        total: 5000,
        amountPaid: 5000,
        quantity: 5,
        purchasePrice: 500,
        cancelled: true,
      );

      final summary = FinancialCalculator.summarize(
        salesDetails: [sale1, sale2, cancelled],
        debtPaymentsCollected: 300,
        expenses: [_expense(700), _expense(300)],
        incomes: [_income(500)],
      );

      expect(summary.revenue, 3800); // 2 800 + 1 000
      expect(summary.cogs, 2200); // 3*600 + 1*400
      expect(summary.grossMargin, 1600);
      expect(summary.expenses, 1000);
      expect(summary.otherIncome, 500);
      expect(summary.netProfit, 1100); // 1600 + 500 - 1000
      expect(summary.salesCollected, 3000);
      expect(summary.debtsCollected, 300);
      expect(summary.totalCollected, 3800); // 3000 + 300 + 500
      expect(summary.creditGranted, 800); // 2 800 - 2 000
      expect(summary.salesCount, 2);
      // Le CA (3 800) n'est pas égal aux encaissements (3 800 ici par coïncidence)
      // ni au bénéfice (1 100).
      expect(summary.netProfit, isNot(summary.revenue));
    });

    test('aucune vente : bénéfice négatif si dépenses, positif si recettes', () {
      final deficit = FinancialCalculator.summarize(
        salesDetails: const [],
        debtPaymentsCollected: 0,
        expenses: [_expense(1200)],
        incomes: const [],
      );
      expect(deficit.revenue, 0);
      expect(deficit.netProfit, -1200);
      expect(deficit.totalCollected, 0);

      final surplus = FinancialCalculator.summarize(
        salesDetails: const [],
        debtPaymentsCollected: 0,
        expenses: const [],
        incomes: [_income(2500)],
      );
      expect(surplus.revenue, 0);
      expect(surplus.netProfit, 2500);
      expect(surplus.totalCollected, 2500);
    });
  });

  group('TontineCalculator', () {
    test('periodsDue gère quotidien, hebdomadaire et mensuel', () {
      final from = DateTime(2026, 1, 1);
      expect(
        TontineCalculator.periodsDue(
          from: from,
          to: DateTime(2026, 1, 1),
          frequency: TontineFrequencies.daily,
        ),
        1,
      );
      expect(
        TontineCalculator.periodsDue(
          from: from,
          to: DateTime(2026, 1, 10),
          frequency: TontineFrequencies.daily,
        ),
        10,
      );
      expect(
        TontineCalculator.periodsDue(
          from: from,
          to: DateTime(2026, 1, 14),
          frequency: TontineFrequencies.weekly,
        ),
        2, // 1er et 8 janvier
      );
      expect(
        TontineCalculator.periodsDue(
          from: from,
          to: DateTime(2026, 1, 31),
          frequency: TontineFrequencies.weekly,
        ),
        5, // 1, 8, 15, 22, 29
      );
      expect(
        TontineCalculator.periodsDue(
          from: from,
          to: DateTime(2026, 3, 31),
          frequency: TontineFrequencies.monthly,
        ),
        3, // janvier, février, mars
      );
      expect(
        TontineCalculator.periodsDue(
          from: from,
          to: DateTime(2026, 3, 1),
          frequency: TontineFrequencies.monthly,
        ),
        3, // janvier, février et mars (le 1er mars est une échéance)
      );
      expect(
        TontineCalculator.periodsDue(
          from: from,
          to: DateTime(2025, 12, 31),
          frequency: TontineFrequencies.daily,
        ),
        0,
      );
    });

    test('rapport : attendus, retards, collecte, distributions et solde', () {
      final tontine = Tontine(
        id: 't1',
        shopId: 'shop-1',
        name: 'Tontine test',
        contributionAmount: 5000,
        frequency: TontineFrequencies.weekly,
        startDate: '2026-01-01T00:00:00.000Z',
        status: TontineStatus.active,
        createdAt: '2026-01-01T00:00:00.000Z',
        updatedAt: '2026-01-01T00:00:00.000Z',
      );
      final memberA = TontineMember(
        id: 'm1',
        shopId: 'shop-1',
        tontineId: 't1',
        name: 'Awa',
        createdAt: '2026-01-01T08:00:00.000Z',
        updatedAt: '2026-01-01T08:00:00.000Z',
      );
      // Membre ajouté le 9 janvier : commence à cotiser à partir de cette date.
      final memberB = TontineMember(
        id: 'm2',
        shopId: 'shop-1',
        tontineId: 't1',
        name: 'Boubacar',
        createdAt: '2026-01-09T08:00:00.000Z',
        updatedAt: '2026-01-09T08:00:00.000Z',
      );
      final contributions = [
        Contribution(
          id: 'c1',
          shopId: 'shop-1',
          tontineId: 't1',
          memberId: 'm1',
          amount: 10000,
          paidAt: '2026-01-01T10:00:00.000Z',
          createdAt: '2026-01-01T10:00:00.000Z',
          updatedAt: '2026-01-01T10:00:00.000Z',
        ),
        Contribution(
          id: 'c2',
          shopId: 'shop-1',
          tontineId: 't1',
          memberId: 'm2',
          amount: 5000,
          paidAt: '2026-01-09T10:00:00.000Z',
          createdAt: '2026-01-09T10:00:00.000Z',
          updatedAt: '2026-01-09T10:00:00.000Z',
        ),
      ];
      final distributions = [
        TontineDistribution(
          id: 'd1',
          shopId: 'shop-1',
          tontineId: 't1',
          memberId: 'm1',
          amount: 7000,
          distributedAt: '2026-01-16T10:00:00.000Z',
          createdAt: '2026-01-16T10:00:00.000Z',
          updatedAt: '2026-01-16T10:00:00.000Z',
        ),
      ];

      final report = TontineCalculator.buildReport(
        tontine: tontine,
        members: [memberA, memberB],
        contributions: contributions,
        distributions: distributions,
        asOf: DateTime(2026, 1, 22), // 4 échéances pour A (1,8,15,22), 2 pour B (9,16? 9+7=16, +7=23 > 22)
      );

      final dueA = report.memberDues.firstWhere((d) => d.member.id == 'm1');
      final dueB = report.memberDues.firstWhere((d) => d.member.id == 'm2');
      expect(dueA.periodsDue, 4);
      expect(dueA.expected, 20000);
      expect(dueA.paid, 10000);
      expect(dueA.lateAmount, 10000);
      expect(dueA.isLate, isTrue);

      expect(dueB.periodsDue, 2); // 9 et 16 janvier
      expect(dueB.expected, 10000);
      expect(dueB.paid, 5000);
      expect(dueB.lateAmount, 5000);
      expect(dueB.isLate, isTrue);

      expect(report.stats.totalCollected, 15000);
      expect(report.stats.totalDistributed, 7000);
      expect(report.stats.balance, 8000);
      expect(report.stats.expectedTotal, 30000);
      expect(report.stats.lateTotal, 15000);
      expect(report.stats.membersCount, 2);
      expect(report.stats.lateMembersCount, 2);
      expect(report.contributions, hasLength(2));
      expect(report.distributions, hasLength(1));
    });

    test('la date de fin borne les cotisations attendues', () {
      final tontine = Tontine(
        id: 't2',
        shopId: 'shop-1',
        name: 'Tontine bornée',
        contributionAmount: 1000,
        frequency: TontineFrequencies.daily,
        startDate: '2026-01-01T00:00:00.000Z',
        endDate: '2026-01-03T00:00:00.000Z',
        status: TontineStatus.closed,
        createdAt: '2026-01-01T00:00:00.000Z',
        updatedAt: '2026-01-03T00:00:00.000Z',
      );
      final member = TontineMember(
        id: 'm1',
        shopId: 'shop-1',
        tontineId: 't2',
        name: 'Awa',
        createdAt: '2026-01-01T00:00:00.000Z',
        updatedAt: '2026-01-01T00:00:00.000Z',
      );
      final report = TontineCalculator.buildReport(
        tontine: tontine,
        members: [member],
        contributions: const [],
        distributions: const [],
        asOf: DateTime(2026, 2, 1),
      );
      // 3 jours (1, 2, 3 janvier) seulement malgré asOf en février.
      expect(report.memberDues.single.periodsDue, 3);
      expect(report.memberDues.single.expected, 3000);
    });
  });
}

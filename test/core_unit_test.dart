import 'package:caisse_stock_express/core/constants/app_constants.dart';
import 'package:caisse_stock_express/core/utils/date_ranges.dart';
import 'package:caisse_stock_express/core/utils/formatters.dart';
import 'package:caisse_stock_express/core/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Formateurs FCFA et dates', () {
    test('formatMoney groupe les milliers avec espace et suffixe FCFA', () {
      expect(formatMoney(0), '0 FCFA');
      expect(formatMoney(25000), '25 000 FCFA');
      expect(formatMoney(1234567), '1 234 567 FCFA');
      expect(formatMoney(-4500), '-4 500 FCFA');
      expect(formatMoney(25000, currency: 'EUR'), '25 000 EUR');
    });

    test('parseAmount accepte espaces et refuseles negatives/lettres', () {
      expect(parseAmount('25 000'), 25000);
      expect(parseAmount('1\u00A0200\u202F000'), 1200000);
      expect(parseAmount('0'), 0);
      expect(parseAmount(''), isNull);
      expect(parseAmount('-500'), isNull);
      expect(parseAmount('12 000 FCFA'), isNull);
      expect(parseAmount('abc'), isNull);
    });

    test('formatDate et formatDateTime sont lisibles en français', () {
      final date = DateTime(2026, 3, 7, 9, 5);
      expect(formatDate(date), '07/03/2026');
      expect(formatDateTime(date), '07/03/2026 à 09:05');
      expect(formatDateOnly(date), '2026-03-07');
    });

    test('les périodes couvrent correctement jour, semaine et mois', () {
      final wednesday = DateTime(2026, 12, 23, 15, 30);
      final today = DatePeriod.today(wednesday);
      expect(today.start, DateTime(2026, 12, 23));
      expect(today.end, DateTime(2026, 12, 24));

      final week = DatePeriod.week(wednesday);
      expect(week.start, DateTime(2026, 12, 21));
      expect(week.end, DateTime(2026, 12, 28));
      expect(week.start.weekday, DateTime.monday);

      final month = DatePeriod.month(wednesday);
      expect(month.start, DateTime(2026, 12, 1));
      expect(month.end, DateTime(2027, 1, 1));
    });
  });

  group('Validateurs', () {
    test('Validators.email et Validators.password', () {
      expect(Validators.email('awa@example.com'), isNull);
      expect(Validators.email('pas-un-email'), isNotNull);
      expect(Validators.password('123'), isNotNull);
      expect(Validators.password('secret123'), isNull);
    });
  });

  group('Constantes métier', () {
    test('libellés de paiement et types de mouvement', () {
      expect(PaymentMethods.label(PaymentMethods.cash), 'Espèces');
      expect(PaymentMethods.label(PaymentMethods.mobileMoney), 'Mobile Money');
      expect(SalePaymentMethods.label(SalePaymentMethods.mixed),
          'Paiement mixte');
      expect(StockMovementTypes.label(StockMovementTypes.saleCancel),
          'Annulation de vente');
    });
  });
}

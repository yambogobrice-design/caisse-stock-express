import '../../../core/utils/date_ranges.dart';
import 'entities.dart';

abstract class SaleRepository {
  /// Enregistre une vente de façon atomique : vente, lignes, paiements, mouvements
  /// de stock, mise à jour des produits et éventuelle dette sont validés dans
  /// une seule transaction SQLite.
  Future<Sale> createSale(CreateSaleRequest request);

  /// Annule une vente, restaure le stock et met à jour la dette éventuelle.
  Future<void> cancelSale(String saleId, {String? reason});

  Stream<List<Sale>> watchSales(String shopId, {DatePeriod? period, String query = ''});

  Future<Sale?> getSale(String saleId);
  Future<SaleDetails?> getSaleDetails(String saleId);
  Future<List<SaleDetails>> getSalesDetails(String shopId, {DatePeriod? period});
}

import 'entities.dart';

abstract class InventoryRepository {
  /// Historique des mouvements, du plus récent au plus ancien.
  Stream<List<StockMovement>> watchMovements(
    String shopId, {
    String? productId,
    int limit = 200,
  });

  /// Entrée de stock (réapprovisionnement).
  Future<void> recordEntry({
    required String shopId,
    required String productId,
    required int quantity,
    String? note,
  });

  /// Sortie de stock manuelle (casse, perte, usage interne...).
  Future<void> recordExit({
    required String shopId,
    required String productId,
    required int quantity,
    String? note,
  });

  /// Ajustement d'inventaire : fixe la quantité réelle constatée.
  Future<void> adjustStock({
    required String shopId,
    required String productId,
    required int newQuantity,
    String? note,
  });
}

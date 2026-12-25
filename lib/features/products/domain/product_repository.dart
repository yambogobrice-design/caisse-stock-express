import 'entities.dart';

abstract class ProductRepository {
  /// Flux temps réel des produits de la boutique (hors supprimés).
  Stream<List<Product>> watchProducts(
    String shopId, {
    String? categoryId,
    String query = '',
    bool includeArchived = false,
  });

  Stream<List<Category>> watchCategories(String shopId);

  Future<Product?> getProduct(String id);
  Future<List<Product>> getProducts(String shopId, {bool includeArchived = false});

  Future<Product> createProduct({
    required String shopId,
    String? categoryId,
    required String name,
    String? reference,
    String? description,
    String? imagePath,
    required int purchasePrice,
    required int salePrice,
    required int initialStock,
    required int alertThreshold,
  });

  /// Met à jour la fiche produit. Le stock n'est jamais modifié ici : il passe
  /// obligatoirement par un mouvement de stock historisé.
  Future<Product> updateProduct({
    required Product product,
    String? categoryId,
    required String name,
    String? reference,
    String? description,
    String? imagePath,
    required int purchasePrice,
    required int salePrice,
    required int alertThreshold,
  });

  Future<void> setArchived(String productId, bool archived);
  Future<void> deleteProduct(String productId);

  Future<Category> createCategory(String shopId, String name);
  Future<Category> renameCategory(String categoryId, String name);
  Future<void> deleteCategory(String categoryId);
}

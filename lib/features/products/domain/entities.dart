class Category {
  final String id;
  final String shopId;
  final String name;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const Category({
    required this.id,
    required this.shopId,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  Category copyWith({String? name, String? updatedAt}) => Category(
        id: id,
        shopId: shopId,
        name: name ?? this.name,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'name': name,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

enum StockLevel { out, low, ok }

class Product {
  final String id;
  final String shopId;
  final String? categoryId;
  final String name;
  final String? reference;
  final String? description;
  final String? imagePath;
  final int purchasePrice;
  final int salePrice;
  final int stockQty;
  final int alertThreshold;
  final bool archived;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const Product({
    required this.id,
    required this.shopId,
    this.categoryId,
    required this.name,
    this.reference,
    this.description,
    this.imagePath,
    required this.purchasePrice,
    required this.salePrice,
    required this.stockQty,
    required this.alertThreshold,
    required this.archived,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  StockLevel get stockLevel {
    if (stockQty <= 0) return StockLevel.out;
    if (stockQty <= alertThreshold) return StockLevel.low;
    return StockLevel.ok;
  }

  int get stockValue => purchasePrice * stockQty;
  int get margin => salePrice - purchasePrice;

  Product copyWith({
    String? categoryId,
    bool clearCategory = false,
    String? name,
    String? reference,
    bool clearReference = false,
    String? description,
    String? imagePath,
    int? purchasePrice,
    int? salePrice,
    int? stockQty,
    int? alertThreshold,
    bool? archived,
    String? updatedAt,
    String? deletedAt,
  }) =>
      Product(
        id: id,
        shopId: shopId,
        categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
        name: name ?? this.name,
        reference: clearReference ? null : (reference ?? this.reference),
        description: description ?? this.description,
        imagePath: imagePath ?? this.imagePath,
        purchasePrice: purchasePrice ?? this.purchasePrice,
        salePrice: salePrice ?? this.salePrice,
        stockQty: stockQty ?? this.stockQty,
        alertThreshold: alertThreshold ?? this.alertThreshold,
        archived: archived ?? this.archived,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt ?? this.deletedAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'category_id': categoryId,
        'name': name,
        'reference': reference,
        'description': description,
        'image_path': imagePath,
        'purchase_price': purchasePrice,
        'sale_price': salePrice,
        'stock_qty': stockQty,
        'alert_threshold': alertThreshold,
        'archived': archived,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

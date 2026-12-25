class StockMovement {
  final String id;
  final String shopId;
  final String productId;
  final String type;
  final int quantityChange;
  final String? referenceType;
  final String? referenceId;
  final String? note;
  final String createdAt;
  final String updatedAt;

  const StockMovement({
    required this.id,
    required this.shopId,
    required this.productId,
    required this.type,
    required this.quantityChange,
    this.referenceType,
    this.referenceId,
    this.note,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'product_id': productId,
        'type': type,
        'quantity_change': quantityChange,
        'reference_type': referenceType,
        'reference_id': referenceId,
        'note': note,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

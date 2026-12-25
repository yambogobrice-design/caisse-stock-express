class Sale {
  final String id;
  final String shopId;
  final String receiptNumber;
  final String? customerId;
  final String? userId;
  final int subtotal;
  final int discount;
  final int total;
  final int amountPaid;
  final int changeGiven;
  final String paymentMethod;
  final String status;
  final String? note;
  final String saleDate;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const Sale({
    required this.id,
    required this.shopId,
    required this.receiptNumber,
    this.customerId,
    this.userId,
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.amountPaid,
    required this.changeGiven,
    required this.paymentMethod,
    required this.status,
    this.note,
    required this.saleDate,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  bool get isCancelled => status == 'cancelled';
  int get creditAmount => total - amountPaid;

  Sale copyWith({String? status, String? updatedAt, String? note}) => Sale(
        id: id,
        shopId: shopId,
        receiptNumber: receiptNumber,
        customerId: customerId,
        userId: userId,
        subtotal: subtotal,
        discount: discount,
        total: total,
        amountPaid: amountPaid,
        changeGiven: changeGiven,
        paymentMethod: paymentMethod,
        status: status ?? this.status,
        note: note ?? this.note,
        saleDate: saleDate,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'receipt_number': receiptNumber,
        'customer_id': customerId,
        'user_id': userId,
        'subtotal': subtotal,
        'discount': discount,
        'total': total,
        'amount_paid': amountPaid,
        'change_given': changeGiven,
        'payment_method': paymentMethod,
        'status': status,
        'note': note,
        'sale_date': saleDate,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class SaleItem {
  final String id;
  final String shopId;
  final String saleId;
  final String productId;
  final String productName;
  final int quantity;
  final int unitPrice;
  final int purchasePrice;
  final int discount;
  final int lineTotal;
  final String createdAt;
  final String updatedAt;

  const SaleItem({
    required this.id,
    required this.shopId,
    required this.saleId,
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.purchasePrice,
    required this.discount,
    required this.lineTotal,
    required this.createdAt,
    required this.updatedAt,
  });

  int get costTotal => purchasePrice * quantity;

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'sale_id': saleId,
        'product_id': productId,
        'product_name': productName,
        'quantity': quantity,
        'unit_price': unitPrice,
        'purchase_price': purchasePrice,
        'discount': discount,
        'line_total': lineTotal,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class Payment {
  final String id;
  final String shopId;
  final String saleId;
  final String method;
  final int amount;
  final String? reference;
  final String paidAt;
  final String createdAt;
  final String updatedAt;

  const Payment({
    required this.id,
    required this.shopId,
    required this.saleId,
    required this.method,
    required this.amount,
    this.reference,
    required this.paidAt,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'sale_id': saleId,
        'method': method,
        'amount': amount,
        'reference': reference,
        'paid_at': paidAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

/// Ligne du panier avant validation de la vente.
class CartLine {
  final String productId;
  final String productName;
  final int unitPrice;
  final int purchasePrice;
  final int quantity;
  final int discount;
  final int availableStock;

  const CartLine({
    required this.productId,
    required this.productName,
    required this.unitPrice,
    required this.purchasePrice,
    required this.quantity,
    this.discount = 0,
    required this.availableStock,
  });

  int get gross => unitPrice * quantity;
  int get lineTotal => (gross - discount).clamp(0, 1 << 40);

  CartLine copyWith({int? quantity, int? discount}) => CartLine(
        productId: productId,
        productName: productName,
        unitPrice: unitPrice,
        purchasePrice: purchasePrice,
        quantity: quantity ?? this.quantity,
        discount: discount ?? this.discount,
        availableStock: availableStock,
      );
}

class SalePaymentInput {
  final String method;
  final int amount;
  final String? reference;

  const SalePaymentInput({required this.method, required this.amount, this.reference});
}

class CreateSaleRequest {
  final String shopId;
  final String? userId;
  final String? customerId;
  final List<CartLine> lines;
  final int globalDiscount;
  final List<SalePaymentInput> payments;
  final String? note;

  const CreateSaleRequest({
    required this.shopId,
    this.userId,
    this.customerId,
    required this.lines,
    this.globalDiscount = 0,
    this.payments = const [],
    this.note,
  });
}

class SaleDetails {
  final Sale sale;
  final List<SaleItem> items;
  final List<Payment> payments;

  const SaleDetails({required this.sale, required this.items, required this.payments});
}

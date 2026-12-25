class Customer {
  final String id;
  final String shopId;
  final String name;
  final String? phone;
  final String? address;
  final String? note;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const Customer({
    required this.id,
    required this.shopId,
    required this.name,
    this.phone,
    this.address,
    this.note,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'name': name,
        'phone': phone,
        'address': address,
        'note': note,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class Debt {
  final String id;
  final String shopId;
  final String customerId;
  final String? saleId;
  final int principal;
  final int remaining;
  final String status;
  final String? note;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const Debt({
    required this.id,
    required this.shopId,
    required this.customerId,
    this.saleId,
    required this.principal,
    required this.remaining,
    required this.status,
    this.note,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  int get paidAmount => principal - remaining;
  bool get isOpen => status == 'open' && remaining > 0;

  Debt copyWith({int? remaining, String? status, String? updatedAt}) => Debt(
        id: id,
        shopId: shopId,
        customerId: customerId,
        saleId: saleId,
        principal: principal,
        remaining: remaining ?? this.remaining,
        status: status ?? this.status,
        note: note,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'customer_id': customerId,
        'sale_id': saleId,
        'principal': principal,
        'remaining': remaining,
        'status': status,
        'note': note,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class DebtPayment {
  final String id;
  final String shopId;
  final String debtId;
  final int amount;
  final String method;
  final String? note;
  final String paidAt;
  final String createdAt;
  final String updatedAt;

  const DebtPayment({
    required this.id,
    required this.shopId,
    required this.debtId,
    required this.amount,
    required this.method,
    this.note,
    required this.paidAt,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'debt_id': debtId,
        'amount': amount,
        'method': method,
        'note': note,
        'paid_at': paidAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class DebtSummary {
  final int totalPrincipal;
  final int totalRemaining;
  final int totalRepaid;
  final int openDebtsCount;
  final int debtorCount;

  const DebtSummary({
    required this.totalPrincipal,
    required this.totalRemaining,
    required this.totalRepaid,
    required this.openDebtsCount,
    required this.debtorCount,
  });

  static const empty = DebtSummary(
    totalPrincipal: 0,
    totalRemaining: 0,
    totalRepaid: 0,
    openDebtsCount: 0,
    debtorCount: 0,
  );
}

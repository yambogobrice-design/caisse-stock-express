class CashSession {
  final String id;
  final String shopId;
  final String? openedBy;
  final int openingAmount;
  final int? countedAmount;
  final int? expectedAmount;
  final int? differenceAmount;
  final String status;
  final String openedAt;
  final String? closedAt;
  final String? note;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const CashSession({
    required this.id,
    required this.shopId,
    this.openedBy,
    required this.openingAmount,
    this.countedAmount,
    this.expectedAmount,
    this.differenceAmount,
    required this.status,
    required this.openedAt,
    this.closedAt,
    this.note,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  bool get isOpen => status == 'open';

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'opened_by': openedBy,
        'opening_amount': openingAmount,
        'counted_amount': countedAmount,
        'expected_amount': expectedAmount,
        'difference_amount': differenceAmount,
        'status': status,
        'opened_at': openedAt,
        'closed_at': closedAt,
        'note': note,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

/// Synthèse des mouvements d'espèces.
class CashFlow {
  final int salesCash;
  final int saleChange;
  final int debtRepaymentsCash;
  final int otherIncomeCash;
  final int expensesCash;

  const CashFlow({
    required this.salesCash,
    required this.saleChange,
    required this.debtRepaymentsCash,
    required this.otherIncomeCash,
    required this.expensesCash,
  });

  static const empty = CashFlow(
    salesCash: 0,
    saleChange: 0,
    debtRepaymentsCash: 0,
    otherIncomeCash: 0,
    expensesCash: 0,
  );

  int get cashIn => salesCash + debtRepaymentsCash + otherIncomeCash;
  int get cashOut => expensesCash + saleChange;

  /// Variation nette de la caisse sur la période.
  int get net => cashIn - cashOut;
}

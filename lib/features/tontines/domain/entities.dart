class Tontine {
  final String id;
  final String shopId;
  final String name;
  final String? description;
  final int contributionAmount;
  final String frequency;
  final String startDate;
  final String? endDate;
  final String status;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const Tontine({
    required this.id,
    required this.shopId,
    required this.name,
    this.description,
    required this.contributionAmount,
    required this.frequency,
    required this.startDate,
    this.endDate,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  Tontine copyWith({String? status, String? updatedAt, String? endDate}) => Tontine(
        id: id,
        shopId: shopId,
        name: name,
        description: description,
        contributionAmount: contributionAmount,
        frequency: frequency,
        startDate: startDate,
        endDate: endDate ?? this.endDate,
        status: status ?? this.status,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'name': name,
        'description': description,
        'contribution_amount': contributionAmount,
        'frequency': frequency,
        'start_date': startDate,
        'end_date': endDate,
        'status': status,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class TontineMember {
  final String id;
  final String shopId;
  final String tontineId;
  final String name;
  final String? phone;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const TontineMember({
    required this.id,
    required this.shopId,
    required this.tontineId,
    required this.name,
    this.phone,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'tontine_id': tontineId,
        'name': name,
        'phone': phone,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class Contribution {
  final String id;
  final String shopId;
  final String tontineId;
  final String memberId;
  final int amount;
  final String paidAt;
  final String? note;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const Contribution({
    required this.id,
    required this.shopId,
    required this.tontineId,
    required this.memberId,
    required this.amount,
    required this.paidAt,
    this.note,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'tontine_id': tontineId,
        'member_id': memberId,
        'amount': amount,
        'paid_at': paidAt,
        'note': note,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class TontineDistribution {
  final String id;
  final String shopId;
  final String tontineId;
  final String memberId;
  final int amount;
  final String? note;
  final String distributedAt;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  const TontineDistribution({
    required this.id,
    required this.shopId,
    required this.tontineId,
    required this.memberId,
    required this.amount,
    this.note,
    required this.distributedAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'shop_id': shopId,
        'tontine_id': tontineId,
        'member_id': memberId,
        'amount': amount,
        'note': note,
        'distributed_at': distributedAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

/// Situation d'un membre par rapport à ses cotisations attendues.
class MemberDue {
  final TontineMember member;
  final int expected;
  final int paid;
  final int periodsDue;

  const MemberDue({
    required this.member,
    required this.expected,
    required this.paid,
    required this.periodsDue,
  });

  int get lateAmount {
    final diff = expected - paid;
    return diff > 0 ? diff : 0;
  }

  bool get isLate => lateAmount > 0;
}

class TontineStats {
  final int totalCollected;
  final int totalDistributed;
  final int balance;
  final int expectedTotal;
  final int lateTotal;
  final int membersCount;
  final int lateMembersCount;

  const TontineStats({
    required this.totalCollected,
    required this.totalDistributed,
    required this.balance,
    required this.expectedTotal,
    required this.lateTotal,
    required this.membersCount,
    required this.lateMembersCount,
  });
}

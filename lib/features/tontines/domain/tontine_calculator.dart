import '../../../core/utils/formatters.dart';
import 'entities.dart';
import 'tontine_repository.dart';

/// Calculs métier des tontines : périodes attendues, retards, totaux.
/// Fonctions pures pour être testables sans base de données.
class TontineCalculator {
  /// Nombre d'échéances dues entre [from] et [to] (bornes incluses).
  static int periodsDue({
    required DateTime from,
    required DateTime to,
    required String frequency,
  }) {
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day);
    if (end.isBefore(start)) return 0;
    switch (frequency) {
      case 'daily':
        return end.difference(start).inDays + 1;
      case 'weekly':
        return end.difference(start).inDays ~/ 7 + 1;
      case 'monthly':
        var months = (end.year - start.year) * 12 + (end.month - start.month);
        if (end.day < start.day) months -= 1;
        return months + 1;
      default:
        return 0;
    }
  }

  static TontineStats stats({
    required List<TontineMember> members,
    required List<Contribution> contributions,
    required List<TontineDistribution> distributions,
    required List<MemberDue> dues,
  }) {
    final collected = contributions.fold<int>(0, (sum, c) => sum + c.amount);
    final distributed = distributions.fold<int>(0, (sum, d) => sum + d.amount);
    final expected = dues.fold<int>(0, (sum, d) => sum + d.expected);
    final late = dues.fold<int>(0, (sum, d) => sum + d.lateAmount);
    final lateMembers = dues.where((d) => d.isLate).length;
    return TontineStats(
      totalCollected: collected,
      totalDistributed: distributed,
      balance: collected - distributed,
      expectedTotal: expected,
      lateTotal: late,
      membersCount: members.length,
      lateMembersCount: lateMembers,
    );
  }

  /// Construit le rapport d'une tontine à une date donnée.
  static TontineReport buildReport({
    required Tontine tontine,
    required List<TontineMember> members,
    required List<Contribution> contributions,
    required List<TontineDistribution> distributions,
    required DateTime asOf,
  }) {
    final effectiveEnd = tontine.endDate != null
        ? DateTime.parse(tontine.endDate!)
        : null;
    final asOfDate = asOf.isAfter(effectiveEnd ?? asOf) && effectiveEnd != null
        ? effectiveEnd
        : asOf;
    final tontineStart = DateTime.parse(tontine.startDate);

    final dues = <MemberDue>[];
    for (final member in members) {
      final memberStart = DateTime.parse(member.createdAt).toLocal();
      final memberStartDay = DateTime(memberStart.year, memberStart.month, memberStart.day);
      final start = memberStartDay.isAfter(tontineStart) ? memberStartDay : tontineStart;
      final periods = periodsDue(
        from: start,
        to: asOfDate,
        frequency: tontine.frequency,
      );
      final paid = contributions
          .where((c) => c.memberId == member.id)
          .fold<int>(0, (sum, c) => sum + c.amount);
      dues.add(MemberDue(
        member: member,
        expected: periods * tontine.contributionAmount,
        paid: paid,
        periodsDue: periods,
      ));
    }

    return TontineReport(
      tontine: tontine,
      memberDues: dues,
      stats: stats(
        members: members,
        contributions: contributions,
        distributions: distributions,
        dues: dues,
      ),
      contributions: contributions,
      distributions: distributions,
    );
  }
}

/// Formate une date ISO de tontine (`yyyy-MM-dd`).
String formatTontineDate(DateTime date) => formatDateOnly(date);

import 'entities.dart';

abstract class TontineRepository {
  Stream<List<Tontine>> watchTontines(String shopId);
  Future<Tontine?> getTontine(String tontineId);

  Future<Tontine> createTontine({
    required String shopId,
    required String name,
    String? description,
    required int contributionAmount,
    required String frequency,
    required DateTime startDate,
    DateTime? endDate,
  });

  Future<Tontine> updateTontine({
    required Tontine tontine,
    required String name,
    String? description,
    required int contributionAmount,
    required String frequency,
    required DateTime startDate,
    DateTime? endDate,
  });

  Future<void> closeTontine(String tontineId);
  Future<void> deleteTontine(String tontineId);

  Stream<List<TontineMember>> watchMembers(String tontineId);
  Future<TontineMember> addMember({
    required String shopId,
    required String tontineId,
    required String name,
    String? phone,
  });
  Future<void> removeMember(String memberId);

  Stream<List<Contribution>> watchContributions(String tontineId);
  Future<Contribution> addContribution({
    required String shopId,
    required String tontineId,
    required String memberId,
    required int amount,
    required DateTime paidAt,
    String? note,
  });
  Future<void> deleteContribution(String contributionId);

  Stream<List<TontineDistribution>> watchDistributions(String tontineId);
  Future<TontineDistribution> addDistribution({
    required String shopId,
    required String tontineId,
    required String memberId,
    required int amount,
    required DateTime distributedAt,
    String? note,
  });
  Future<void> deleteDistribution(String distributionId);

  /// Rapport financier complet d'une tontine (calculs métier réels).
  Future<TontineReport> getReport(String tontineId, {DateTime? asOf});
}

class TontineReport {
  final Tontine tontine;
  final List<MemberDue> memberDues;
  final TontineStats stats;
  final List<Contribution> contributions;
  final List<TontineDistribution> distributions;

  const TontineReport({
    required this.tontine,
    required this.memberDues,
    required this.stats,
    required this.contributions,
    required this.distributions,
  });
}

import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/mappers.dart';
import '../../../core/database/sync_writer.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/id_generator.dart';
import '../../../core/utils/date_ranges.dart';
import '../../../core/utils/formatters.dart';
import '../domain/entities.dart' as d;
import '../domain/tontine_calculator.dart';
import '../domain/tontine_repository.dart';

class TontineRepositoryImpl implements TontineRepository {
  final AppDatabase _db;
  final SyncEnqueuer _sync;

  TontineRepositoryImpl(this._db, this._sync);

  @override
  Stream<List<d.Tontine>> watchTontines(String shopId) {
    return (_db.select(_db.tontines)
          ..where((t) => t.shopId.equals(shopId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch()
        .map((rows) => rows.map((row) => row.toEntity()).toList());
  }

  @override
  Future<d.Tontine?> getTontine(String tontineId) async {
    final row = await (_db.select(_db.tontines)
          ..where((t) => t.id.equals(tontineId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    return row?.toEntity();
  }

  @override
  Future<d.Tontine> createTontine({
    required String shopId,
    required String name,
    String? description,
    required int contributionAmount,
    required String frequency,
    required DateTime startDate,
    DateTime? endDate,
  }) async {
    final cleanName = name.trim();
    _validate(cleanName, contributionAmount, frequency, startDate, endDate);
    final now = toIsoUtc(DateTime.now());
    final tontine = d.Tontine(
      id: IdGenerator.newId(),
      shopId: shopId,
      name: cleanName,
      description: _clean(description),
      contributionAmount: contributionAmount,
      frequency: frequency,
      startDate: formatDateOnly(startDate),
      endDate: endDate == null ? null : formatDateOnly(endDate),
      status: TontineStatus.active,
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await _db.into(_db.tontines).insert(TontinesCompanion.insert(
            id: tontine.id,
            shopId: shopId,
            name: tontine.name,
            description: Value(tontine.description),
            contributionAmount: tontine.contributionAmount,
            frequency: tontine.frequency,
            startDate: tontine.startDate,
            endDate: Value(tontine.endDate),
            status: tontine.status,
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.tontine,
        entityId: tontine.id,
        shopId: shopId,
        payload: tontine.toJson(),
      );
    });
    return tontine;
  }

  @override
  Future<d.Tontine> updateTontine({
    required d.Tontine tontine,
    required String name,
    String? description,
    required int contributionAmount,
    required String frequency,
    required DateTime startDate,
    DateTime? endDate,
  }) async {
    final cleanName = name.trim();
    _validate(cleanName, contributionAmount, frequency, startDate, endDate);
    final now = toIsoUtc(DateTime.now());
    final updated = d.Tontine(
      id: tontine.id,
      shopId: tontine.shopId,
      name: cleanName,
      description: _clean(description),
      contributionAmount: contributionAmount,
      frequency: frequency,
      startDate: formatDateOnly(startDate),
      endDate: endDate == null ? null : formatDateOnly(endDate),
      status: tontine.status,
      createdAt: tontine.createdAt,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await (_db.update(_db.tontines)..where((t) => t.id.equals(tontine.id))).write(
        TontinesCompanion(
          name: Value(updated.name),
          description: Value(updated.description),
          contributionAmount: Value(updated.contributionAmount),
          frequency: Value(updated.frequency),
          startDate: Value(updated.startDate),
          endDate: Value(updated.endDate),
          updatedAt: Value(now),
        ),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.tontine,
        entityId: updated.id,
        shopId: updated.shopId,
        payload: updated.toJson(),
      );
    });
    return updated;
  }

  @override
  Future<void> closeTontine(String tontineId) async {
    final tontine = await getTontine(tontineId);
    if (tontine == null) throw const NotFoundFailure('Tontine introuvable.');
    if (tontine.status == TontineStatus.closed) return;
    final now = toIsoUtc(DateTime.now());
    final updated = tontine.copyWith(status: TontineStatus.closed, updatedAt: now);
    await _db.transaction(() async {
      await (_db.update(_db.tontines)..where((t) => t.id.equals(tontineId))).write(
        TontinesCompanion(
          status: const Value(TontineStatus.closed),
          updatedAt: Value(now),
        ),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.tontine,
        entityId: tontineId,
        shopId: tontine.shopId,
        payload: updated.toJson(),
      );
    });
  }

  @override
  Future<void> deleteTontine(String tontineId) async {
    final tontine = await getTontine(tontineId);
    if (tontine == null) throw const NotFoundFailure('Tontine introuvable.');
    final now = toIsoUtc(DateTime.now());
    final deleted = d.Tontine(
      id: tontine.id,
      shopId: tontine.shopId,
      name: tontine.name,
      description: tontine.description,
      contributionAmount: tontine.contributionAmount,
      frequency: tontine.frequency,
      startDate: tontine.startDate,
      endDate: tontine.endDate,
      status: tontine.status,
      createdAt: tontine.createdAt,
      updatedAt: now,
      deletedAt: now,
    );
    await _db.transaction(() async {
      await (_db.update(_db.tontines)..where((t) => t.id.equals(tontineId))).write(
        TontinesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.tontine,
        entityId: tontineId,
        shopId: tontine.shopId,
        payload: deleted.toJson(),
      );
    });
  }

  @override
  Stream<List<d.TontineMember>> watchMembers(String tontineId) {
    return (_db.select(_db.tontineMembers)
          ..where((t) => t.tontineId.equals(tontineId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .watch()
        .map((rows) => rows.map((row) => row.toEntity()).toList());
  }

  @override
  Future<d.TontineMember> addMember({
    required String shopId,
    required String tontineId,
    required String name,
    String? phone,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const ValidationFailure('Le nom du membre est obligatoire.');
    }
    final tontine = await getTontine(tontineId);
    if (tontine == null) throw const NotFoundFailure('Tontine introuvable.');
    final now = toIsoUtc(DateTime.now());
    final member = d.TontineMember(
      id: IdGenerator.newId(),
      shopId: shopId,
      tontineId: tontineId,
      name: cleanName,
      phone: _clean(phone),
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await _db.into(_db.tontineMembers).insert(TontineMembersCompanion.insert(
            id: member.id,
            shopId: shopId,
            tontineId: tontineId,
            name: cleanName,
            phone: Value(member.phone),
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.tontineMember,
        entityId: member.id,
        shopId: shopId,
        payload: member.toJson(),
      );
    });
    return member;
  }

  @override
  Future<void> removeMember(String memberId) async {
    final row = await (_db.select(_db.tontineMembers)
          ..where((t) => t.id.equals(memberId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) throw const NotFoundFailure('Membre introuvable.');
    final now = toIsoUtc(DateTime.now());
    final deleted = d.TontineMember(
      id: row.id,
      shopId: row.shopId,
      tontineId: row.tontineId,
      name: row.name,
      phone: row.phone,
      createdAt: row.createdAt,
      updatedAt: now,
      deletedAt: now,
    );
    await _db.transaction(() async {
      await (_db.update(_db.tontineMembers)..where((t) => t.id.equals(memberId))).write(
        TontineMembersCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.tontineMember,
        entityId: memberId,
        shopId: row.shopId,
        payload: deleted.toJson(),
      );
    });
  }

  @override
  Stream<List<d.Contribution>> watchContributions(String tontineId) {
    return (_db.select(_db.contributions)
          ..where((t) => t.tontineId.equals(tontineId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.paidAt)]))
        .watch()
        .map((rows) => rows.map((row) => row.toEntity()).toList());
  }

  @override
  Future<d.Contribution> addContribution({
    required String shopId,
    required String tontineId,
    required String memberId,
    required int amount,
    required DateTime paidAt,
    String? note,
  }) async {
    if (amount <= 0) {
      throw const ValidationFailure('Le montant de la cotisation doit être supérieur à 0.');
    }
    final tontine = await getTontine(tontineId);
    if (tontine == null) throw const NotFoundFailure('Tontine introuvable.');
    if (tontine.status == TontineStatus.closed) {
      throw const ValidationFailure('Cette tontine est clôturée.');
    }
    final member = await _getMember(tontineId, memberId);
    if (member == null) {
      throw const ValidationFailure('Le membre sélectionné n’appartient pas à cette tontine.');
    }
    final now = toIsoUtc(DateTime.now());
    final contribution = d.Contribution(
      id: IdGenerator.newId(),
      shopId: shopId,
      tontineId: tontineId,
      memberId: memberId,
      amount: amount,
      paidAt: toIsoUtc(paidAt),
      note: _clean(note),
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await _db.into(_db.contributions).insert(ContributionsCompanion.insert(
            id: contribution.id,
            shopId: shopId,
            tontineId: tontineId,
            memberId: memberId,
            amount: amount,
            paidAt: contribution.paidAt,
            note: Value(contribution.note),
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.contribution,
        entityId: contribution.id,
        shopId: shopId,
        payload: contribution.toJson(),
      );
    });
    return contribution;
  }

  @override
  Future<void> deleteContribution(String contributionId) async {
    final row = await (_db.select(_db.contributions)
          ..where((t) => t.id.equals(contributionId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) throw const NotFoundFailure('Cotisation introuvable.');
    final now = toIsoUtc(DateTime.now());
    final deleted = d.Contribution(
      id: row.id,
      shopId: row.shopId,
      tontineId: row.tontineId,
      memberId: row.memberId,
      amount: row.amount,
      paidAt: row.paidAt,
      note: row.note,
      createdAt: row.createdAt,
      updatedAt: now,
      deletedAt: now,
    );
    await _db.transaction(() async {
      await (_db.update(_db.contributions)..where((t) => t.id.equals(contributionId)))
          .write(ContributionsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.contribution,
        entityId: contributionId,
        shopId: row.shopId,
        payload: deleted.toJson(),
      );
    });
  }

  @override
  Stream<List<d.TontineDistribution>> watchDistributions(String tontineId) {
    return (_db.select(_db.tontineDistributions)
          ..where((t) => t.tontineId.equals(tontineId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.distributedAt)]))
        .watch()
        .map((rows) =>
            rows.map((row) => row.toEntity()).toList());
  }

  @override
  Future<d.TontineDistribution> addDistribution({
    required String shopId,
    required String tontineId,
    required String memberId,
    required int amount,
    required DateTime distributedAt,
    String? note,
  }) async {
    if (amount <= 0) {
      throw const ValidationFailure('Le montant de la distribution doit être supérieur à 0.');
    }
    final tontine = await getTontine(tontineId);
    if (tontine == null) throw const NotFoundFailure('Tontine introuvable.');
    final member = await _getMember(tontineId, memberId);
    if (member == null) {
      throw const ValidationFailure('Le membre sélectionné n’appartient pas à cette tontine.');
    }
    final collected = await _sumContributions(tontineId);
    final distributed = await _sumDistributions(tontineId);
    final balance = collected - distributed;
    if (amount > balance) {
      throw ValidationFailure(
        'Solde de la tontine insuffisant (disponible : ${formatMoney(balance)}).',
      );
    }
    final now = toIsoUtc(DateTime.now());
    final distribution = d.TontineDistribution(
      id: IdGenerator.newId(),
      shopId: shopId,
      tontineId: tontineId,
      memberId: memberId,
      amount: amount,
      note: _clean(note),
      distributedAt: toIsoUtc(distributedAt),
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await _db.into(_db.tontineDistributions).insert(
            TontineDistributionsCompanion.insert(
              id: distribution.id,
              shopId: shopId,
              tontineId: tontineId,
              memberId: memberId,
              amount: amount,
              note: Value(distribution.note),
              distributedAt: distribution.distributedAt,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.tontineDistribution,
        entityId: distribution.id,
        shopId: shopId,
        payload: distribution.toJson(),
      );
    });
    return distribution;
  }

  @override
  Future<void> deleteDistribution(String distributionId) async {
    final row = await (_db.select(_db.tontineDistributions)
          ..where((t) => t.id.equals(distributionId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) throw const NotFoundFailure('Distribution introuvable.');
    final now = toIsoUtc(DateTime.now());
    final deleted = d.TontineDistribution(
      id: row.id,
      shopId: row.shopId,
      tontineId: row.tontineId,
      memberId: row.memberId,
      amount: row.amount,
      note: row.note,
      distributedAt: row.distributedAt,
      createdAt: row.createdAt,
      updatedAt: now,
      deletedAt: now,
    );
    await _db.transaction(() async {
      await (_db.update(_db.tontineDistributions)
            ..where((t) => t.id.equals(distributionId)))
          .write(
        TontineDistributionsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.tontineDistribution,
        entityId: distributionId,
        shopId: row.shopId,
        payload: deleted.toJson(),
      );
    });
  }

  @override
  Future<TontineReport> getReport(String tontineId, {DateTime? asOf}) async {
    final tontine = await getTontine(tontineId);
    if (tontine == null) throw const NotFoundFailure('Tontine introuvable.');
    final memberRows = await (_db.select(_db.tontineMembers)
          ..where((t) => t.tontineId.equals(tontineId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
    final contributionRows = await (_db.select(_db.contributions)
          ..where((t) => t.tontineId.equals(tontineId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.paidAt)]))
        .get();
    final distributionRows = await (_db.select(_db.tontineDistributions)
          ..where((t) => t.tontineId.equals(tontineId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.distributedAt)]))
        .get();
    return TontineCalculator.buildReport(
      tontine: tontine,
      members: memberRows.map((r) => r.toEntity()).toList(),
      contributions: contributionRows.map((r) => r.toEntity()).toList(),
      distributions:
          distributionRows.map((r) => r.toEntity()).toList(),
      asOf: asOf ?? DateTime.now(),
    );
  }

  Future<d.TontineMember?> _getMember(String tontineId, String memberId) async {
    final row = await (_db.select(_db.tontineMembers)
          ..where((t) =>
              t.id.equals(memberId) &
              t.tontineId.equals(tontineId) &
              t.deletedAt.isNull()))
        .getSingleOrNull();
    return row?.toEntity();
  }

  Future<int> _sumContributions(String tontineId) async {
    final row = await _db.customSelect(
      'SELECT COALESCE(SUM(amount), 0) AS total FROM contributions WHERE tontine_id = ? AND deleted_at IS NULL',
      variables: [Variable.withString(tontineId)],
    ).getSingle();
    return row.read<int>('total');
  }

  Future<int> _sumDistributions(String tontineId) async {
    final row = await _db.customSelect(
      'SELECT COALESCE(SUM(amount), 0) AS total FROM tontine_distributions WHERE tontine_id = ? AND deleted_at IS NULL',
      variables: [Variable.withString(tontineId)],
    ).getSingle();
    return row.read<int>('total');
  }

  void _validate(
    String name,
    int contributionAmount,
    String frequency,
    DateTime startDate,
    DateTime? endDate,
  ) {
    if (name.isEmpty) {
      throw const ValidationFailure('Le nom de la tontine est obligatoire.');
    }
    if (contributionAmount <= 0) {
      throw const ValidationFailure('Le montant de la cotisation doit être supérieur à 0.');
    }
    if (!TontineFrequencies.all.contains(frequency)) {
      throw const ValidationFailure('Fréquence de cotisation invalide.');
    }
    if (endDate != null && endDate.isBefore(startDate)) {
      throw const ValidationFailure('La date de fin doit être postérieure à la date de début.');
    }
  }

  String? _clean(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}

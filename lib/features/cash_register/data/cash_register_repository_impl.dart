import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart' hide CashSession;
import '../../../core/database/mappers.dart';
import '../../../core/database/sync_writer.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/id_generator.dart';
import '../../../core/utils/date_ranges.dart';
import '../domain/cash_register_repository.dart';
import '../domain/entities.dart';

class CashRegisterRepositoryImpl implements CashRegisterRepository {
  final AppDatabase _db;
  final SyncEnqueuer _sync;

  CashRegisterRepositoryImpl(this._db, this._sync);

  @override
  Stream<CashSession?> watchOpenSession(String shopId) {
    return (_db.select(_db.cashSessions)
          ..where((t) =>
              t.shopId.equals(shopId) &
              t.status.equals('open') &
              t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.openedAt)])
          ..limit(1))
        .watchSingleOrNull()
        .map((row) => row?.toEntity());
  }

  @override
  Stream<List<CashSession>> watchSessions(String shopId) {
    return (_db.select(_db.cashSessions)
          ..where((t) => t.shopId.equals(shopId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.openedAt)]))
        .watch()
        .map((rows) => rows.map((row) => row.toEntity()).toList());
  }

  @override
  Future<CashSession> openSession({
    required String shopId,
    required int openingAmount,
    String? userId,
  }) async {
    if (openingAmount < 0) {
      throw const ValidationFailure('Le fond de caisse ne peut pas être négatif.');
    }
    final existing = await (_db.select(_db.cashSessions)
          ..where((t) =>
              t.shopId.equals(shopId) &
              t.status.equals('open') &
              t.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
    if (existing != null) {
      throw const ValidationFailure('Une session de caisse est déjà ouverte.');
    }
    final now = toIsoUtc(DateTime.now());
    final session = CashSession(
      id: IdGenerator.newId(),
      shopId: shopId,
      openedBy: userId,
      openingAmount: openingAmount,
      status: 'open',
      openedAt: now,
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await _db.into(_db.cashSessions).insert(CashSessionsCompanion.insert(
            id: session.id,
            shopId: shopId,
            openedBy: Value(userId),
            openingAmount: openingAmount,
            status: 'open',
            openedAt: now,
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.cashSession,
        entityId: session.id,
        shopId: shopId,
        payload: session.toJson(),
      );
    });
    return session;
  }

  @override
  Future<CashSession> closeSession({
    required String sessionId,
    required int countedAmount,
    String? note,
  }) async {
    if (countedAmount < 0) {
      throw const ValidationFailure('Le montant compté ne peut pas être négatif.');
    }
    final row = await (_db.select(_db.cashSessions)
          ..where((t) => t.id.equals(sessionId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) throw const NotFoundFailure('Session de caisse introuvable.');
    if (row.status != 'open') {
      throw const ValidationFailure('Cette session de caisse est déjà clôturée.');
    }
    final session = row.toEntity();
    final now = DateTime.now();
    final expected = await expectedInSession(session, asOf: now);
    final difference = countedAmount - expected;
    final closedAt = toIsoUtc(now);
    final closed = CashSession(
      id: session.id,
      shopId: session.shopId,
      openedBy: session.openedBy,
      openingAmount: session.openingAmount,
      countedAmount: countedAmount,
      expectedAmount: expected,
      differenceAmount: difference,
      status: 'closed',
      openedAt: session.openedAt,
      closedAt: closedAt,
      note: _clean(note),
      createdAt: session.createdAt,
      updatedAt: closedAt,
    );
    await _db.transaction(() async {
      await (_db.update(_db.cashSessions)..where((t) => t.id.equals(sessionId))).write(
        CashSessionsCompanion(
          status: const Value('closed'),
          countedAmount: Value(countedAmount),
          expectedAmount: Value(expected),
          differenceAmount: Value(difference),
          closedAt: Value(closedAt),
          note: Value(closed.note),
          updatedAt: Value(closedAt),
        ),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.cashSession,
        entityId: sessionId,
        shopId: session.shopId,
        payload: closed.toJson(),
      );
    });
    return closed;
  }

  @override
  Future<CashFlow> getCashFlow(
    String shopId, {
    required DateTime from,
    required DateTime to,
  }) async {
    final row = await _db.customSelect(
      _flowSql,
      variables: _flowVariables(shopId, toIsoUtc(from), toIsoUtc(to)),
    ).getSingle();
    return _mapFlow(row);
  }

  String get _flowSql => '''
SELECT
  (SELECT COALESCE(SUM(p.amount), 0) FROM payments p
     INNER JOIN sales s ON s.id = p.sale_id
     WHERE p.shop_id = ? AND p.method = 'cash' AND s.status = 'completed'
       AND s.deleted_at IS NULL AND p.paid_at >= ? AND p.paid_at < ?) AS sales_cash,
  (SELECT COALESCE(SUM(s.change_given), 0) FROM sales s
     WHERE s.shop_id = ? AND s.status = 'completed' AND s.deleted_at IS NULL
       AND s.sale_date >= ? AND s.sale_date < ?) AS sale_change,
  (SELECT COALESCE(SUM(dp.amount), 0) FROM debt_payments dp
     WHERE dp.shop_id = ? AND dp.method = 'cash'
       AND dp.paid_at >= ? AND dp.paid_at < ?) AS debt_cash,
  (SELECT COALESCE(SUM(i.amount), 0) FROM income_transactions i
     WHERE i.shop_id = ? AND i.method = 'cash' AND i.deleted_at IS NULL
       AND i.received_at >= ? AND i.received_at < ?) AS income_cash,
  (SELECT COALESCE(SUM(e.amount), 0) FROM expenses e
     WHERE e.shop_id = ? AND e.method = 'cash' AND e.deleted_at IS NULL
       AND e.spent_at >= ? AND e.spent_at < ?) AS expenses_cash
''';

  List<Variable<Object>> _flowVariables(String shopId, String fromIso, String toIso) {
    final vars = <Variable<Object>>[];
    for (var i = 0; i < 5; i++) {
      vars
        ..add(Variable.withString(shopId))
        ..add(Variable.withString(fromIso))
        ..add(Variable.withString(toIso));
    }
    return vars;
  }

  CashFlow _mapFlow(QueryRow row) => CashFlow(
        salesCash: row.read<int>('sales_cash'),
        saleChange: row.read<int>('sale_change'),
        debtRepaymentsCash: row.read<int>('debt_cash'),
        otherIncomeCash: row.read<int>('income_cash'),
        expensesCash: row.read<int>('expenses_cash'),
      );

  @override
  Future<int> getGlobalBalance(String shopId) async {
    final flow = await getCashFlow(
      shopId,
      from: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      to: DateTime.now().add(const Duration(days: 1)),
    );
    return flow.net;
  }

  @override
  Future<int> expectedInSession(CashSession session, {DateTime? asOf}) async {
    final end = (asOf ?? DateTime.now()).add(const Duration(milliseconds: 1));
    final flow = await getCashFlow(
      session.shopId,
      from: DateTime.parse(session.openedAt),
      to: end,
    );
    return session.openingAmount + flow.net;
  }

  String? _clean(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}

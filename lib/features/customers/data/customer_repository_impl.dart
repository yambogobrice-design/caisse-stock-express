import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/mappers.dart';
import '../../../core/database/sync_writer.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/id_generator.dart';
import '../../../core/utils/date_ranges.dart';
import '../domain/customer_repository.dart';
import '../domain/entities.dart' as d;

class CustomerRepositoryImpl implements CustomerRepository {
  final AppDatabase _db;
  final SyncEnqueuer _sync;

  CustomerRepositoryImpl(this._db, this._sync);

  @override
  Stream<List<d.Customer>> watchCustomers(String shopId, {String query = ''}) {
    final where = StringBuffer('shop_id = ? AND deleted_at IS NULL');
    final variables = <Variable<Object>>[Variable.withString(shopId)];
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      where.write(
          " AND (lower(name) LIKE ? ESCAPE '\\' OR lower(COALESCE(phone, '')) LIKE ? ESCAPE '\\')");
      final pattern = '%${q.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
      variables..add(Variable.withString(pattern))..add(Variable.withString(pattern));
    }
    return _db
        .customSelect(
          'SELECT * FROM customers WHERE $where ORDER BY name COLLATE NOCASE',
          variables: variables,
          readsFrom: {_db.customers},
        )
        .watch()
        .map((rows) =>
            rows.map((row) => _db.customers.map(row.data).toEntity()).toList());
  }

  @override
  Future<List<d.Customer>> getCustomers(String shopId, {String query = ''}) async {
    final where = StringBuffer('shop_id = ? AND deleted_at IS NULL');
    final variables = <Variable<Object>>[Variable.withString(shopId)];
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      where.write(
          " AND (lower(name) LIKE ? ESCAPE '\\' OR lower(COALESCE(phone, '')) LIKE ? ESCAPE '\\')");
      final pattern =
          '%${q.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
      variables
        ..add(Variable.withString(pattern))
        ..add(Variable.withString(pattern));
    }
    final rows = await _db
        .customSelect(
          'SELECT * FROM customers WHERE $where ORDER BY name COLLATE NOCASE',
          variables: variables,
        )
        .get();
    return rows
        .map((row) => _db.customers.map(row.data).toEntity())
        .toList();
  }

  @override
  Future<d.Customer?> getCustomer(String customerId) async {
    final row = await (_db.select(_db.customers)
          ..where((t) => t.id.equals(customerId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    return row?.toEntity();
  }

  @override
  Future<d.Customer> createCustomer({
    required String shopId,
    required String name,
    String? phone,
    String? address,
    String? note,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const ValidationFailure('Le nom du client est obligatoire.');
    }
    final now = toIsoUtc(DateTime.now());
    final customer = d.Customer(
      id: IdGenerator.newId(),
      shopId: shopId,
      name: cleanName,
      phone: _clean(phone),
      address: _clean(address),
      note: _clean(note),
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await _db.into(_db.customers).insert(CustomersCompanion.insert(
            id: customer.id,
            shopId: shopId,
            name: cleanName,
            phone: Value(customer.phone),
            address: Value(customer.address),
            note: Value(customer.note),
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueueUpsert(
        entityType: EntityTypes.customer,
        entityId: customer.id,
        shopId: shopId,
        payload: customer.toJson(),
      );
    });
    return customer;
  }

  @override
  Future<void> updateCustomer({
    required d.Customer customer,
    required String name,
    String? phone,
    String? address,
    String? note,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const ValidationFailure('Le nom du client est obligatoire.');
    }
    final now = toIsoUtc(DateTime.now());
    final updated = d.Customer(
      id: customer.id,
      shopId: customer.shopId,
      name: cleanName,
      phone: _clean(phone),
      address: _clean(address),
      note: _clean(note),
      createdAt: customer.createdAt,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await (_db.update(_db.customers)..where((t) => t.id.equals(customer.id))).write(
        CustomersCompanion(
          name: Value(cleanName),
          phone: Value(updated.phone),
          address: Value(updated.address),
          note: Value(updated.note),
          updatedAt: Value(now),
        ),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.customer,
        entityId: updated.id,
        shopId: updated.shopId,
        payload: updated.toJson(),
      );
    });
  }

  @override
  Future<void> deleteCustomer(String customerId) async {
    final customer = await getCustomer(customerId);
    if (customer == null) throw const NotFoundFailure('Client introuvable.');
    final openDebt = await (_db.select(_db.debts)
          ..where((t) =>
              t.customerId.equals(customerId) &
              t.deletedAt.isNull() &
              t.status.equals(DebtStatus.open) &
              t.remaining.isBiggerThanValue(0))
          ..limit(1))
        .getSingleOrNull();
    if (openDebt != null) {
      throw const ValidationFailure(
        'Ce client a des crédits en cours. Enregistrez ses remboursements avant de le supprimer.',
      );
    }
    final now = toIsoUtc(DateTime.now());
    final deleted = d.Customer(
      id: customer.id,
      shopId: customer.shopId,
      name: customer.name,
      phone: customer.phone,
      address: customer.address,
      note: customer.note,
      createdAt: customer.createdAt,
      updatedAt: now,
      deletedAt: now,
    );
    await _db.transaction(() async {
      await (_db.update(_db.customers)..where((t) => t.id.equals(customerId))).write(
        CustomersCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      await _sync.enqueueUpsert(
        entityType: EntityTypes.customer,
        entityId: deleted.id,
        shopId: deleted.shopId,
        payload: deleted.toJson(),
      );
    });
  }

  String? _clean(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}

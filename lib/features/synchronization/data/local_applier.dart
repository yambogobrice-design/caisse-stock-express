import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/sync_writer.dart';

/// Applique les enregistrements distants dans la base SQLite locale.
///
/// L'écriture se fait par SQL paramétré avec une liste blanche de tables et de
/// colonnes : aucun identifiant SQL ne provient des données reçues.
class LocalApplier {
  final AppDatabase db;

  LocalApplier(this.db);

  String? _tableFor(String entityType) {
    final table = syncTableNames[entityType];
    if (table == null || !syncTableColumns.containsKey(table)) return null;
    return table;
  }

  Future<String?> getLocalUpdatedAt(String entityType, String entityId) async {
    final table = _tableFor(entityType);
    if (table == null) return null;
    final rows = await db.customSelect(
      'SELECT updated_at FROM "$table" WHERE id = ? LIMIT 1',
      variables: [Variable.withString(entityId)],
    ).get();
    if (rows.isEmpty) return null;
    return rows.first.read<String?>('updated_at');
  }

  Future<bool> existsLocally(String entityType, String entityId) async {
    final updatedAt = await getLocalUpdatedAt(entityType, entityId);
    return updatedAt != null;
  }

  /// Insère ou met à jour l'enregistrement. Retourne `true` si appliqué.
  Future<bool> applyRemoteRecord(String entityType, Map<String, dynamic> record) async {
    final table = _tableFor(entityType);
    if (table == null) return false;
    final allowed = syncTableColumns[table]!;
    final id = record['id'];
    if (id is! String || id.isEmpty) return false;

    final columns = <String>[];
    final values = <Object?>[];
    for (final key in allowed) {
      if (!record.containsKey(key)) continue;
      columns.add(key);
      values.add(_normalize(key, record[key]));
    }
    if (!columns.contains('id')) return false;

    final quotedTable = '"$table"';
    final quotedColumns = columns.map((c) => '"$c"').join(', ');
    final placeholders = List.filled(columns.length, '?').join(', ');
    final updateColumns = columns.where((c) => c != 'id').toList();
    final conflictClause = updateColumns.isEmpty
        ? 'DO NOTHING'
        : 'DO UPDATE SET ${updateColumns.map((c) => '"$c" = excluded."$c"').join(', ')}';

    await db.customStatement(
      'INSERT INTO $quotedTable ($quotedColumns) VALUES ($placeholders) '
      'ON CONFLICT(id) $conflictClause',
      values,
    );
    return true;
  }

  /// Canonicalise les valeurs pour un stockage homogène :
  /// - les dates deviennent des ISO-8601 UTC canoniques ;
  /// - les booléens PostgreSQL deviennent 0/1 pour SQLite.
  Object? _normalize(String column, Object? value) {
    if (value == null) return null;
    if (value is bool) return value ? 1 : 0;
    if (value is String && _isTimestampColumn(column)) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed.toUtc().toIso8601String();
    }
    if (value is num) return value.toInt();
    return value;
  }

  bool _isTimestampColumn(String column) =>
      column == 'updated_at' ||
      column == 'created_at' ||
      column == 'deleted_at' ||
      column == 'sale_date' ||
      column == 'paid_at' ||
      column == 'spent_at' ||
      column == 'received_at' ||
      column == 'opened_at' ||
      column == 'closed_at' ||
      column == 'distributed_at';
}

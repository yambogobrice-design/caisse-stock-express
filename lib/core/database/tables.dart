import 'package:drift/drift.dart';

/// Définition des tables SQLite (Drift).
///
/// Conventions :
/// - Les identifiants sont des UUID (TEXT) générés côté client afin de permettre
///   une synchronisation idempotente avec Supabase.
/// - Les dates sont stockées en TEXT ISO-8601 UTC (tri lexicographique fiable).
/// - Les montants sont des entiers en FCFA (pas de décimales).
/// - Les suppressions sont logiques (`deleted_at`) pour être propagées au serveur.

class Profiles extends Table {
  TextColumn get id => text()();
  TextColumn get fullName => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get email => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Comptes locaux utilisés lorsque Supabase n'est pas configuré (mode hors-ligne autonome).
class LocalAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get email => text().unique()();
  TextColumn get passwordHash => text()();
  TextColumn get salt => text()();
  TextColumn get fullName => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

class Shops extends Table {
  TextColumn get id => text()();
  TextColumn get ownerId => text()();
  TextColumn get name => text()();
  TextColumn get address => text().nullable()();
  TextColumn get phone => text().nullable()();
  TextColumn get currency => text().withDefault(const Constant('FCFA'))();
  BoolColumn get allowNegativeStock =>
      boolean().withDefault(const Constant(false))();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class ShopMembers extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get userId => text()();
  TextColumn get role => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get name => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Products extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get name => text()();
  TextColumn get reference => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get imagePath => text().nullable()();
  IntColumn get purchasePrice => integer().withDefault(const Constant(0))();
  IntColumn get salePrice => integer().withDefault(const Constant(0))();
  IntColumn get stockQty => integer().withDefault(const Constant(0))();
  IntColumn get alertThreshold => integer().withDefault(const Constant(5))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class StockMovements extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get productId => text()();

  /// in, out, sale, sale_cancel, adjustment, initial
  TextColumn get type => text()();
  IntColumn get quantityChange => integer()();
  TextColumn get referenceType => text().nullable()();
  TextColumn get referenceId => text().nullable()();
  TextColumn get note => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

class Sales extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get receiptNumber => text()();
  TextColumn get customerId => text().nullable()();
  TextColumn get userId => text().nullable()();
  IntColumn get subtotal => integer()();
  IntColumn get discount => integer().withDefault(const Constant(0))();
  IntColumn get total => integer()();
  IntColumn get amountPaid => integer().withDefault(const Constant(0))();
  IntColumn get changeGiven => integer().withDefault(const Constant(0))();

  /// cash, mobile_money, credit, mixed
  TextColumn get paymentMethod => text()();

  /// completed, cancelled
  TextColumn get status => text()();
  TextColumn get note => text().nullable()();
  TextColumn get saleDate => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class SaleItems extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get saleId => text()();
  TextColumn get productId => text()();
  TextColumn get productName => text()();
  IntColumn get quantity => integer()();
  IntColumn get unitPrice => integer()();
  IntColumn get purchasePrice => integer()();
  IntColumn get discount => integer().withDefault(const Constant(0))();
  IntColumn get lineTotal => integer()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

class Payments extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get saleId => text()();

  /// cash, mobile_money
  TextColumn get method => text()();
  IntColumn get amount => integer()();
  TextColumn get reference => text().nullable()();
  TextColumn get paidAt => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

class Customers extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get address => text().nullable()();
  TextColumn get note => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Debts extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get customerId => text()();
  TextColumn get saleId => text().nullable()();
  IntColumn get principal => integer()();
  IntColumn get remaining => integer()();

  /// open, paid, cancelled
  TextColumn get status => text()();
  TextColumn get note => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class DebtPayments extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get debtId => text()();
  IntColumn get amount => integer()();

  /// cash, mobile_money
  TextColumn get method => text()();
  TextColumn get note => text().nullable()();
  TextColumn get paidAt => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

class ExpenseCategories extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get name => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Expenses extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get label => text()();
  IntColumn get amount => integer()();

  /// cash, mobile_money, bank
  TextColumn get method => text()();
  TextColumn get spentAt => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Recettes diverses (hors ventes) pour ne jamais compter deux fois le chiffre d'affaires.
class IncomeTransactions extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get source => text()();
  TextColumn get category => text().nullable()();
  IntColumn get amount => integer()();
  TextColumn get method => text()();
  TextColumn get note => text().nullable()();
  TextColumn get receivedAt => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Budgets extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get categoryId => text().nullable()();
  IntColumn get amount => integer()();
  TextColumn get period => text().withDefault(const Constant('monthly'))();
  TextColumn get startDate => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Tontines extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  IntColumn get contributionAmount => integer()();

  /// daily, weekly, monthly
  TextColumn get frequency => text()();
  TextColumn get startDate => text()();
  TextColumn get endDate => text().nullable()();

  /// active, closed
  TextColumn get status => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class TontineMembers extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get tontineId => text()();
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Contributions extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get tontineId => text()();
  TextColumn get memberId => text()();
  IntColumn get amount => integer()();
  TextColumn get paidAt => text()();
  TextColumn get note => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class TontineDistributions extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get tontineId => text()();
  TextColumn get memberId => text()();
  IntColumn get amount => integer()();
  TextColumn get note => text().nullable()();
  TextColumn get distributedAt => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class CashSessions extends Table {
  TextColumn get id => text()();
  TextColumn get shopId => text()();
  TextColumn get openedBy => text().nullable()();
  IntColumn get openingAmount => integer()();
  IntColumn get countedAmount => integer().nullable()();
  IntColumn get expectedAmount => integer().nullable()();
  IntColumn get differenceAmount => integer().nullable()();

  /// open, closed
  TextColumn get status => text()();
  TextColumn get openedAt => text()();
  TextColumn get closedAt => text().nullable()();
  TextColumn get note => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// File de synchronisation (outbox pattern). Chaque entité modifiée localement
/// produit une opération idempotente poussée vers Supabase.
class SyncQueue extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get operationId => text().unique()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get shopId => text().nullable()();
  TextColumn get operation => text()();

  /// pending, syncing, synced, failed, conflict
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get nextRetryAt => text().nullable()();
  TextColumn get lastError => text().nullable()();
  TextColumn get payload => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
}

class SyncConflicts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get shopId => text().nullable()();
  TextColumn get localPayload => text()();
  TextColumn get remotePayload => text()();
  TextColumn get resolution => text()();
  TextColumn get createdAt => text()();
}

class SyncLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get level => text()();
  TextColumn get message => text()();
  TextColumn get entityType => text().nullable()();
  TextColumn get entityId => text().nullable()();
  TextColumn get createdAt => text()();
}

class SyncMetadata extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Compteurs locaux (numéros de reçus) - non synchronisés.
class Sequences extends Table {
  TextColumn get id => text()();
  IntColumn get value => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../constants/app_constants.dart';
import 'app_database.dart';

/// Correspondance entité métier -> table distante (Supabase/PostgreSQL)
/// et table locale (SQLite).
const Map<String, String> syncTableNames = {
  EntityTypes.profile: 'profiles',
  EntityTypes.shop: 'shops',
  EntityTypes.shopMember: 'shop_members',
  EntityTypes.category: 'categories',
  EntityTypes.product: 'products',
  EntityTypes.stockMovement: 'stock_movements',
  EntityTypes.sale: 'sales',
  EntityTypes.saleItem: 'sale_items',
  EntityTypes.payment: 'payments',
  EntityTypes.customer: 'customers',
  EntityTypes.debt: 'debts',
  EntityTypes.debtPayment: 'debt_payments',
  EntityTypes.expenseCategory: 'expense_categories',
  EntityTypes.expense: 'expenses',
  EntityTypes.incomeTransaction: 'income_transactions',
  EntityTypes.budget: 'budgets',
  EntityTypes.tontine: 'tontines',
  EntityTypes.tontineMember: 'tontine_members',
  EntityTypes.contribution: 'contributions',
  EntityTypes.tontineDistribution: 'tontine_distributions',
  EntityTypes.cashSession: 'cash_sessions',
};

/// Colonnes autorisées par table (utilisées pour appliquer les données
/// distantes localement sans risque d'injection SQL).
const Map<String, List<String>> syncTableColumns = {
  'profiles': ['id', 'full_name', 'phone', 'email', 'created_at', 'updated_at'],
  'shops': [
    'id', 'owner_id', 'name', 'address', 'phone', 'currency',
    'allow_negative_stock', 'created_at', 'updated_at', 'deleted_at',
  ],
  'shop_members': ['id', 'shop_id', 'user_id', 'role', 'created_at', 'updated_at'],
  'categories': ['id', 'shop_id', 'name', 'created_at', 'updated_at', 'deleted_at'],
  'products': [
    'id', 'shop_id', 'category_id', 'name', 'reference', 'description',
    'image_path', 'purchase_price', 'sale_price', 'stock_qty', 'alert_threshold',
    'archived', 'created_at', 'updated_at', 'deleted_at',
  ],
  'stock_movements': [
    'id', 'shop_id', 'product_id', 'type', 'quantity_change', 'reference_type',
    'reference_id', 'note', 'created_at', 'updated_at',
  ],
  'sales': [
    'id', 'shop_id', 'receipt_number', 'customer_id', 'user_id', 'subtotal',
    'discount', 'total', 'amount_paid', 'change_given', 'payment_method',
    'status', 'note', 'sale_date', 'created_at', 'updated_at', 'deleted_at',
  ],
  'sale_items': [
    'id', 'shop_id', 'sale_id', 'product_id', 'product_name', 'quantity',
    'unit_price', 'purchase_price', 'discount', 'line_total', 'created_at',
    'updated_at',
  ],
  'payments': [
    'id', 'shop_id', 'sale_id', 'method', 'amount', 'reference', 'paid_at',
    'created_at', 'updated_at',
  ],
  'customers': [
    'id', 'shop_id', 'name', 'phone', 'address', 'note', 'created_at',
    'updated_at', 'deleted_at',
  ],
  'debts': [
    'id', 'shop_id', 'customer_id', 'sale_id', 'principal', 'remaining',
    'status', 'note', 'created_at', 'updated_at', 'deleted_at',
  ],
  'debt_payments': [
    'id', 'shop_id', 'debt_id', 'amount', 'method', 'note', 'paid_at',
    'created_at', 'updated_at',
  ],
  'expense_categories': [
    'id', 'shop_id', 'name', 'created_at', 'updated_at', 'deleted_at',
  ],
  'expenses': [
    'id', 'shop_id', 'category_id', 'label', 'amount', 'method', 'spent_at',
    'created_at', 'updated_at', 'deleted_at',
  ],
  'income_transactions': [
    'id', 'shop_id', 'source', 'category', 'amount', 'method', 'note',
    'received_at', 'created_at', 'updated_at', 'deleted_at',
  ],
  'budgets': [
    'id', 'shop_id', 'category_id', 'amount', 'period', 'start_date',
    'created_at', 'updated_at', 'deleted_at',
  ],
  'tontines': [
    'id', 'shop_id', 'name', 'description', 'contribution_amount', 'frequency',
    'start_date', 'end_date', 'status', 'created_at', 'updated_at', 'deleted_at',
  ],
  'tontine_members': [
    'id', 'shop_id', 'tontine_id', 'name', 'phone', 'created_at', 'updated_at',
    'deleted_at',
  ],
  'contributions': [
    'id', 'shop_id', 'tontine_id', 'member_id', 'amount', 'paid_at', 'note',
    'created_at', 'updated_at', 'deleted_at',
  ],
  'tontine_distributions': [
    'id', 'shop_id', 'tontine_id', 'member_id', 'amount', 'note',
    'distributed_at', 'created_at', 'updated_at', 'deleted_at',
  ],
  'cash_sessions': [
    'id', 'shop_id', 'opened_by', 'opening_amount', 'counted_amount',
    'expected_amount', 'difference_amount', 'status', 'opened_at', 'closed_at',
    'note', 'created_at', 'updated_at', 'deleted_at',
  ],
};

/// Ordre de synchronisation (parents avant enfants).
const List<String> syncPullOrder = [
  EntityTypes.profile,
  EntityTypes.shop,
  EntityTypes.shopMember,
  EntityTypes.category,
  EntityTypes.product,
  EntityTypes.customer,
  EntityTypes.tontine,
  EntityTypes.tontineMember,
  EntityTypes.sale,
  EntityTypes.saleItem,
  EntityTypes.payment,
  EntityTypes.stockMovement,
  EntityTypes.debt,
  EntityTypes.debtPayment,
  EntityTypes.expenseCategory,
  EntityTypes.expense,
  EntityTypes.incomeTransaction,
  EntityTypes.budget,
  EntityTypes.contribution,
  EntityTypes.tontineDistribution,
  EntityTypes.cashSession,
];

/// Écrit les opérations locales dans la file de synchronisation (outbox).
///
/// Chaque écriture métier appelle [enqueueUpsert] dans la même transaction
/// SQLite que la modification de l'entité : soit les deux sont validées, soit
/// aucune.
class SyncEnqueuer {
  final AppDatabase db;
  final bool enabled;
  final Uuid _uuid;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  SyncEnqueuer(this.db, {this.enabled = true, Uuid? uuid})
      : _uuid = uuid ?? const Uuid();

  /// Émis après chaque ajout dans la file (utilisé par le moteur de synchro).
  Stream<void> get changes => _changes.stream;

  Future<void> enqueueUpsert({
    required String entityType,
    required String entityId,
    String? shopId,
    required Map<String, Object?> payload,
  }) async {
    if (!enabled) return;
    await enqueueOperation(
      entityType: entityType,
      entityId: entityId,
      shopId: shopId,
      operation: 'upsert',
      payload: payload,
    );
  }

  Future<void> enqueueOperation({
    required String entityType,
    required String entityId,
    String? shopId,
    required String operation,
    required Map<String, Object?> payload,
  }) async {
    if (!enabled) return;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.into(db.syncQueue).insert(
          SyncQueueCompanion.insert(
            operationId: _uuid.v4(),
            entityType: entityType,
            entityId: entityId,
            shopId: Value(shopId),
            operation: operation,
            payload: jsonEncode(payload),
            createdAt: now,
            updatedAt: now,
          ),
        );
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<void> dispose() => _changes.close();
}

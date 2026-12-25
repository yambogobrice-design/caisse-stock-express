/// Types d'entités synchronisables. Les valeurs servent de clés dans la file de
/// synchronisation et dans le backend.
class EntityTypes {
  static const profile = 'profile';
  static const shop = 'shop';
  static const shopMember = 'shop_member';
  static const category = 'category';
  static const product = 'product';
  static const stockMovement = 'stock_movement';
  static const sale = 'sale';
  static const saleItem = 'sale_item';
  static const payment = 'payment';
  static const customer = 'customer';
  static const debt = 'debt';
  static const debtPayment = 'debt_payment';
  static const expenseCategory = 'expense_category';
  static const expense = 'expense';
  static const incomeTransaction = 'income_transaction';
  static const budget = 'budget';
  static const tontine = 'tontine';
  static const tontineMember = 'tontine_member';
  static const contribution = 'contribution';
  static const tontineDistribution = 'tontine_distribution';
  static const cashSession = 'cash_session';
}

/// Moyens de paiement.
class PaymentMethods {
  static const cash = 'cash';
  static const mobileMoney = 'mobile_money';
  static const bank = 'bank';
  static const credit = 'credit';

  static const all = [cash, mobileMoney, bank];

  static String label(String method) {
    switch (method) {
      case cash:
        return 'Espèces';
      case mobileMoney:
        return 'Mobile Money';
      case bank:
        return 'Banque';
      case credit:
        return 'Crédit';
      default:
        return method;
    }
  }
}

class SaleStatus {
  static const completed = 'completed';
  static const cancelled = 'cancelled';
}

class SalePaymentMethods {
  static const cash = 'cash';
  static const mobileMoney = 'mobile_money';
  static const credit = 'credit';
  static const mixed = 'mixed';

  static String label(String method) {
    switch (method) {
      case cash:
        return 'Espèces';
      case mobileMoney:
        return 'Mobile Money';
      case credit:
        return 'Crédit';
      case mixed:
        return 'Paiement mixte';
      default:
        return method;
    }
  }
}

class DebtStatus {
  static const open = 'open';
  static const paid = 'paid';
  static const cancelled = 'cancelled';

  static String label(String status) {
    switch (status) {
      case open:
        return 'En cours';
      case paid:
        return 'Soldée';
      case cancelled:
        return 'Annulée';
      default:
        return status;
    }
  }
}

class StockMovementTypes {
  static const initial = 'initial';
  static const entry = 'entry';
  static const exit = 'exit';
  static const sale = 'sale';
  static const saleCancel = 'sale_cancel';
  static const adjustment = 'adjustment';

  static String label(String type) {
    switch (type) {
      case initial:
        return 'Stock initial';
      case entry:
        return 'Entrée';
      case exit:
        return 'Sortie';
      case sale:
        return 'Vente';
      case saleCancel:
        return 'Annulation de vente';
      case adjustment:
        return 'Ajustement';
      default:
        return type;
    }
  }
}

class TontineFrequencies {
  static const daily = 'daily';
  static const weekly = 'weekly';
  static const monthly = 'monthly';

  static const all = [daily, weekly, monthly];

  static String label(String frequency) {
    switch (frequency) {
      case daily:
        return 'Quotidienne';
      case weekly:
        return 'Hebdomadaire';
      case monthly:
        return 'Mensuelle';
      default:
        return frequency;
    }
  }
}

class TontineStatus {
  static const active = 'active';
  static const closed = 'closed';

  static String label(String status) {
    switch (status) {
      case active:
        return 'Active';
      case closed:
        return 'Clôturée';
      default:
        return status;
    }
  }
}

class SyncQueueStatus {
  static const pending = 'pending';
  static const syncing = 'syncing';
  static const synced = 'synced';
  static const failed = 'failed';
  static const conflict = 'conflict';
}

class ShopRoles {
  static const owner = 'owner';
  static const manager = 'manager';
  static const cashier = 'cashier';
}

class AppLimits {
  static const defaultAlertThreshold = 5;
  static const minPasswordLength = 6;
}

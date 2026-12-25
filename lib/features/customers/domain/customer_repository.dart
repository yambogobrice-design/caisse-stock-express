import 'entities.dart';

abstract class CustomerRepository {
  Stream<List<Customer>> watchCustomers(String shopId, {String query = ''});
  Future<List<Customer>> getCustomers(String shopId, {String query = ''});
  Future<Customer?> getCustomer(String customerId);

  Future<Customer> createCustomer({
    required String shopId,
    required String name,
    String? phone,
    String? address,
    String? note,
  });

  Future<void> updateCustomer({
    required Customer customer,
    required String name,
    String? phone,
    String? address,
    String? note,
  });

  Future<void> deleteCustomer(String customerId);
}

abstract class DebtRepository {
  Stream<List<Debt>> watchDebts(String shopId, {String? customerId, bool onlyOpen = false});
  Future<Debt?> getDebt(String debtId);
  Stream<List<DebtPayment>> watchPayments(String debtId);

  /// Crée un crédit manuel (en dehors d'une vente).
  Future<Debt> createDebt({
    required String shopId,
    required String customerId,
    required int principal,
    String? note,
  });

  /// Enregistre un remboursement (partiel ou total).
  Future<DebtPayment> recordPayment({
    required String debtId,
    required int amount,
    required String method,
    String? note,
    DateTime? paidAt,
  });

  Stream<DebtSummary> watchSummary(String shopId);
  Future<DebtSummary> getSummary(String shopId);
}

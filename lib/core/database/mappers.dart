import '../../features/auth/domain/entities.dart' as auth;
import '../../features/cash_register/domain/entities.dart' as cash;
import '../../features/customers/domain/entities.dart' as customers;
import '../../features/expenses/domain/entities.dart' as expenses;
import '../../features/inventory/domain/entities.dart' as inventory;
import '../../features/products/domain/entities.dart' as products;
import '../../features/sales/domain/entities.dart' as sales;
import '../../features/tontines/domain/entities.dart' as tontines;
import 'app_database.dart';

/// Conversions lignes SQLite (Drift) -> entités du domaine.
extension ProfileRowMapper on Profile {
  auth.AppUser toEntity() => auth.AppUser(
        id: id,
        email: email ?? '',
        fullName: fullName,
        phone: phone,
      );
}

extension ShopRowMapper on Shop {
  auth.Shop toEntity() => auth.Shop(
        id: id,
        ownerId: ownerId,
        name: name,
        address: address,
        phone: phone,
        currency: currency,
        allowNegativeStock: allowNegativeStock,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension CategoryRowMapper on Category {
  products.Category toEntity() => products.Category(
        id: id,
        shopId: shopId,
        name: name,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension ProductRowMapper on Product {
  products.Product toEntity() => products.Product(
        id: id,
        shopId: shopId,
        categoryId: categoryId,
        name: name,
        reference: reference,
        description: description,
        imagePath: imagePath,
        purchasePrice: purchasePrice,
        salePrice: salePrice,
        stockQty: stockQty,
        alertThreshold: alertThreshold,
        archived: archived,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension StockMovementRowMapper on StockMovement {
  inventory.StockMovement toEntity() => inventory.StockMovement(
        id: id,
        shopId: shopId,
        productId: productId,
        type: type,
        quantityChange: quantityChange,
        referenceType: referenceType,
        referenceId: referenceId,
        note: note,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
}

extension SaleRowMapper on Sale {
  sales.Sale toEntity() => sales.Sale(
        id: id,
        shopId: shopId,
        receiptNumber: receiptNumber,
        customerId: customerId,
        userId: userId,
        subtotal: subtotal,
        discount: discount,
        total: total,
        amountPaid: amountPaid,
        changeGiven: changeGiven,
        paymentMethod: paymentMethod,
        status: status,
        note: note,
        saleDate: saleDate,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension SaleItemRowMapper on SaleItem {
  sales.SaleItem toEntity() => sales.SaleItem(
        id: id,
        shopId: shopId,
        saleId: saleId,
        productId: productId,
        productName: productName,
        quantity: quantity,
        unitPrice: unitPrice,
        purchasePrice: purchasePrice,
        discount: discount,
        lineTotal: lineTotal,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
}

extension PaymentRowMapper on Payment {
  sales.Payment toEntity() => sales.Payment(
        id: id,
        shopId: shopId,
        saleId: saleId,
        method: method,
        amount: amount,
        reference: reference,
        paidAt: paidAt,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
}

extension CustomerRowMapper on Customer {
  customers.Customer toEntity() => customers.Customer(
        id: id,
        shopId: shopId,
        name: name,
        phone: phone,
        address: address,
        note: note,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension DebtRowMapper on Debt {
  customers.Debt toEntity() => customers.Debt(
        id: id,
        shopId: shopId,
        customerId: customerId,
        saleId: saleId,
        principal: principal,
        remaining: remaining,
        status: status,
        note: note,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension DebtPaymentRowMapper on DebtPayment {
  customers.DebtPayment toEntity() => customers.DebtPayment(
        id: id,
        shopId: shopId,
        debtId: debtId,
        amount: amount,
        method: method,
        note: note,
        paidAt: paidAt,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
}

extension ExpenseCategoryRowMapper on ExpenseCategory {
  expenses.ExpenseCategory toEntity() => expenses.ExpenseCategory(
        id: id,
        shopId: shopId,
        name: name,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension ExpenseRowMapper on Expense {
  expenses.Expense toEntity() => expenses.Expense(
        id: id,
        shopId: shopId,
        categoryId: categoryId,
        label: label,
        amount: amount,
        method: method,
        spentAt: spentAt,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension IncomeRowMapper on IncomeTransaction {
  expenses.IncomeTransaction toEntity() => expenses.IncomeTransaction(
        id: id,
        shopId: shopId,
        source: source,
        category: category,
        amount: amount,
        method: method,
        note: note,
        receivedAt: receivedAt,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension BudgetRowMapper on Budget {
  expenses.Budget toEntity() => expenses.Budget(
        id: id,
        shopId: shopId,
        categoryId: categoryId,
        amount: amount,
        period: period,
        startDate: startDate,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension TontineRowMapper on Tontine {
  tontines.Tontine toEntity() => tontines.Tontine(
        id: id,
        shopId: shopId,
        name: name,
        description: description,
        contributionAmount: contributionAmount,
        frequency: frequency,
        startDate: startDate,
        endDate: endDate,
        status: status,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension TontineMemberRowMapper on TontineMember {
  tontines.TontineMember toEntity() => tontines.TontineMember(
        id: id,
        shopId: shopId,
        tontineId: tontineId,
        name: name,
        phone: phone,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension ContributionRowMapper on Contribution {
  tontines.Contribution toEntity() => tontines.Contribution(
        id: id,
        shopId: shopId,
        tontineId: tontineId,
        memberId: memberId,
        amount: amount,
        paidAt: paidAt,
        note: note,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension TontineDistributionRowMapper on TontineDistribution {
  tontines.TontineDistribution toEntity() => tontines.TontineDistribution(
        id: id,
        shopId: shopId,
        tontineId: tontineId,
        memberId: memberId,
        amount: amount,
        note: note,
        distributedAt: distributedAt,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

extension CashSessionRowMapper on CashSession {
  cash.CashSession toEntity() => cash.CashSession(
        id: id,
        shopId: shopId,
        openedBy: openedBy,
        openingAmount: openingAmount,
        countedAmount: countedAmount,
        expectedAmount: expectedAmount,
        differenceAmount: differenceAmount,
        status: status,
        openedAt: openedAt,
        closedAt: closedAt,
        note: note,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );
}

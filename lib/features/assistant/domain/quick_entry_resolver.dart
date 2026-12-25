import '../../customers/domain/entities.dart';
import '../../expenses/domain/entities.dart';
import '../../products/domain/entities.dart';
import 'quick_entry.dart';
import 'quick_entry_matcher.dart';

/// Ligne de vente résolue contre le catalogue local.
class ResolvedSaleLine {
  final Product product;
  final int quantity;
  final int unitPrice;

  const ResolvedSaleLine({
    required this.product,
    required this.quantity,
    required this.unitPrice,
  });

  int get total => quantity * unitPrice;
}

/// Résultat de l'association d'un brouillon aux données réelles de la boutique.
class QuickEntryResolution {
  final QuickEntryDraft draft;

  /// Produit reconnu pour une entrée de stock.
  final Product? product;

  /// Client reconnu pour une vente.
  final Customer? customer;

  /// Catégorie de dépense existante correspondant à la suggestion du modèle.
  final ExpenseCategory? expenseCategory;

  /// Lignes de vente reconnues (prix catalogue si non précisé).
  final List<ResolvedSaleLine> saleLines;

  /// Noms de produits cités dans une vente mais absents du catalogue.
  final List<String> missingProducts;

  const QuickEntryResolution({
    required this.draft,
    this.product,
    this.customer,
    this.expenseCategory,
    this.saleLines = const [],
    this.missingProducts = const [],
  });

  int get saleTotal => saleLines.fold(0, (sum, line) => sum + line.total);
}

/// Associe un brouillon extrait par Gemma aux produits, clients et catégories
/// de la boutique active. Aucune donnée n'est créée ici : seul le rapprochement
/// est effectué, l'utilisateur confirme ensuite dans le formulaire.
QuickEntryResolution resolveQuickEntry({
  required QuickEntryDraft draft,
  List<Product> products = const [],
  List<Customer> customers = const [],
  List<ExpenseCategory> categories = const [],
}) {
  switch (draft.intent) {
    case QuickEntryIntent.stockIn:
      final query = draft.productName ?? draft.label ?? '';
      return QuickEntryResolution(
        draft: draft,
        product: bestMatch(query, products, (p) => p.name),
      );

    case QuickEntryIntent.expense:
      return QuickEntryResolution(
        draft: draft,
        expenseCategory: bestMatch(
          draft.category ?? '',
          categories,
          (c) => c.name,
          threshold: 0.55,
        ),
      );

    case QuickEntryIntent.sale:
      final customer = draft.customerName == null
          ? null
          : bestMatch(draft.customerName!, customers, (c) => c.name);
      final lines = <ResolvedSaleLine>[];
      final missing = <String>[];
      for (final item in draft.items) {
        final product = bestMatch(item.productName, products, (p) => p.name);
        if (product == null) {
          missing.add(item.productName);
          continue;
        }
        final unitPrice = (item.unitPrice != null && item.unitPrice! > 0)
            ? item.unitPrice!
            : product.salePrice;
        final existingIndex =
            lines.indexWhere((line) => line.product.id == product.id);
        if (existingIndex >= 0) {
          final existing = lines[existingIndex];
          lines[existingIndex] = ResolvedSaleLine(
            product: existing.product,
            quantity: existing.quantity + item.quantity,
            unitPrice: existing.unitPrice,
          );
        } else {
          lines.add(ResolvedSaleLine(
            product: product,
            quantity: item.quantity,
            unitPrice: unitPrice,
          ));
        }
      }
      return QuickEntryResolution(
        draft: draft,
        customer: customer,
        saleLines: lines,
        missingProducts: missing,
      );

    case QuickEntryIntent.income:
    case QuickEntryIntent.unknown:
      return QuickEntryResolution(draft: draft);
  }
}

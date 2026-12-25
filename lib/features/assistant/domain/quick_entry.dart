import '../../../core/errors/app_failure.dart';

/// Type d'opération reconnu par la saisie intelligente.
enum QuickEntryIntent { expense, income, stockIn, sale, unknown }

/// Ligne de vente extraite d'une phrase (« 3 savons », « 2 cafés »).
class QuickEntryItem {
  final String productName;
  final int quantity;

  /// Prix unitaire dicté par l'utilisateur, ou `null` pour utiliser le prix
  /// catalogue du produit.
  final int? unitPrice;

  const QuickEntryItem({
    required this.productName,
    required this.quantity,
    this.unitPrice,
  });
}

/// Brouillon structuré extrait de la phrase par le modèle local.
///
/// Ce n'est jamais un enregistrement : l'application vérifie, associe les
/// produits/clients au catalogue local et ouvre un formulaire à confirmer.
class QuickEntryDraft {
  final QuickEntryIntent intent;

  /// Libellé de dépense, source de recette ou nom de produit (entrée de stock).
  final String? label;

  /// Montant en FCFA pour une dépense ou une recette.
  final int? amount;

  /// Catégorie suggérée (dépense) ou catégorie libre (recette).
  final String? category;

  /// `cash`, `mobile_money`, `bank` ou `null` si non précisé.
  final String? paymentMethod;

  /// Produit concerné par une entrée de stock.
  final String? productName;
  final int? quantity;

  /// Coût unitaire d'achat éventuel (entrée de stock).
  final int? unitCost;

  /// Client nommé dans une vente.
  final String? customerName;

  /// Lignes d'une vente.
  final List<QuickEntryItem> items;

  /// Montant déjà donné par le client (vente), ou `null` si non précisé.
  final int? amountPaid;

  /// Vrai si la phrase indique une vente à crédit ou partiellement payée.
  final bool isCredit;
  final String? note;

  /// Confiance déclarée par le modèle (0 à 1).
  final double confidence;

  const QuickEntryDraft({
    required this.intent,
    this.label,
    this.amount,
    this.category,
    this.paymentMethod,
    this.productName,
    this.quantity,
    this.unitCost,
    this.customerName,
    this.items = const [],
    this.amountPaid,
    this.isCredit = false,
    this.note,
    this.confidence = 1,
  });

  bool get isUnknown => intent == QuickEntryIntent.unknown;
}

/// Erreur compréhensible par l'utilisateur (modèle, réponse inexploitable…).
class QuickEntryException extends AppFailure {
  const QuickEntryException(super.message);
}

/// Téléchargement du modèle annulé par l'utilisateur.
class AssistantCancelled implements Exception {
  const AssistantCancelled();
}

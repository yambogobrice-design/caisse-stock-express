import 'dart:convert';

import '../../../core/constants/app_constants.dart';
import '../domain/quick_entry.dart';
import '../domain/quick_entry_matcher.dart';

const String _unreadableReply =
    'Je n’ai pas bien compris cette phrase. Reformulez-la simplement, par exemple : '
    '« Dépense 5 000 FCFA de carburant » ou « Awa a pris 3 savons à crédit ».';

/// Transforme la réponse texte du modèle en [QuickEntryDraft] validé.
///
/// Tolère les clés manquantes ou les valeurs textuelles, mais refuse les
/// brouillons inexploitables (montant ou produit manquant) avec un message
/// clair pour l'utilisateur.
QuickEntryDraft parseQuickEntryJson(String raw) {
  final payload = _decodePayload(raw);
  final intent = _parseIntent(payload['intent']);
  final confidence = (_toDouble(payload['confidence']) ?? 0.5).clamp(0.0, 1.0);

  if (intent == QuickEntryIntent.unknown) {
    return QuickEntryDraft(
      intent: QuickEntryIntent.unknown,
      confidence: confidence.toDouble(),
    );
  }

  final label = _cleanString(payload['label']);
  final amount = _positiveInt(payload['amount']);
  final category = _cleanString(payload['category']);
  final method = _parseMethod(payload['payment_method']);
  final note = _cleanString(payload['note']);
  final productName = _cleanString(payload['product_name']);
  final quantity = _positiveInt(payload['quantity']);
  final unitCost = _positiveInt(payload['unit_cost']);
  final customerName = _cleanString(payload['customer_name']);
  final amountPaid = _positiveInt(payload['amount_paid']);
  final isCredit =
      payload['is_credit'] == true || payload['is_credit'] == 'true';
  final items = _parseItems(payload['items']);

  switch (intent) {
    case QuickEntryIntent.expense:
      if (amount == null) {
        throw const QuickEntryException(
          'Je n’ai pas trouvé le montant de la dépense. '
          'Exemple : « Dépense 5 000 FCFA de carburant ».',
        );
      }
      return QuickEntryDraft(
        intent: intent,
        label: label ?? category ?? 'Dépense',
        amount: amount,
        category: category,
        paymentMethod: method,
        note: note,
        confidence: confidence.toDouble(),
      );

    case QuickEntryIntent.income:
      if (amount == null) {
        throw const QuickEntryException(
          'Je n’ai pas trouvé le montant de la recette. '
          'Exemple : « Recette 10 000 FCFA d’apport ».',
        );
      }
      return QuickEntryDraft(
        intent: intent,
        label: label ?? category ?? 'Recette',
        amount: amount,
        category: category,
        paymentMethod: method,
        note: note,
        confidence: confidence.toDouble(),
      );

    case QuickEntryIntent.stockIn:
      final name = productName ?? label;
      if (name == null) {
        throw const QuickEntryException(
          'Je n’ai pas identifié le produit reçu. '
          'Exemple : « Entrée de 20 cartons de lait ».',
        );
      }
      if (quantity == null) {
        throw const QuickEntryException(
          'Précisez la quantité reçue. Exemple : « Entrée de 20 cartons de lait ».',
        );
      }
      return QuickEntryDraft(
        intent: intent,
        label: name,
        productName: name,
        quantity: quantity,
        unitCost: unitCost,
        note: note,
        confidence: confidence.toDouble(),
      );

    case QuickEntryIntent.sale:
      final saleItems = [...items];
      if (saleItems.isEmpty && productName != null && quantity != null) {
        saleItems.add(QuickEntryItem(productName: productName, quantity: quantity));
      }
      if (saleItems.isEmpty && label != null && quantity != null) {
        saleItems.add(QuickEntryItem(productName: label, quantity: quantity));
      }
      if (saleItems.isEmpty) {
        throw const QuickEntryException(
          'Je n’ai pas identifié les produits vendus. '
          'Exemple : « Awa a pris 3 savons à crédit ».',
        );
      }
      return QuickEntryDraft(
        intent: intent,
        label: label,
        category: category,
        paymentMethod: method,
        customerName: customerName,
        items: List.unmodifiable(saleItems),
        amountPaid: amountPaid,
        isCredit: isCredit,
        note: note,
        confidence: confidence.toDouble(),
      );

    case QuickEntryIntent.unknown:
      return QuickEntryDraft(
        intent: QuickEntryIntent.unknown,
        confidence: confidence.toDouble(),
      );
  }
}

Map<String, dynamic> _decodePayload(String raw) {
  var text = raw.trim();
  if (text.isEmpty) {
    throw const QuickEntryException(_unreadableReply);
  }
  // Retire d'éventuelles balises Markdown ```json ... ```.
  if (text.startsWith('```')) {
    text = text
        .replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '')
        .replaceFirst(RegExp(r'\s*```$'), '')
        .trim();
  }

  Object? decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start >= 0 && end > start) {
      try {
        decoded = jsonDecode(text.substring(start, end + 1));
      } catch (_) {
        decoded = null;
      }
    }
  }
  if (decoded is String) {
    try {
      decoded = jsonDecode(decoded);
    } catch (_) {
      decoded = null;
    }
  }
  if (decoded is! Map) {
    throw const QuickEntryException(_unreadableReply);
  }
  return decoded.map((key, value) => MapEntry('$key', value));
}

QuickEntryIntent _parseIntent(Object? raw) {
  final value = normalizeForMatch(raw is String ? raw : '');
  switch (value) {
    case 'depense':
    case 'expense':
    case 'achat':
      return QuickEntryIntent.expense;
    case 'recette':
    case 'income':
      return QuickEntryIntent.income;
    case 'entree stock':
    case 'entree de stock':
    case 'entree':
    case 'stock in':
    case 'stock':
      return QuickEntryIntent.stockIn;
    case 'vente':
    case 'sale':
      return QuickEntryIntent.sale;
    default:
      return QuickEntryIntent.unknown;
  }
}

String? _cleanString(Object? raw) {
  if (raw is! String) return null;
  final cleaned = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  return cleaned.isEmpty ? null : cleaned;
}

int? _toInt(Object? raw) {
  if (raw is num) {
    if (raw.isNaN || raw.isInfinite) return null;
    return raw.round();
  }
  if (raw is String) {
    final compact = raw.replaceAll(RegExp(r'[\s\u00A0\u202F]'), '');
    final match = RegExp(r'-?\d+').firstMatch(compact);
    if (match != null) {
      return int.tryParse(match.group(0)!);
    }
  }
  return null;
}

double? _toDouble(Object? raw) {
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw.trim().replaceAll(',', '.'));
  return null;
}

int? _positiveInt(Object? raw) {
  final value = _toInt(raw);
  if (value == null || value <= 0) return null;
  return value > 999999999 ? 999999999 : value;
}

String? _parseMethod(Object? raw) {
  if (raw is! String) return null;
  final value = normalizeForMatch(raw);
  if (value.isEmpty) return null;
  if (value.contains('mobile') ||
      value.contains('momo') ||
      value.contains('wave') ||
      value.contains('orange') ||
      value.contains('mtn') ||
      value.contains('moov') ||
      value.contains('airtel')) {
    return PaymentMethods.mobileMoney;
  }
  if (value.contains('banque') ||
      value.contains('bank') ||
      value.contains('virement')) {
    return PaymentMethods.bank;
  }
  if (value.contains('espece') ||
      value.contains('cash') ||
      value.contains('liquide')) {
    return PaymentMethods.cash;
  }
  return null;
}

List<QuickEntryItem> _parseItems(Object? raw) {
  if (raw is! List) return const [];
  final items = <QuickEntryItem>[];
  for (final entry in raw) {
    if (items.length >= 20) break;
    if (entry is! Map) continue;
    final name = _cleanString(entry['product_name']);
    if (name == null) continue;
    final quantity = _positiveInt(entry['quantity']) ?? 1;
    final unitPrice = _positiveInt(entry['unit_price']);
    items.add(QuickEntryItem(
      productName: name,
      quantity: quantity,
      unitPrice: unitPrice,
    ));
  }
  return items;
}

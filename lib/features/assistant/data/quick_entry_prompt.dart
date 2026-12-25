/// Schéma JSON et consignes envoyés à Gemma 4 E2B pour la saisie rapide.
///
/// Le schéma reste dans le dialecte JSON Schema accepté par flutter_edge_ai :
/// types simples uniquement (pas de `anyOf` ni de type tableau), toutes les
/// clés requises, `additionalProperties: false`. Les champs absents sont
/// représentés par `""` (texte), `0` (nombre) ou `[]` (liste).
library;

const Map<String, Object?> quickEntryJsonSchema = {
  'type': 'object',
  'properties': {
    'intent': {
      'type': 'string',
      'enum': ['depense', 'recette', 'entree_stock', 'vente', 'inconnu'],
    },
    'label': {'type': 'string'},
    'amount': {'type': 'integer', 'minimum': 0},
    'category': {'type': 'string'},
    'payment_method': {
      'type': 'string',
      'enum': ['', 'cash', 'mobile_money', 'bank'],
    },
    'product_name': {'type': 'string'},
    'quantity': {'type': 'integer', 'minimum': 0},
    'unit_cost': {'type': 'integer', 'minimum': 0},
    'customer_name': {'type': 'string'},
    'items': {
      'type': 'array',
      'minItems': 0,
      'maxItems': 20,
      'items': {
        'type': 'object',
        'properties': {
          'product_name': {'type': 'string'},
          'quantity': {'type': 'integer', 'minimum': 0},
          'unit_price': {'type': 'integer', 'minimum': 0},
        },
        'required': ['product_name', 'quantity', 'unit_price'],
        'additionalProperties': false,
      },
    },
    'amount_paid': {'type': 'integer', 'minimum': 0},
    'is_credit': {'type': 'boolean'},
    'note': {'type': 'string'},
    'confidence': {'type': 'number', 'minimum': 0, 'maximum': 1},
  },
  'required': [
    'intent',
    'label',
    'amount',
    'category',
    'payment_method',
    'product_name',
    'quantity',
    'unit_cost',
    'customer_name',
    'items',
    'amount_paid',
    'is_credit',
    'note',
    'confidence',
  ],
  'additionalProperties': false,
};

/// Consigne système (français) : classification + extraction en JSON strict.
const String quickEntrySystemPrompt = '''
Tu es l'assistant de saisie d'une application de gestion de boutique. Les montants sont en FCFA (entiers, sans décimale). Analyse la phrase de l'utilisateur et produis uniquement l'objet JSON demandé, sans aucun texte autour.

Valeurs de "intent" :
- "depense" : argent dépensé (achat, transport, loyer, salaire, carburant, électricité...). Mets un libellé court dans "label", le montant dans "amount", et la catégorie la plus proche dans "category" (ex. "Transport", "Loyer", "Marchandises", "Salaires", "Électricité", "Autre").
- "recette" : argent reçu qui n'est pas une vente (apport, loyer perçu, service rendu...). Mets la source dans "label", le montant dans "amount".
- "entree_stock" : réception de marchandises. Mets le nom du produit dans "product_name", la quantité dans "quantity", le coût d'achat unitaire dans "unit_cost" s'il est précisé (sinon 0).
- "vente" : vente de produits (comptant, mobile money, crédit, paiement partiel). Mets le client dans "customer_name" s'il est nommé (sinon ""), les produits dans "items" avec "product_name", "quantity" et "unit_price" (0 si le prix n'est pas précisé). "amount_paid" = montant déjà donné (0 si rien ou non précisé). "is_credit" = true si la phrase dit "à crédit", "doit", "n'a pas payé", "paiera plus tard" ou si le montant donné est inférieur au total.
- "inconnu" : la phrase ne décrit pas une opération de gestion claire.

Règles :
- "payment_method" : "cash" (espèces, liquide), "mobile_money" (Orange Money, Moov, MTN, Wave, Airtel...), "bank" (banque, virement), ou "" si non précisé.
- Convertis les montants écrits en lettres ou en abrégé en entiers FCFA : "5 mille" = 5000, "5k" = 5000, "12 500" = 12500.
- Une phrase = une seule opération. Recopie les noms de produits et de clients tels quels, sans les inventer ni les traduire.
- Pour "inconnu" : "" pour les textes, 0 pour les nombres, false pour is_credit, [] pour items, 0.0 pour amount_paid et unit_cost.
- "confidence" : ta confiance entre 0 et 1.

Exemples :
Phrase : J'ai payé 5 000 FCFA de carburant
JSON : {"intent":"depense","label":"Carburant","amount":5000,"category":"Transport","payment_method":"cash","product_name":"","quantity":0,"unit_cost":0,"customer_name":"","items":[],"amount_paid":0,"is_credit":false,"note":"","confidence":0.96}
Phrase : Awa a pris 3 savons à crédit, elle a donné 1 000
JSON : {"intent":"vente","label":"","amount":0,"category":"","payment_method":"cash","product_name":"","quantity":0,"unit_cost":0,"customer_name":"Awa","items":[{"product_name":"savons","quantity":3,"unit_price":0}],"amount_paid":1000,"is_credit":true,"note":"","confidence":0.92}
Phrase : Reçu 20 cartons de lait à 12 500 l'unité
JSON : {"intent":"entree_stock","label":"","amount":0,"category":"","payment_method":"","product_name":"lait","quantity":20,"unit_cost":12500,"customer_name":"","items":[],"amount_paid":0,"is_credit":false,"note":"","confidence":0.9}
Phrase : J'ai reçu 10 000 FCFA d'apport personnel par mobile money
JSON : {"intent":"recette","label":"Apport personnel","amount":10000,"category":"Apport","payment_method":"mobile_money","product_name":"","quantity":0,"unit_cost":0,"customer_name":"","items":[],"amount_paid":0,"is_credit":false,"note":"","confidence":0.94}
Phrase : 2 cafés et 1 sucre payés en espèces
JSON : {"intent":"vente","label":"","amount":0,"category":"","payment_method":"cash","product_name":"","quantity":0,"unit_cost":0,"customer_name":"","items":[{"product_name":"cafés","quantity":2,"unit_price":0},{"product_name":"sucre","quantity":1,"unit_price":0}],"amount_paid":0,"is_credit":false,"note":"","confidence":0.9}
Phrase : Il fait beau aujourd'hui
JSON : {"intent":"inconnu","label":"","amount":0,"category":"","payment_method":"","product_name":"","quantity":0,"unit_cost":0,"customer_name":"","items":[],"amount_paid":0,"is_credit":false,"note":"","confidence":0.2}
''';

/// Ajouté au prompt si le moteur ne peut pas imposer le schéma JSON.
const String quickEntryFallbackInstruction =
    'Réponds UNIQUEMENT par un objet JSON valide avec exactement les clés : '
    'intent, label, amount, category, payment_method, product_name, quantity, '
    'unit_cost, customer_name, items, amount_paid, is_credit, note, confidence. '
    'Aucun texte avant ou après le JSON.';

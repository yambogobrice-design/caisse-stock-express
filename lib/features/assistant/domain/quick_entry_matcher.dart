/// Rapprochement flou des noms dictés (« savon » → « Savon parfumé »,
/// « awa » → « Awa Traoré ») sans dépendance externe.
library;

import 'dart:math' as math;

const Map<String, String> _accents = {
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'á': 'a',
  'ã': 'a',
  'å': 'a',
  'ç': 'c',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ÿ': 'y',
  'œ': 'oe',
  'æ': 'ae',
};

/// Minuscules, sans accents ni ponctuation, espaces normalisés.
String normalizeForMatch(String input) {
  final buffer = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    buffer.write(_accents[char] ?? char);
  }
  return buffer
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

int _levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var previous = List<int>.generate(b.length + 1, (i) => i);
  var current = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    current[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      final deletion = previous[j] + 1;
      final insertion = current[j - 1] + 1;
      final substitution = previous[j - 1] + cost;
      var min = deletion < insertion ? deletion : insertion;
      if (substitution < min) min = substitution;
      current[j] = min;
    }
    final swap = previous;
    previous = current;
    current = swap;
  }
  return previous[b.length];
}

/// Pluriel simple français : « savons » → « savon », « cafés » → « café ».
String _singular(String token) {
  if (token.length <= 3) return token;
  if (token.endsWith('s') || token.endsWith('x')) {
    return token.substring(0, token.length - 1);
  }
  return token;
}

double _tokenScore(String a, String b) {
  if (a == b) return 1;
  final maxLen = math.max(a.length, b.length);
  var best = 1 - _levenshtein(a, b) / maxLen;
  if (a.contains(b) || b.contains(a)) {
    final minLen = math.min(a.length, b.length);
    final contain = 0.8 + 0.15 * (minLen / maxLen);
    if (contain > best) best = contain;
  }
  return best;
}

/// Score de similarité entre 0 et 1.
///
/// Combine similarité de chaîne complète, couverture des mots de la requête
/// (avec pluriel simple) et Jaccard. Ainsi « savons » rapproche « Savon
/// parfumé », « cafe » rapproche « Café moulu ».
double matchScore(String query, String candidate) {
  final q = normalizeForMatch(query);
  final c = normalizeForMatch(candidate);
  if (q.isEmpty || c.isEmpty) return 0;
  if (q == c) return 1;

  final qTokens = q.split(' ').map(_singular).toList();
  final cTokens = c.split(' ').map(_singular).toList();

  final maxLen = math.max(q.length, c.length);
  final minLen = math.min(q.length, c.length);
  final levScore = 1 - _levenshtein(q, c) / maxLen;

  var fullContain = 0.0;
  if (c.contains(q) || q.contains(c)) {
    fullContain = 0.75 + 0.2 * (minLen / maxLen);
  }

  var coverage = 0.0;
  for (final qt in qTokens) {
    var best = 0.0;
    for (final ct in cTokens) {
      final score = _tokenScore(qt, ct);
      if (score > best) best = score;
    }
    coverage += best;
  }
  coverage = qTokens.isEmpty ? 0.0 : coverage / qTokens.length;

  final qSet = qTokens.toSet();
  final cSet = cTokens.toSet();
  final union = qSet.union(cSet).length;
  final jaccard = union == 0 ? 0.0 : qSet.intersection(cSet).length / union;

  var best = coverage * 0.95;
  if (fullContain > best) best = fullContain;
  if (levScore > best) best = levScore;
  if (jaccard > best) best = jaccard;
  return best.clamp(0.0, 1.0);
}

/// Meilleur élément correspondant à [query], ou `null` si aucun ne dépasse
/// [threshold] ou si deux candidats sont trop proches (ambiguïté).
T? bestMatch<T>(
  String query,
  List<T> items,
  String Function(T item) nameOf, {
  double threshold = 0.6,
}) {
  final normalizedQuery = normalizeForMatch(query);
  if (normalizedQuery.isEmpty) return null;

  final scored = <({T item, double score})>[];
  for (final item in items) {
    final normalizedName = normalizeForMatch(nameOf(item));
    if (normalizedName.isEmpty) continue;
    if (normalizedName == normalizedQuery) return item;
    scored.add((item: item, score: matchScore(query, nameOf(item))));
  }
  if (scored.isEmpty) return null;

  scored.sort((a, b) => b.score.compareTo(a.score));
  final top = scored.first;
  if (top.score < threshold) return null;
  if (scored.length > 1 && (top.score - scored[1].score) < 0.04) {
    return null; // ambigu : l'utilisateur choisira manuellement
  }
  return top.item;
}

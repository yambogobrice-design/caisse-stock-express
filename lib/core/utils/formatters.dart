/// Utilitaires de formatage (montants FCFA, dates, pourcentages).
library;

String _groupDigits(int value) {
  final digits = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final remaining = digits.length - i;
    if (i > 0 && remaining % 3 == 0) buffer.write(' ');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// Formate un montant en FCFA : `25 000 FCFA`.
String formatMoney(int amount, {String currency = 'FCFA'}) {
  final sign = amount < 0 ? '-' : '';
  return '$sign${_groupDigits(amount.abs())} $currency';
}

/// Formate un montant sans devise : `25 000`.
String formatNumber(int amount) {
  final sign = amount < 0 ? '-' : '';
  return '$sign${_groupDigits(amount.abs())}';
}

/// Analyse une saisie utilisateur de montant. Retourne `null` si invalide.
int? parseAmount(String input) {
  final cleaned = input.replaceAll(RegExp(r'[\s\u00A0\u202F]'), '');
  if (cleaned.isEmpty) return null;
  if (!RegExp(r'^\d+$').hasMatch(cleaned)) return null;
  final value = int.tryParse(cleaned);
  if (value == null || value < 0) return null;
  return value;
}

String formatDate(DateTime date) {
  final d = date.toLocal();
  return '${_two(d.day)}/${_two(d.month)}/${d.year}';
}

String formatDateIso(String iso) => formatDate(DateTime.parse(iso));

String formatDateTime(DateTime date) {
  final d = date.toLocal();
  return '${_two(d.day)}/${_two(d.month)}/${d.year} à ${_two(d.hour)}:${_two(d.minute)}';
}

String formatDateTimeIso(String iso) => formatDateTime(DateTime.parse(iso));

String formatTime(DateTime date) {
  final d = date.toLocal();
  return '${_two(d.day)}/${_two(d.month)} ${_two(d.hour)}:${_two(d.minute)}';
}

String _two(int value) => value.toString().padLeft(2, '0');

/// Date locale au format `yyyy-MM-dd`.
String formatDateOnly(DateTime date) {
  final d = date.toLocal();
  return '${d.year}-${_two(d.month)}-${_two(d.day)}';
}

String formatPercent(double value) {
  return '${(value * 100).toStringAsFixed(1)} %';
}

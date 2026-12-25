/// Validateurs de formulaires (messages en français).
class Validators {
  static String? requiredText(String? value, {String field = 'Ce champ'}) {
    if (value == null || value.trim().isEmpty) return '$field est obligatoire.';
    return null;
  }

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return "L'adresse e-mail est obligatoire.";
    final regex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!regex.hasMatch(v)) return 'Adresse e-mail invalide.';
    return null;
  }

  static String? password(String? value, {int minLength = 6}) {
    final v = value ?? '';
    if (v.isEmpty) return 'Le mot de passe est obligatoire.';
    if (v.length < minLength) {
      return 'Le mot de passe doit contenir au moins $minLength caractères.';
    }
    return null;
  }

  static String? positiveAmount(String? value, {bool allowZero = false, String field = 'Le montant'}) {
    final parsed = _parse(value);
    if (parsed == null) return '$field est invalide.';
    if (parseAmountHelper(parsed) == null) return '$field est invalide.';
    if (!allowZero && parsed == 0) return '$field doit être supérieur à 0.';
    return null;
  }

  static String? nonNegativeInput(String? value, {String field = 'La quantité'}) {
    final parsed = _parse(value);
    if (parsed == null) return '$field est invalide.';
    if (parsed < 0) return '$field ne peut pas être négatif.';
    return null;
  }

  static String? positiveInt(String? value, {String field = 'La quantité'}) {
    final parsed = _parse(value);
    if (parsed == null) return '$field est invalide.';
    if (parsed <= 0) return '$field doit être supérieure à 0.';
    return null;
  }

  static int? _parse(String? value) {
    final cleaned = (value ?? '').replaceAll(RegExp(r'[\s\u00A0\u202F]'), '');
    if (cleaned.isEmpty) return null;
    return int.tryParse(cleaned);
  }

  /// Convertit une saisie en entier positif ou null.
  static int? parseAmountHelper(int value) => value < 0 ? null : value;
}

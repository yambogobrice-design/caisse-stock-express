/// Erreur métier avec un message compréhensible par l'utilisateur.
class AppFailure implements Exception {
  final String message;
  final String? code;

  const AppFailure(this.message, {this.code});

  @override
  String toString() => message;
}

class ValidationFailure extends AppFailure {
  const ValidationFailure(super.message, {super.code});
}

class NotFoundFailure extends AppFailure {
  const NotFoundFailure(super.message, {super.code});
}

class InsufficientStockFailure extends AppFailure {
  final String productName;
  final int available;
  final int requested;

  const InsufficientStockFailure({
    required this.productName,
    required this.available,
    required this.requested,
  }) : super(
          'Stock insuffisant pour « $productName » : $available disponible(s), $requested demandé(s).',
          code: 'insufficient_stock',
        );
}

class AuthFailure extends AppFailure {
  const AuthFailure(super.message, {super.code});
}

/// Convertit une erreur inconnue en message affichable.
String failureMessage(Object error) {
  if (error is AppFailure) return error.message;
  return 'Une erreur inattendue est survenue. Veuillez réessayer.';
}

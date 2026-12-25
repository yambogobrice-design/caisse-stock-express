import 'dart:math';

import 'package:uuid/uuid.dart';

/// Génère des identifiants UUID v4. Les identifiants sont créés côté client pour
/// que les opérations hors ligne soient synchronisables sans conflit.
class IdGenerator {
  static const Uuid _uuid = Uuid();

  static String newId() => _uuid.v4();

  static String newSessionToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(24, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}

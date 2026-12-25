import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../domain/assistant_backend.dart';

/// Moteur d'IA local (Gemma 4 E2B réel en production, simulé dans les tests).
final assistantBackendProvider = Provider<AssistantBackend>(
  (ref) => ref.watch(appServicesProvider).assistant,
);

/// Disponibilité du modèle sur l'appareil, pour les écrans de réglages/menu.
enum AssistantAvailability { unsupported, notInstalled, installed }

final assistantAvailabilityProvider =
    FutureProvider.autoDispose<AssistantAvailability>((ref) async {
  final backend = ref.watch(assistantBackendProvider);
  if (!backend.isDeviceSupported) {
    return AssistantAvailability.unsupported;
  }
  try {
    final installed = await backend.isModelInstalled();
    return installed
        ? AssistantAvailability.installed
        : AssistantAvailability.notInstalled;
  } catch (_) {
    return AssistantAvailability.notInstalled;
  }
});

String assistantAvailabilityLabel(AssistantAvailability? availability) {
  switch (availability) {
    case AssistantAvailability.installed:
      return 'Modèle ${AssistantModelInfo.displayName} installé • fonctionne hors ligne';
    case AssistantAvailability.notInstalled:
      return 'Modèle non téléchargé (${AssistantModelInfo.sizeLabel})';
    case AssistantAvailability.unsupported:
      return 'Indisponible sur cet appareil (Android 11+ arm64 requis)';
    case null:
      return 'Vérification du modèle local…';
  }
}

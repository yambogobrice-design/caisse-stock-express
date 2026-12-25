import '../domain/assistant_backend.dart';
import '../domain/quick_entry.dart';

/// Implémentation neutre utilisée sur les appareils non compatibles
/// (x86_64, desktop, tests) : la saisie intelligente est indisponible et
/// l'application reste entièrement fonctionnelle.
class UnsupportedAssistantBackend implements AssistantBackend {
  const UnsupportedAssistantBackend();

  static const _message =
      'La saisie intelligente n’est pas disponible sur cet appareil '
      '(Android 11+ arm64 requis).';

  @override
  bool get isDeviceSupported => false;

  @override
  Future<bool> isModelInstalled() async => false;

  @override
  Future<void> downloadModel({
    required void Function(int percent) onProgress,
  }) async {
    throw const QuickEntryException(_message);
  }

  @override
  void cancelDownload() {}

  @override
  Future<void> deleteModel() async {}

  @override
  Future<QuickEntryDraft> interpret(String sentence) async {
    throw const QuickEntryException(_message);
  }
}

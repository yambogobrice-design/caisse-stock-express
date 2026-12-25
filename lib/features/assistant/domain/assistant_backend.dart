import 'quick_entry.dart';

/// Informations affichées sur le modèle embarqué.
class AssistantModelInfo {
  static const String displayName = 'Gemma 4 E2B';

  /// Taille du fichier `.litertlm` générique (catalogue flutter_edge_ai).
  static const int sizeBytes = 2588147712;
  static const String sizeLabel = '2,6 Go';
}

/// Contrat du moteur d'IA local (Gemma 4 E2B via LiteRT-LM).
///
/// L'implémentation réelle vit dans `data/gemma_assistant_backend.dart` ;
/// les tests et les appareils non compatibles utilisent une implémentation
/// simulée/désactivée.
abstract class AssistantBackend {
  /// Vrai si l'appareil peut exécuter le modèle (Android arm64).
  bool get isDeviceSupported;

  /// Vrai si le modèle Gemma 4 E2B est déjà téléchargé sur l'appareil.
  Future<bool> isModelInstalled();

  /// Télécharge et active le modèle. [onProgress] reçoit un pourcentage 0–100.
  ///
  /// Lève [AssistantCancelled] si l'utilisateur annule, ou
  /// [QuickEntryException] en cas d'échec.
  Future<void> downloadModel({required void Function(int percent) onProgress});

  /// Annule le téléchargement en cours, s'il y en a un.
  void cancelDownload();

  /// Supprime le modèle du stockage de l'appareil.
  Future<void> deleteModel();

  /// Analyse une phrase en français et renvoie le brouillon structuré.
  ///
  /// Lève [QuickEntryException] si la phrase est incomprise ou si le modèle
  /// n'est pas disponible.
  Future<QuickEntryDraft> interpret(String sentence);
}

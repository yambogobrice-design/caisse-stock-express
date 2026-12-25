import 'dart:ffi' show Abi;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

import '../domain/assistant_backend.dart';
import '../domain/quick_entry.dart';
import 'quick_entry_parser.dart';
import 'quick_entry_prompt.dart';

/// Exécution locale de Gemma 4 E2B via LiteRT-LM (flutter_edge_ai).
///
/// Le modèle (~2,6 Go) n'est pas embarqué dans l'APK : il est téléchargé à la
/// demande depuis le catalogue épinglé du plugin, puis exécuté hors ligne sur
/// les appareils Android arm64 (Android 11+, minSdk 30). Aucune donnée ne
/// quitte le téléphone.
class GemmaAssistantBackend implements AssistantBackend {
  static final LiteRtLmVariant _variant = LiteRtLmModels.gemma4E2bIt.generic;
  static final String _modelId = _variant.file.installFilename;
  static final ResponseFormat _format = ResponseFormat.jsonSchema(
    quickEntryJsonSchema,
    name: 'quick_entry',
  );

  static const int _maxOutputTokens = 480;

  static const String _unreadableReply =
      'Je n’ai pas bien compris la réponse du modèle. Reformulez la phrase '
      'plus simplement, par exemple : « Dépense 5 000 FCFA de carburant ».';

  Future<void>? _initialization;
  bool _initialized = false;
  CancelToken? _cancelToken;

  @override
  bool get isDeviceSupported {
    if (kIsWeb) return false;
    if (!Platform.isAndroid) return false;
    // Le moteur LiteRT-LM n'est fourni que pour arm64-v8a sur Android.
    return Abi.current() == Abi.androidArm64;
  }

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    final pending = _initialization ??= FlutterEdgeAi.initialize(
      inferenceEngines: const [LiteRtLmEngine()],
    );
    try {
      await pending;
      _initialized = true;
    } catch (_) {
      _initialization = null;
      throw const QuickEntryException(
        'Le moteur d’IA local n’a pas pu démarrer sur cet appareil.',
      );
    }
  }

  @override
  Future<bool> isModelInstalled() async {
    if (!isDeviceSupported) return false;
    await _ensureInitialized();
    return FlutterEdgeAi.isModelInstalled(_modelId);
  }

  @override
  Future<void> downloadModel({
    required void Function(int percent) onProgress,
  }) async {
    if (!isDeviceSupported) {
      throw const QuickEntryException(
        'La saisie intelligente n’est pas disponible sur cet appareil.',
      );
    }
    await _ensureInitialized();
    if (_cancelToken != null) {
      throw const QuickEntryException('Un téléchargement est déjà en cours.');
    }
    final cancelToken = CancelToken();
    _cancelToken = cancelToken;
    try {
      await FlutterEdgeAi.installModelFromCatalog(_variant)
          .withProgress((percent) => onProgress(percent.clamp(0, 100)))
          .withCancelToken(cancelToken)
          .install();
    } catch (error) {
      if (CancelToken.isCancel(error) || error is DownloadCancelledException) {
        throw const AssistantCancelled();
      }
      throw const QuickEntryException(
        'Téléchargement du modèle impossible. Vérifiez votre connexion '
        'Internet et l’espace libre (≈ 2,6 Go), puis réessayez.',
      );
    } finally {
      _cancelToken = null;
    }
  }

  @override
  void cancelDownload() {
    _cancelToken?.cancel('Téléchargement annulé par l’utilisateur.');
  }

  @override
  Future<void> deleteModel() async {
    if (!isDeviceSupported) return;
    await _ensureInitialized();
    try {
      if (await FlutterEdgeAi.isModelInstalled(_modelId)) {
        await FlutterEdgeAi.uninstallModel(_modelId);
      }
    } catch (_) {
      throw const QuickEntryException(
        'Impossible de supprimer le modèle pour le moment. Réessayez.',
      );
    }
  }

  @override
  Future<QuickEntryDraft> interpret(String sentence) async {
    final text = sentence.trim();
    if (text.isEmpty) {
      throw const QuickEntryException('Écrivez une phrase à analyser.');
    }
    if (!isDeviceSupported) {
      throw const QuickEntryException(
        'La saisie intelligente n’est pas disponible sur cet appareil.',
      );
    }
    await _ensureInitialized();
    if (!await FlutterEdgeAi.isModelInstalled(_modelId)) {
      throw const QuickEntryException(
        'Le modèle Gemma 4 E2B n’est pas installé. Téléchargez-le pour '
        'utiliser la saisie intelligente.',
      );
    }

    InferenceModel? model;
    InferenceChat? chat;
    try {
      model = await FlutterEdgeAi.getActiveModel(
        defaults: _variant.runtimeDefaults,
        supportImage: false,
        supportAudio: false,
      );
      final useSchema = model.refusalFor(_format) == null;
      final instruction = useSchema
          ? quickEntrySystemPrompt
          : '$quickEntrySystemPrompt\n\n$quickEntryFallbackInstruction';
      chat = await model.openChat(
        systemInstruction: instruction,
        responseFormat: useSchema ? _format : null,
        topK: 1,
        randomSeed: 7,
        maxOutputTokens: _maxOutputTokens,
        supportImage: false,
        supportAudio: false,
      );
      await chat.addQueryChunk(Message.text(text: text, isUser: true));
      final buffer = StringBuffer();
      await for (final response in chat.generateChatResponseAsync()) {
        if (response is TextResponse) buffer.write(response.token);
      }
      return parseQuickEntryJson(buffer.toString());
    } on QuickEntryException {
      rethrow;
    } on NonConformingStructuredOutputException {
      throw const QuickEntryException(_unreadableReply);
    } on IncompleteStructuredOutputException {
      throw const QuickEntryException(
        'La réponse du modèle est incomplète. Reformulez la phrase plus '
        'simplement.',
      );
    } on ResponseFormatUnsupportedException {
      throw const QuickEntryException(_unreadableReply);
    } on ContextLimitException {
      throw const QuickEntryException(
        'La phrase est trop longue. Reformulez-la en une seule phrase courte.',
      );
    } on NoActiveModelError {
      throw const QuickEntryException(
        'Le modèle Gemma 4 E2B n’est pas actif. Supprimez-le puis '
        'retéléchargez-le depuis la saisie intelligente.',
      );
    } catch (_) {
      throw const QuickEntryException(
        'L’analyse locale a échoué. Vérifiez que le modèle est installé et '
        'que l’appareil a assez de mémoire libre, puis réessayez.',
      );
    } finally {
      try {
        await chat?.close();
      } catch (_) {
        // La libération de mémoire ne doit jamais masquer le résultat.
      }
      try {
        await model?.close();
      } catch (_) {}
    }
  }
}

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

class SpeechService {
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isInitialized = false;

  Future<bool> initialize() async {
    if (_isInitialized) return true;
    try {
      _isInitialized = await _speech.initialize(
        onStatus: (status) => debugPrint('Statut reconnaissance vocale : $status'),
        onError: (error) => debugPrint('Erreur reconnaissance vocale : ${error.errorMsg} (permanent: ${error.permanent})'),
      );
    } catch (e) {
      debugPrint('Exception lors de l initialisation du micro : $e');
      _isInitialized = false;
    }
    return _isInitialized;
  }

  Future<void> startListening(Function(String text) onResultText) async {
    bool available = await initialize();
    
    if (!available) {
      debugPrint("Erreur : La reconnaissance vocale n'est pas disponible ou refusée par iOS.");
      return;
    }

    if (_speech.isListening) return;

    await _speech.listen(
      onResult: (result) {
        if (result.recognizedWords.isNotEmpty) {
          onResultText(result.recognizedWords);
        }
      },
      listenFor: const Duration(hours: 2),
      pauseFor: const Duration(seconds: 10),
      partialResults: true,
      cancelOnError: true,
    );
  }

  Future<void> startListening(Function(String text) onResultText) async {
    bool available = await initialize();
    
    if (!available) {
      debugPrint("Erreur : La reconnaissance vocale n'est pas disponible ou refusée par iOS.");
      return;
    }

    if (_speech.isListening) return;

    await _speech.listen(
      onResult: (result) {
        if (result.recognizedWords.isNotEmpty) {
          // Affiche en direct dans le terminal ce que l'iPhone entend !
          debugPrint("MOTS ENTENDUS : ${result.recognizedWords}");
          onResultText(result.recognizedWords);
        }
      },
      localeId: 'fr_FR', // On force explicitement le français ici maintenant que c'est initialisé
      listenFor: const Duration(hours: 2),
      pauseFor: const Duration(seconds: 10),
      partialResults: true,
      cancelOnError: true,
    );
  }
import 'dart:async';
import 'package:flutter_tts/flutter_tts.dart';
import 'astrozen_api_service.dart';

enum CallVoiceState {
  connecting,
  ready,
  speaking,
  listening,
  paused,
  ended,
}

class AiVoiceConsultationService {
  final FlutterTts _tts = FlutterTts();
  bool _isInitialized = false;
  bool _isSpeaking = false;
  bool _isMuted = false;
  bool _isSpeaker = true;

  Function(CallVoiceState state)? onStateChanged;
  Function(String text)? onTranscriptUpdated;
  Function(double amplitude)? onAudioAmplitude;

  Timer? _amplitudeTimer;

  bool get isSpeaking => _isSpeaking;
  bool get isMuted => _isMuted;
  bool get isSpeaker => _isSpeaker;

  Future<void> initForExpert({
    required String expertId,
    required String expertName,
    required String expertSpec,
  }) async {
    if (_isInitialized) return;

    try {
      await _tts.awaitSynthCompletion(true);

      // Check available languages
      final dynamic langs = await _tts.getLanguages;
      bool hasHiIn = false;
      bool hasEnIn = false;

      if (langs is List) {
        hasHiIn = langs.any((l) => l.toString().contains('hi') || l.toString().contains('hi-IN'));
        hasEnIn = langs.any((l) => l.toString().contains('en-IN') || l.toString().contains('en_IN'));
      }

      if (hasHiIn) {
        await _tts.setLanguage('hi-IN');
      } else if (hasEnIn) {
        await _tts.setLanguage('en-IN');
      } else {
        await _tts.setLanguage('en-US');
      }

      // Configure distinct voice characteristics based on astrologer
      _configureVoicePersona(expertId);

      await _tts.setVolume(1.0);

      _tts.setStartHandler(() {
        _isSpeaking = true;
        onStateChanged?.call(CallVoiceState.speaking);
        _startAmplitudeSimulation();
      });

      _tts.setCompletionHandler(() {
        _isSpeaking = false;
        _stopAmplitudeSimulation();
        onStateChanged?.call(CallVoiceState.ready);
      });

      _tts.setCancelHandler(() {
        _isSpeaking = false;
        _stopAmplitudeSimulation();
        onStateChanged?.call(CallVoiceState.ready);
      });

      _tts.setErrorHandler((msg) {
        _isSpeaking = false;
        _stopAmplitudeSimulation();
        onStateChanged?.call(CallVoiceState.ready);
      });

      _isInitialized = true;
    } catch (_) {
      // In case TTS fails to bind on certain emulators, app still functions smoothly
    }
  }

  void _configureVoicePersona(String expertId) {
    switch (expertId) {
      case '1': // Pt. Rajesh Sharma (Vedic Astrology)
        _tts.setPitch(0.85);
        _tts.setSpeechRate(0.46);
        break;
      case '2': // Meera Devi Joshi (Tarot & Numerology)
        _tts.setPitch(1.18);
        _tts.setSpeechRate(0.48);
        break;
      case '3': // Acharya Suresh Kumar (Palm Reading & KP)
        _tts.setPitch(0.78);
        _tts.setSpeechRate(0.42);
        break;
      case '4': // Dr. Priya Nair (Vastu Shastra)
        _tts.setPitch(1.05);
        _tts.setSpeechRate(0.48);
        break;
      case '5': // Pt. Arvind Tiwari (Lal Kitab & Nadi)
        _tts.setPitch(0.92);
        _tts.setSpeechRate(0.47);
        break;
      default:
        _tts.setPitch(0.90);
        _tts.setSpeechRate(0.46);
    }
  }

  /// Generates and speaks the personalized opening consultation greeting.
  Future<String> playAstrologerGreeting({
    required String expertId,
    required String expertName,
    required String expertSpec,
    required String userName,
    String? zodiacSign,
  }) async {
    final cleanName = userName.trim().isEmpty ? 'Cosmic Seeker' : userName.trim();
    final signText = (zodiacSign != null && zodiacSign.isNotEmpty) ? '$zodiacSign rashi' : 'aapki kundli';

    String greeting;
    switch (expertId) {
      case '1': // Pt. Rajesh Sharma
        greeting = 'Pranam $cleanName ji! Har Har Mahadev. Main Pandit Rajesh Sharma hoon. $signText ke graha dekh raha hoon. Career, vivah ya grah dosh ke vishay mein aap kya poochna chahte hain?';
        break;
      case '2': // Meera Devi Joshi
        greeting = 'Namaste $cleanName ji. Main Meera Devi Joshi hoon. Mystic Tarot aur Numerology ke madhyam se $signText ke shubh sanketon ka aavahan kar rahi hoon. Batayein, aaj dil mein kya prashn hai?';
        break;
      case '3': // Acharya Suresh Kumar
        greeting = 'Ayushman Bhava $cleanName beta! Main Acharya Suresh Kumar hoon. $signText aur sub-lord chakra mere samne hain. Aapke aane wale samay aur bhagya par charcha karte hain.';
        break;
      case '4': // Dr. Priya Nair
        greeting = 'Namaskaram $cleanName ji! Main Dr. Priya Nair hoon. Vastu shastra aur graha urja ke madhyam se aapke jeevan mein sakaratmak badlav ke liye main upasthit hoon. Kahiye.';
        break;
      case '5': // Pt. Arvind Tiwari
        greeting = 'Radhe Radhe $cleanName ji! Main Pandit Arvind Tiwari hoon. Lal Kitab ke saral aur asardar totke $signText ke liye tayar hain. Poochiye apna prashn.';
        break;
      default:
        greeting = 'Pranam $cleanName ji! Main $expertName hoon. $signText ke graha chakra dekh kar satik margdarshan pradan karunga. Kahiye.';
    }

    onTranscriptUpdated?.call(greeting);
    await speak(greeting);
    return greeting;
  }

  /// Sends the seeker's verbal/typed question to Gemini and speaks the astrologer's answer.
  Future<String> askQuestion({
    required String expertName,
    required String expertSpec,
    required String question,
  }) async {
    onStateChanged?.call(CallVoiceState.listening);

    final answer = await AstrozenApiService.chatWithAstrologer(
      expertName: expertName,
      expertSpec: expertSpec,
      message: question,
    );

    // Clean markdown stars/hashtags for spoken audio clarity
    final cleanSpokenText = answer
        .replaceAll(RegExp(r'\*\*|\*|#+|`'), '')
        .replaceAll(RegExp(r'\n+'), ' ')
        .trim();

    onTranscriptUpdated?.call(cleanSpokenText);
    await speak(cleanSpokenText);
    return cleanSpokenText;
  }

  Future<void> speak(String text) async {
    if (_isMuted) return;
    try {
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> stop() async {
    _stopAmplitudeSimulation();
    _isSpeaking = false;
    try {
      await _tts.stop();
    } catch (_) {}
  }

  void toggleMute() {
    _isMuted = !_isMuted;
    if (_isMuted) {
      stop();
    }
  }

  void toggleSpeaker() {
    _isSpeaker = !_isSpeaker;
    _tts.setVolume(_isSpeaker ? 1.0 : 0.3);
  }

  void _startAmplitudeSimulation() {
    _amplitudeTimer?.cancel();
    int tick = 0;
    _amplitudeTimer = Timer.periodic(const Duration(milliseconds: 100), (t) {
      if (!_isSpeaking) {
        t.cancel();
        onAudioAmplitude?.call(0.1);
        return;
      }
      tick++;
      // Natural oscillating voice amplitude
      final amp = 0.3 + 0.6 * ((tick * 17) % 100) / 100.0;
      onAudioAmplitude?.call(amp);
    });
  }

  void _stopAmplitudeSimulation() {
    _amplitudeTimer?.cancel();
    _amplitudeTimer = null;
    onAudioAmplitude?.call(0.05);
  }

  void dispose() {
    _stopAmplitudeSimulation();
    try {
      _tts.stop();
    } catch (_) {}
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Japanese text-to-speech with flutter_tts, which drives the platform's own engine
/// (Google / Samsung TTS on Android, AVSpeech on iOS, SAPI / OneCore on Windows).
class Tts {
  Tts._();
  static final FlutterTts _tts = FlutterTts();
  static Future<bool>? _ready;

  /// Set when there is no Japanese voice, so the UI can say so once instead of staying silent.
  static final ValueNotifier<bool> unavailable = ValueNotifier(false);

  static int _score(Map v) {
    final name = '${v['name']}'.toLowerCase();
    final quality = '${v['quality'] ?? ''}'.toLowerCase();
    var s = 0;
    if (name.contains('natural') || name.contains('neural') || name.contains('enhanced') || name.contains('premium')) s += 4;
    if (quality.contains('enhanced') || quality.contains('premium') || quality.contains('high')) s += 3;
    if (name.contains('network')) s -= 1; // needs internet; local voices answer faster and work offline
    if (name.contains('kyoko') || name.contains('nanami') || name.contains('haruka')) s += 1;
    return s;
  }

  static Future<bool> _init() async {
    try {
      await _tts.awaitSpeakCompletion(false);
      final ok = await _tts.setLanguage('ja-JP');
      final voices = (await _tts.getVoices as List?) ?? const [];
      final ja = [
        for (final v in voices)
          if (v is Map && '${v['locale']}'.toLowerCase().replaceAll('_', '-').startsWith('ja')) v,
      ]..sort((a, b) => _score(b) - _score(a));
      if (ja.isNotEmpty) {
        await _tts.setVoice({'name': '${ja.first['name']}', 'locale': '${ja.first['locale']}'});
      }
      await _tts.setSpeechRate(defaultTargetPlatform == TargetPlatform.iOS ? 0.45 : 0.5);
      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);
      // setLanguage answers 1 (or true) when the engine has Japanese
      return ja.isNotEmpty || ok == 1 || ok == true;
    } catch (_) {
      return false;
    }
  }

  /// Says [text] in Japanese. Returns false when no Japanese voice is available.
  static Future<bool> speak(String text) async {
    text = text.replaceAll(RegExp(r'[～〜~]'), '').trim();
    if (text.isEmpty) return false;
    final ok = await (_ready ??= _init());
    if (!ok) {
      unavailable.value = true;
      return false;
    }
    try {
      await _tts.stop();
      await _tts.speak(text);
      return true;
    } catch (_) {
      return false;
    }
  }
}

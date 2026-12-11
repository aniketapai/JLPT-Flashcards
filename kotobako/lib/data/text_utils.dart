import 'kana.dart';
import 'models.dart';

class RubyParts {
  final String pre, core, rt, post;
  const RubyParts(this.pre, this.core, this.rt, this.post);
}

/// Furigana for a word: keeps leading/trailing kana outside the ruby text.
/// Returns null when the word needs no furigana.
RubyParts? rubyParts(String w, String? r) {
  if (r == null || r.isEmpty || !hasKanji(w)) return null;
  final hw = toHiragana(w), hr = toHiragana(r);
  if (hw.length != w.length) return RubyParts('', w, r, '');
  var a = 0, b = 0;
  while (a < w.length - 1 && a < hr.length && !hasKanji(w[a]) && hw[a] == hr[a]) {
    a++;
  }
  while (b < w.length - a - 1 &&
      b < hr.length - a &&
      !hasKanji(w[w.length - 1 - b]) &&
      hw[hw.length - 1 - b] == hr[hr.length - 1 - b]) {
    b++;
  }
  if (r.length - b < a) return RubyParts('', w, r, '');
  return RubyParts(
    w.substring(0, a),
    w.substring(a, w.length - b),
    r.substring(a, r.length - b),
    w.substring(w.length - b),
  );
}

final RegExp _punct = RegExp(r'^[\s、。！？!?,.「」『』（）()・…〜~ー]+$');
bool isPunct(Token t) => t.m.isEmpty && _punct.hasMatch(t.w);

final RegExp _endMark = RegExp(r'[。！？]$');

String sentenceRomaji(Example ex) {
  final body = ex.tokens.where((t) => !isPunct(t)).map((t) => t.rm).join(' ').replaceAllMapped(
        RegExp(r' ([.,])'),
        (m) => m[1]!,
      );
  final last = ex.tokens.isEmpty ? '' : ex.tokens.last.w;
  return body + (_endMark.hasMatch(last) ? '.' : '');
}

String sentenceText(Example ex) => ex.tokens.map((t) => t.w).join();

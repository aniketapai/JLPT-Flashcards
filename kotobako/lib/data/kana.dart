/// Kana <-> romaji helpers (port of the web app's js/kana.js).
library;

const Map<String, String> _base = {
  'あ': 'a', 'い': 'i', 'う': 'u', 'え': 'e', 'お': 'o',
  'か': 'ka', 'き': 'ki', 'く': 'ku', 'け': 'ke', 'こ': 'ko', 'が': 'ga', 'ぎ': 'gi', 'ぐ': 'gu', 'げ': 'ge', 'ご': 'go',
  'さ': 'sa', 'し': 'shi', 'す': 'su', 'せ': 'se', 'そ': 'so', 'ざ': 'za', 'じ': 'ji', 'ず': 'zu', 'ぜ': 'ze', 'ぞ': 'zo',
  'た': 'ta', 'ち': 'chi', 'つ': 'tsu', 'て': 'te', 'と': 'to', 'だ': 'da', 'ぢ': 'ji', 'づ': 'zu', 'で': 'de', 'ど': 'do',
  'な': 'na', 'に': 'ni', 'ぬ': 'nu', 'ね': 'ne', 'の': 'no',
  'は': 'ha', 'ひ': 'hi', 'ふ': 'fu', 'へ': 'he', 'ほ': 'ho', 'ば': 'ba', 'び': 'bi', 'ぶ': 'bu', 'べ': 'be', 'ぼ': 'bo',
  'ぱ': 'pa', 'ぴ': 'pi', 'ぷ': 'pu', 'ぺ': 'pe', 'ぽ': 'po',
  'ま': 'ma', 'み': 'mi', 'む': 'mu', 'め': 'me', 'も': 'mo',
  'や': 'ya', 'ゆ': 'yu', 'よ': 'yo',
  'ら': 'ra', 'り': 'ri', 'る': 'ru', 'れ': 're', 'ろ': 'ro',
  'わ': 'wa', 'ゐ': 'i', 'ゑ': 'e', 'を': 'o', 'ん': 'n', 'ゔ': 'vu',
  'ぁ': 'a', 'ぃ': 'i', 'ぅ': 'u', 'ぇ': 'e', 'ぉ': 'o', 'ゃ': 'ya', 'ゅ': 'yu', 'ょ': 'yo', 'ゎ': 'wa',
};

const Map<String, String> _digraph = {
  'きゃ': 'kya', 'きゅ': 'kyu', 'きょ': 'kyo', 'ぎゃ': 'gya', 'ぎゅ': 'gyu', 'ぎょ': 'gyo',
  'しゃ': 'sha', 'しゅ': 'shu', 'しょ': 'sho', 'しぇ': 'she', 'じゃ': 'ja', 'じゅ': 'ju', 'じょ': 'jo', 'じぇ': 'je',
  'ちゃ': 'cha', 'ちゅ': 'chu', 'ちょ': 'cho', 'ちぇ': 'che', 'ぢゃ': 'ja', 'ぢゅ': 'ju', 'ぢょ': 'jo',
  'にゃ': 'nya', 'にゅ': 'nyu', 'にょ': 'nyo', 'ひゃ': 'hya', 'ひゅ': 'hyu', 'ひょ': 'hyo',
  'びゃ': 'bya', 'びゅ': 'byu', 'びょ': 'byo', 'ぴゃ': 'pya', 'ぴゅ': 'pyu', 'ぴょ': 'pyo',
  'みゃ': 'mya', 'みゅ': 'myu', 'みょ': 'myo', 'りゃ': 'rya', 'りゅ': 'ryu', 'りょ': 'ryo',
  'ふぁ': 'fa', 'ふぃ': 'fi', 'ふぇ': 'fe', 'ふぉ': 'fo', 'てぃ': 'ti', 'でぃ': 'di', 'とぅ': 'tu', 'どぅ': 'du',
  'うぃ': 'wi', 'うぇ': 'we', 'うぉ': 'wo', 'ゔぁ': 'va', 'ゔぃ': 'vi', 'ゔぇ': 've', 'ゔぉ': 'vo', 'いぇ': 'ye',
};

String toHiragana(String s) => String.fromCharCodes(
      s.runes.map((c) => (c >= 0x30A1 && c <= 0x30F6) ? c - 0x60 : c),
    );

final RegExp _kanjiRe = RegExp(r'[㐀-鿿豈-﫿々]');
bool hasKanji(String s) => _kanjiRe.hasMatch(s);

final Map<String, String> _r2k = () {
  final m = <String, String>{};
  final small = RegExp(r'^[ぁぃぅぇぉゃゅょゎゐゑ]$');
  for (final e in {..._base, ..._digraph}.entries) {
    if (!m.containsKey(e.value) && !small.hasMatch(e.key)) m[e.value] = e.key;
  }
  m.addAll({
    'si': 'し', 'ti': 'ち', 'tu': 'つ', 'hu': 'ふ', 'zi': 'じ', 'di': 'ぢ', 'du': 'づ', 'wo': 'を', 'o': 'お', 'e': 'え',
    'ji': 'じ', 'zu': 'ず',
    'sya': 'しゃ', 'syu': 'しゅ', 'syo': 'しょ', 'tya': 'ちゃ', 'tyu': 'ちゅ', 'tyo': 'ちょ', 'zya': 'じゃ', 'zyu': 'じゅ',
    'zyo': 'じょ', 'jya': 'じゃ', 'jyu': 'じゅ', 'jyo': 'じょ', 'cya': 'ちゃ', 'cyu': 'ちゅ', 'cyo': 'ちょ',
    'la': 'ら', 'li': 'り', 'lu': 'る', 'le': 'れ', 'lo': 'ろ',
    '-': 'ー', 'xtu': 'っ', 'ltu': 'っ', 'xya': 'ゃ', 'xyu': 'ゅ', 'xyo': 'ょ',
  });
  return m;
}();

const Map<String, String> _long = {
  'ā': 'aa', 'ī': 'ii', 'ū': 'uu', 'ē': 'ee', 'ō': 'ou', 'â': 'aa', 'î': 'ii', 'û': 'uu', 'ê': 'ee', 'ô': 'ou',
};

final RegExp _latinOrMark = RegExp(r"[a-z'\-]");
final RegExp _doubleable = RegExp(r'[bcdfghjkmpqrstvwxyz]');
final RegExp _vowelY = RegExp(r'[aeiouy]');

/// Romaji -> hiragana, for searching. Accepts Hepburn and kunrei spellings.
String romajiToHiragana(String input) {
  final s = input.toLowerCase().split('').map((c) => _long[c] ?? c).join();
  final out = StringBuffer();
  String at(int i) => i < s.length ? s[i] : '';
  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (!_latinOrMark.hasMatch(c)) {
      out.write(c);
      i++;
      continue;
    }
    if (c == at(i + 1) && _doubleable.hasMatch(c)) {
      out.write('っ');
      i++;
      continue;
    }
    if (c == 'n' && at(i + 1) == 'n' && !_vowelY.hasMatch(at(i + 2))) {
      out.write('ん');
      i += 2;
      continue;
    }
    if (c == 'n' && at(i + 1) == "'") {
      out.write('ん');
      i += 2;
      continue;
    }
    if (c == 'n' && !_vowelY.hasMatch(at(i + 1))) {
      out.write('ん');
      i++;
      continue;
    }
    if (c == 't' && at(i + 1) == 'c' && at(i + 2) == 'h') {
      out.write('っ');
      i++;
      continue;
    }
    var hit = false;
    for (var len = 3; len >= 1; len--) {
      if (i + len > s.length) continue;
      final chunk = s.substring(i, i + len);
      final k = _r2k[chunk];
      if (k != null) {
        out.write(k);
        i += len;
        hit = true;
        break;
      }
    }
    if (hit) continue;
    out.write(c);
    i++;
  }
  return out.toString();
}

/// Kana -> Hepburn romaji (katakana is read as hiragana; anything else passes through).
String kanaToRomaji(String input) {
  final s = toHiragana(input);
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    final two = i + 1 < s.length ? s.substring(i, i + 2) : '';
    if (c == 'っ') {
      final nextTwo = i + 2 < s.length ? s.substring(i + 1, i + 3) : '';
      final next = _digraph[nextTwo] ?? (i + 1 < s.length ? _base[s[i + 1]] : null);
      if (next != null && RegExp(r'^[a-z]').hasMatch(next)) {
        out.write(next.startsWith('ch') ? 't' : next[0]);
      } else {
        out.write("'");
      }
      continue;
    }
    if (c == 'ー') {
      final m = RegExp(r'[aeiou]$').firstMatch(out.toString());
      out.write(m != null ? m[0] : '-');
      continue;
    }
    if (_digraph.containsKey(two)) {
      out.write(_digraph[two]);
      i++;
      continue;
    }
    if (c == 'ん' && i + 1 < s.length && 'あいうえおやゆよ'.contains(s[i + 1])) {
      out.write("n'");
      continue;
    }
    out.write(_base[c] ?? c);
  }
  return out.toString();
}

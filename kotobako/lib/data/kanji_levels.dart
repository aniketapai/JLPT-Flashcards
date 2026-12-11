/// Which JLPT kanji deck each kanji belongs to, for the coloured underlines.
library;

/// kanji -> 5 / 4 / 3 (the easiest kanji deck it is in). Filled when the deck loads.
Map<String, int> kanjiLevel = {};

final RegExp _kanji = RegExp(r'[一-鿿]');

/// A piece of text for display: [lv] is 5/4/3 for a kanji from that deck, 0 for a kanji in none of them,
/// and null for kana and everything else.
class KanjiRun {
  String t;
  final int? lv;
  KanjiRun(this.t, this.lv);
}

/// Splits [text] into runs. 々 takes the level of the kanji before it.
List<KanjiRun> kanjiRuns(String text) {
  final out = <KanjiRun>[];
  int? prev;
  for (final ch in text.split('')) {
    int? lv;
    if (_kanji.hasMatch(ch)) {
      lv = kanjiLevel[ch] ?? 0;
    } else if (ch == '々') {
      lv = prev;
    }
    prev = lv;
    if (out.isNotEmpty && out.last.lv == null && lv == null) {
      out.last.t += ch;
    } else {
      out.add(KanjiRun(ch, lv));
    }
  }
  return out;
}

/// Legend entries, in display order.
const kanjiLegend = [(5, 'N5'), (4, 'N4'), (3, 'N3'), (0, 'N2+')];

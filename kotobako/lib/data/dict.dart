import 'kana.dart';
import 'models.dart';
import 'text_utils.dart';

/// One dictionary entry: a deck word, a kanji, or a word that only appears inside example sentences.
class DictEntry {
  final String w, r, rm, m;
  final String? pos;
  final bool kanji; // a kanji card's entry
  final List<int> cards = []; // deck cards for this word (easiest level first)
  final List<int> lvs = []; // levels it belongs to (sentence words: levels whose sentences use it)
  final List<int> refs = []; // cards whose example sentence uses this word

  int? get card => cards.isEmpty ? null : cards.first;

  // words with two readings (く、きゅう) match on either
  late final List<String> hrs = toHiragana(r).replaceAll(RegExp(r'[～〜]'), '').split(RegExp(r'、\s*'));
  late final List<String> rms = rm.replaceAll(RegExp(r"['\s~-]"), '').split(',');
  late final String mLow = m.toLowerCase();
  late final List<String> mWords = mLow.split(RegExp(r'[;,()\s/|]+'));
  late final List<String> mSenses = mLow.split(RegExp(r'\s*[;|]\s*'));
  late final String wFlat = w.replaceAll(RegExp(r'[～〜]'), '');

  DictEntry({required this.w, required this.r, required this.rm, required this.m, this.pos, this.kanji = false});
}

class Dictionary {
  final List<DictEntry> entries;
  static const maxResults = 200;

  Dictionary._(this.entries);

  /// Deck words come first (N5, then N4, then N3, then the menu words, so a word in two levels points at the easier card),
  /// then words that only appear inside example sentences, then kanji.
  factory Dictionary.build(List<VocabCard> cards, List<VocabCard> kanji) {
    final map = <String, DictEntry>{};
    for (final c in cards) {
      final e = map.putIfAbsent('${c.word}|${c.kana}',
          () => DictEntry(w: c.word, r: c.kana, rm: c.romaji, m: c.en, pos: c.pos));
      e.cards.add(c.id);
      if (!e.lvs.contains(c.lv)) e.lvs.add(c.lv);
    }
    for (final c in cards) {
      final ex = c.ex;
      if (ex == null) continue;
      for (final t in ex.tokens) {
        if (isPunct(t) || t.m.isEmpty) continue;
        if (c.lv == menuLv && !map.containsKey('${t.w}|${t.r}')) continue; // prices and the like
        final e = map.putIfAbsent('${t.w}|${t.r}', () => DictEntry(w: t.w, r: t.r, rm: t.rm, m: t.m));
        if (e.cards.isEmpty && !e.lvs.contains(c.lv)) e.lvs.add(c.lv);
        if (!e.refs.contains(c.id)) e.refs.add(c.id);
      }
    }
    for (final k in kanji) {
      final e = map.putIfAbsent('kanji|${k.word}',
          () => DictEntry(w: k.word, r: k.kana, rm: k.romaji, m: k.en, pos: 'kanji', kanji: true));
      e.cards.add(k.id);
      if (!e.lvs.contains(k.lv)) e.lvs.add(k.lv);
    }
    return Dictionary._(map.values.toList());
  }

  static final _latin = RegExp(r"^[a-z\s'\-āīūēōâîûêô]+$");

  /// Ranked search over kanji, kana, romaji and English.
  /// [lv] keeps entries from that level; [cardsOnly] keeps deck words (no kanji).
  List<DictEntry> search(String raw, {int? lv, bool cardsOnly = false, int limit = maxResults}) {
    final pool = entries.where((e) => (!cardsOnly || (e.card != null && !e.kanji)) && (lv == null || e.lvs.contains(lv)));
    final q = raw.trim().toLowerCase();
    if (q.isEmpty) {
      return pool.where((e) => e.card != null).take(limit).toList();
    }
    final latin = _latin.hasMatch(q);
    final hira = latin ? romajiToHiragana(q.replaceAll(RegExp(r'\s+'), '')) : toHiragana(q);
    final qFlat = q.replaceAll(RegExp(r"['\s-]"), '');
    final scored = <(double, DictEntry)>[];
    for (final e in pool) {
      var s = 0;
      if (e.w == q || e.wFlat == q || e.hrs.contains(hira)) {
        s = 100;
      } else if (latin && e.rms.contains(qFlat)) {
        s = 95;
      } else if (e.wFlat.startsWith(q) || e.hrs.any((h) => h.startsWith(hira))) {
        s = 70;
      } else if (latin && e.rms.any((r) => r.startsWith(qFlat))) {
        s = 65;
      } else if (e.w.contains(q) || (hira.length > 1 && e.hrs.any((h) => h.contains(hira)))) {
        s = 40;
      }
      if (latin) {
        if (e.mWords.contains(q) || e.mSenses.contains(q)) {
          if (s < 90) s = 90;
        } else if (q.length > 2 && e.mLow.contains(q)) {
          if (s < 30) s = 30;
        }
      }
      if (s > 0) scored.add((s + (e.card != null ? 5 : 0) - (e.kanji ? 3 : 0) - e.w.length * 0.1, e));
    }
    scored.sort((a, b) => b.$1.compareTo(a.$1));
    return [for (final x in scored.take(limit)) x.$2];
  }
}

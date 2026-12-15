/// Data types for the bundled deck and the user's own state.
library;

/// The Menu deck: words for reading Japanese menus. Not a JLPT level, but used like one.
const menuLv = 0;

/// "N4", or "Menu".
String lvName(int lv) => lv == menuLv ? 'Menu' : 'N$lv';

/// A named part of a level deck, in card numbers (only the Menu deck has them).
typedef DeckSection = ({String name, int from, int to});

class Token {
  final String w; // surface form
  final String r; // reading (kana)
  final String m; // meaning (empty for punctuation)
  final String rm; // romaji
  final bool target; // the card's word inside its example sentence

  const Token(this.w, this.r, this.m, this.rm, this.target);

  factory Token.fromJson(Map<String, dynamic> j) => Token(
        j['w'] as String,
        (j['r'] ?? '') as String,
        (j['m'] ?? '') as String,
        (j['rm'] ?? '') as String,
        j['t'] == 1 || j['t'] == true,
      );
}

class Example {
  final String en;
  final List<Token> tokens;
  const Example(this.en, this.tokens);

  factory Example.fromJson(Map<String, dynamic> j) => Example(
        j['en'] as String,
        [for (final t in j['tokens'] as List) Token.fromJson(t as Map<String, dynamic>)],
      );
}

/// A plain (un-tokenised) example from the original Anki deck.
class SourceExample {
  final String ja;
  final String en;
  const SourceExample(this.ja, this.en);
}

/// A word listed on a kanji card that is not one of the vocabulary cards.
class KanjiWord {
  final String w, r, rm, m;
  const KanjiWord(this.w, this.r, this.rm, this.m);
  factory KanjiWord.fromJson(Map<String, dynamic> j) =>
      KanjiWord(j['w'] as String, (j['r'] ?? '') as String, (j['rm'] ?? '') as String, (j['m'] ?? '') as String);
}

/// The kanji-only part of a kanji entry. [vocab] lists the vocabulary cards that use it, easiest first.
class KanjiInfo {
  final String k, on, kun;
  final List<int> vocab;
  final List<KanjiWord> ex;
  const KanjiInfo({required this.k, required this.on, required this.kun, required this.vocab, required this.ex});
}

/// One flashcard: a vocabulary word. A kanji ([kanji] set) is only looked up, never studied; it fills [word] with the kanji,
/// [kana] with its readings and [pos] with "kanji", so lists and pickers can show any card the same way.
class VocabCard {
  final int id;
  final int lv; // JLPT level: 5, 4 or 3 ([menuLv] for the Menu deck)
  final int no; // number within its level deck (1-based)
  final String word;
  final String kana;
  final String romaji;
  final String pos;
  final String en;
  final Example? ex;
  final SourceExample? src;
  final KanjiInfo? kanji;
  final String? note; // menu words: usage, other spellings
  final List<Token> parts; // menu words: the words a compound is made of

  bool get isKanji => kanji != null;

  const VocabCard({
    required this.id,
    this.lv = 3,
    this.no = 0,
    required this.word,
    required this.kana,
    required this.romaji,
    required this.pos,
    required this.en,
    this.ex,
    this.src,
    this.kanji,
    this.note,
    this.parts = const [],
  });

  factory VocabCard.fromJson(Map<String, dynamic> j) {
    final src = j['src'];
    return VocabCard(
      id: j['id'] as int,
      lv: (j['lv'] ?? 3) as int,
      no: (j['no'] ?? j['id']) as int,
      word: j['word'] as String,
      kana: (j['kana'] ?? '') as String,
      romaji: (j['romaji'] ?? '') as String,
      pos: (j['pos'] ?? '') as String,
      en: (j['en'] ?? '') as String,
      ex: j['ex'] == null ? null : Example.fromJson(j['ex'] as Map<String, dynamic>),
      src: src is Map ? SourceExample((src['ja'] ?? '') as String, (src['en'] ?? '') as String) : null,
      note: j['note'] as String?,
      parts: [for (final t in (j['parts'] ?? []) as List) Token.fromJson(t as Map<String, dynamic>)],
    );
  }
}

/// Per-card study record: good / bad counts and the last grade ('g' or 'b').
class CardStat {
  int g;
  int b;
  String? last;
  CardStat({this.g = 0, this.b = 0, this.last});

  factory CardStat.fromJson(Map<String, dynamic> j) =>
      CardStat(g: (j['g'] ?? 0) as int, b: (j['b'] ?? 0) as int, last: j['last'] as String?);
  Map<String, dynamic> toJson() => {'g': g, 'b': b, if (last != null) 'last': last};
  CardStat copy() => CardStat(g: g, b: b, last: last);
}

/// A user-made, named set of cards that can be practised on its own.
class Collection {
  final String id;
  String name;
  String kind; // 'meaning' | 'reading': what practising it asks for
  final List<int> ids;
  final int created;

  Collection({required this.id, required this.name, this.kind = 'meaning', required this.ids, required this.created});

  factory Collection.fromJson(Map<String, dynamic> j) => Collection(
        id: j['id'] as String,
        name: j['name'] as String,
        kind: j['kind'] == 'reading' ? 'reading' : 'meaning',
        ids: [for (final i in j['ids'] as List) i as int],
        created: (j['created'] ?? 0) as int,
      );
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'kind': kind, 'ids': ids, 'created': created};
}

class Settings {
  String dir; // 'jp' | 'en' | 'mix'
  int from;
  int to;
  bool shuffle;
  String filter; // 'all' | 'missed' | 'new'
  bool furi;
  bool rom;
  String? deck; // null = the level range; otherwise a collection id
  int lv; // JLPT level shown: 5, 4 or 3, or [menuLv]
  String study; // 'meaning' | 'reading'
  bool sentKanji; // underline kanji in example sentences by level too
  final Map<String, List<int>> ranges; // lv -> [from, to], kept while another is shown

  Settings({
    this.lv = 3,
    this.study = 'meaning',
    this.sentKanji = true,
    Map<String, List<int>>? ranges,
    this.dir = 'jp',
    this.from = 1,
    this.to = 20,
    this.shuffle = false,
    this.filter = 'all',
    this.furi = true,
    this.rom = true,
    this.deck,
  }) : ranges = ranges ?? {};

  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
        lv: (j['lv'] ?? 3) as int,
        study: (j['study'] ?? 'meaning') as String,
        sentKanji: (j['sentKanji'] ?? true) as bool,
        ranges: {
          for (final e in ((j['ranges'] ?? {}) as Map).entries)
            if (!(e.key as String).startsWith('k')) // ranges of the old kanji mode
              e.key as String: [for (final v in e.value as List) v as int],
        },
        dir: (j['dir'] ?? 'jp') as String,
        from: (j['from'] ?? 1) as int,
        to: (j['to'] ?? 20) as int,
        shuffle: (j['shuffle'] ?? false) as bool,
        filter: (j['filter'] ?? 'all') as String,
        furi: (j['furi'] ?? true) as bool,
        rom: (j['rom'] ?? true) as bool,
        deck: j['deck'] as String?,
      );
  Map<String, dynamic> toJson() => {
        'lv': lv,
        'study': study,
        'sentKanji': sentKanji,
        'ranges': ranges,
        'dir': dir,
        'from': from,
        'to': to,
        'shuffle': shuffle,
        'filter': filter,
        'furi': furi,
        'rom': rom,
        'deck': deck,
      };
}

class Session {
  final List<int> queue;
  final Map<int, String> dirs; // card id -> 'jp' | 'en'
  final int total;
  int good;
  int bad;
  final List<int> missed;
  int seen;
  final String label; // what this session is drilling, for the summary screen
  final String? src; // the deck, range and filter it was started from (null for a one-off)

  Session({
    required this.queue,
    required this.dirs,
    required this.total,
    this.good = 0,
    this.bad = 0,
    List<int>? missed,
    this.seen = 0,
    this.label = '',
    this.src,
  }) : missed = missed ?? [];

  factory Session.fromJson(Map<String, dynamic> j) => Session(
        queue: [for (final i in j['queue'] as List) i as int],
        dirs: {for (final e in (j['dirs'] as Map).entries) int.parse(e.key as String): e.value as String},
        total: j['total'] as int,
        good: (j['good'] ?? 0) as int,
        bad: (j['bad'] ?? 0) as int,
        missed: [for (final i in (j['missed'] ?? []) as List) i as int],
        seen: (j['seen'] ?? 0) as int,
        label: (j['label'] ?? '') as String,
        src: j['src'] as String?,
      );
  Map<String, dynamic> toJson() => {
        'queue': queue,
        'dirs': {for (final e in dirs.entries) '${e.key}': e.value},
        'total': total,
        'good': good,
        'bad': bad,
        'missed': missed,
        'seen': seen,
        'label': label,
        'src': src,
      };
}

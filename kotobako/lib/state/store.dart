import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../data/dict.dart';
import '../data/kana.dart';
import '../data/kanji_levels.dart';
import '../data/models.dart';
import '../data/text_utils.dart';
import '../services/local_db.dart';
import '../services/tts.dart';

typedef _Deck = ({
  List<VocabCard> cards,
  List<VocabCard> kanji,
  Map<String, int> kanjiLevel,
  Map<int, List<DeckSection>> sections,
});

final _tilde = RegExp(r'[～〜]');

/// A kanji (looked up in the dictionary, never studied), shaped like a word card: word = the kanji, kana = its on and kun readings.
VocabCard _kanjiCard(Map<String, dynamic> j) {
  final on = (j['on'] ?? '') as String;
  final kun = (j['kun'] ?? '') as String;
  final readings = [toHiragana(on.replaceAll(_tilde, '')), kun.replaceAll(_tilde, '').replaceAll('・', '')]
      .where((s) => s.isNotEmpty)
      .join('、');
  return VocabCard(
    id: j['id'] as int,
    lv: j['lv'] as int,
    no: j['no'] as int,
    word: j['k'] as String,
    kana: readings,
    romaji: kanaToRomaji(readings).replaceAll(RegExp(r'、\s*'), ', '),
    pos: 'kanji',
    en: (j['en'] ?? '') as String,
    kanji: KanjiInfo(
      k: j['k'] as String,
      on: on,
      kun: kun,
      vocab: [for (final v in (j['vocab'] ?? []) as List) v as int],
      ex: [for (final w in (j['ex'] ?? []) as List) KanjiWord.fromJson(w as Map<String, dynamic>)],
    ),
  );
}

_Deck _parseDeck(String raw) {
  final j = jsonDecode(raw) as Map<String, dynamic>;
  return (
    cards: [for (final c in j['cards'] as List) VocabCard.fromJson(c as Map<String, dynamic>)],
    kanji: [for (final k in (j['kanji'] ?? []) as List) _kanjiCard(k as Map<String, dynamic>)],
    kanjiLevel: {for (final e in ((j['kanjiLevel'] ?? {}) as Map).entries) e.key as String: e.value as int},
    sections: {
      for (final l in (j['levels'] ?? []) as List)
        l['lv'] as int: [
          for (final s in (l['sections'] ?? []) as List)
            (name: s['name'] as String, from: s['from'] as int, to: s['to'] as int),
        ],
    },
  );
}

/// JLPT levels in the deck, easiest first, then the Menu deck.
const levels = [5, 4, 3, menuLv];

/// Two ways to study a word: its meaning (either direction), or the reading of its kanji (always from Japanese).
const modes = {'meaning': 'Meaning', 'reading': 'Reading'};

/// How far a card has got: never graded, or last graded Good / Bad.
enum CardStatus { fresh, good, bad }

/// App-wide state: the deck, settings, per-card stats, the current session and the user's collections.
/// Everything except undo history is saved to the local database ([LocalDb]).
class AppStore extends ChangeNotifier {
  static late AppStore instance;

  final List<VocabCard> cards; // vocabulary, N5 then N4 then N3, then menu words
  final List<VocabCard> kanji; // only looked up in the dictionary, with their JLPT level
  final Map<int, VocabCard> byId; // words
  final Map<int, VocabCard> kanjiById;
  late final Dictionary dict = Dictionary.build(cards, kanji);
  final LocalDb db;
  final Map<int, List<DeckSection>> _sections;
  late final Map<int, List<VocabCard>> _pools = {
    for (final lv in levels) lv: cards.where((c) => c.lv == lv).toList(),
  };

  Settings settings;
  // Meaning and reading are graded separately: knowing what a word means is not knowing how to read it.
  final Map<int, CardStat> stats; // meaning
  final Map<int, CardStat> readStats; // reading
  final List<Collection> collections;
  Session? session;
  ({String mode, Session session})? _parked; // the other mode's session, picked up again on switching back
  bool flipped = false;
  int tab = 0; // 0 study · 1 dictionary · 2 collections
  final List<String> _history = []; // undo snapshots (not persisted)
  final _rand = Random();

  /// Cards in the current level (the range slider's maximum).
  int get n => levelSize(settings.lv);
  int levelSize(int lv) => _pools[lv]?.length ?? 0;

  /// The current level's named parts (empty for the JLPT levels).
  List<DeckSection> get sections => _sections[settings.lv] ?? const [];

  /// Card ids of level [lv], numbers [from]..[to] (1-based, inclusive).
  List<int> levelIds(int lv, int from, int to) {
    final pool = _pools[lv] ?? const <VocabCard>[];
    return [for (final c in pool.sublist(min(from - 1, pool.length), min(to, pool.length))) c.id];
  }

  bool get canUndo => _history.isNotEmpty;

  bool get reading => settings.study == 'reading';
  Map<int, CardStat> statsOf(String mode) => mode == 'reading' ? readStats : stats;

  /// Whether a word can be studied in [mode] (default: the current one). A word written in kana only has
  /// no kanji reading to practise (menu words like あり〼 and 〆 do need one).
  bool canStudy(int id, [String? mode]) {
    final c = byId[id];
    return c != null && ((mode ?? settings.study) != 'reading' || hasKanji(c.word) || (c.lv == menuLv && c.kana != c.word));
  }

  AppStore._(this.cards, this.kanji, this._sections, this.db, this.settings, this.stats, this.readStats, this.collections, this.session)
      : byId = {for (final c in cards) c.id: c},
        kanjiById = {for (final k in kanji) k.id: k};

  /// Status in [mode] (default: the current one).
  CardStatus status(int id, [String? mode]) {
    final st = statsOf(mode ?? settings.study)[id];
    return st == null ? CardStatus.fresh : (st.last == 'b' ? CardStatus.bad : CardStatus.good);
  }

  /// Meaning and reading together: a miss on either one counts.
  CardStatus wordStatus(int id) => _worst([for (final m in modes.keys) status(id, m)]);

  /// A dictionary entry's status: a word in two levels has two cards, and a miss on either one counts.
  CardStatus entryStatus(DictEntry e) => e.kanji ? CardStatus.fresh : _worst(e.cards.map(wordStatus));

  static CardStatus _worst(Iterable<CardStatus> all) {
    var s = CardStatus.fresh;
    for (final x in all) {
      if (x == CardStatus.bad) return x;
      if (x == CardStatus.good) s = x;
    }
    return s;
  }

  /// "N4 #12" or "N5 kanji #3".
  static String cardLabel(VocabCard c) => '${lvName(c.lv)}${c.isKanji ? ' kanji' : ''} #${c.no}';

  /// The vocabulary cards that use a kanji (easiest first).
  List<VocabCard> kanjiWords(VocabCard k) => [
        for (final id in k.kanji?.vocab ?? const <int>[])
          if (byId[id] != null) byId[id]!,
      ];

  static Future<AppStore> load() async {
    final raw = await rootBundle.loadString('assets/deck.json');
    final deck = await compute(_parseDeck, raw);
    kanjiLevel = deck.kanjiLevel;
    final db = await LocalDb.open();
    Map<String, dynamic> saved = {};
    try {
      saved = jsonDecode(await db.read() ?? '{}') as Map<String, dynamic>;
    } catch (_) {}

    Settings settings = Settings();
    final stats = <int, CardStat>{}, readStats = <int, CardStat>{};
    final cols = <Collection>[];
    Session? session;
    ({String mode, Session session})? parked;
    try {
      if (saved['settings'] is Map) settings = Settings.fromJson(saved['settings'] as Map<String, dynamic>);
      for (final e in ((saved['stats'] ?? {}) as Map).entries) {
        stats[int.parse(e.key as String)] = CardStat.fromJson(e.value as Map<String, dynamic>);
      }
      for (final e in ((saved['readStats'] ?? {}) as Map).entries) {
        readStats[int.parse(e.key as String)] = CardStat.fromJson(e.value as Map<String, dynamic>);
      }
      for (final c in (saved['collections'] ?? []) as List) {
        cols.add(Collection.fromJson(c as Map<String, dynamic>));
      }
      if (saved['session'] is Map) session = Session.fromJson(saved['session'] as Map<String, dynamic>);
      if (saved['parked'] case {'mode': String mode, 'session': Map<String, dynamic> j}) {
        parked = (mode: mode, session: Session.fromJson(j));
      }
    } catch (_) {
      // corrupt or older data: keep whatever parsed
    }
    final s = AppStore._(deck.cards, deck.kanji, deck.sections, db, settings, stats, readStats, cols, session);
    final tab = saved['tab'];
    if (tab is int && tab >= 0 && tab <= 2) s.tab = tab;
    if (!levels.contains(s.settings.lv)) s.settings.lv = 3;
    if (!modes.containsKey(s.settings.study)) s.settings.study = 'meaning';
    // collections made when kanji had their own cards: each kanji becomes the word its card was studied through
    for (final c in cols) {
      if (!c.ids.any(s.kanjiById.containsKey)) continue;
      final ids = <int>{
        for (final id in c.ids)
          if (s.kanjiById[id] case final k?) ...k.kanji!.vocab.take(1) else id,
      };
      c.ids
        ..clear()
        ..addAll(ids);
    }
    if (s.settings.deck != null && s.collectionById(s.settings.deck!)?.kind != s.settings.study) s.settings.deck = null;
    // a saved session may hold ids from an older deck
    bool usable(Session x) => x.queue.every(s.byId.containsKey) && x.missed.every(s.byId.containsKey);
    if (s.session != null && !usable(s.session!)) s.session = null;
    if (parked != null && usable(parked.session)) s._parked = parked;
    s.setRange(s.settings.from, s.settings.to, notify: false);
    if (s.session == null) s.startSession(notify: false);
    instance = s;
    return s;
  }

  // ---------- persistence ----------
  Timer? _saveT;
  void _changed() {
    notifyListeners();
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 300), save);
  }

  /// Writes everything to the local database now. Returns when it is on disk.
  Future<void> save() {
    _saveT?.cancel();
    return db.write(jsonEncode({
      'saved': DateTime.now().millisecondsSinceEpoch,
      'settings': settings.toJson(),
      'stats': {for (final e in stats.entries) '${e.key}': e.value.toJson()},
      'readStats': {for (final e in readStats.entries) '${e.key}': e.value.toJson()},
      'collections': [for (final c in collections) c.toJson()],
      'session': session?.toJson(),
      if (_parked case final k?) 'parked': {'mode': k.mode, 'session': k.session.toJson()},
      'tab': tab,
    }));
  }

  // ---------- navigation ----------
  void showTab(int t) {
    tab = t;
    _changed();
  }

  // ---------- settings ----------
  void setRange(num from, num to, {String? which, bool notify = true}) {
    var f = from.round().clamp(1, n);
    var t = to.round().clamp(1, n);
    if (f > t) {
      if (which == 'to') {
        f = t;
      } else {
        t = f;
      }
    }
    settings.from = f;
    settings.to = t;
    if (notify) _changed();
  }

  /// Switch to level [lv]; each level keeps its own range.
  void setLevel(int lv) {
    if (!levels.contains(lv) || (lv == settings.lv && settings.deck == null)) return;
    settings.ranges['${settings.lv}'] = [settings.from, settings.to];
    settings.lv = lv;
    final r = settings.ranges['$lv'] ?? const [1, 20];
    setRange(r[0], r[1], notify: false);
    settings.deck = null;
    startSession();
  }

  /// Change mode without starting anything; the session left behind is kept for later.
  void _switchStudy(String mode) {
    if (mode == settings.study) return;
    if (session != null) _parked = (mode: settings.study, session: session!);
    settings.study = mode;
  }

  /// Switch between studying meanings and readings of the level's words, resuming where that mode was left.
  void setMode(String mode) {
    if (mode == settings.study || !modes.containsKey(mode)) return;
    final back = _parked?.mode == mode ? _parked!.session : null;
    _switchStudy(mode);
    settings.deck = null; // a collection belongs to one mode
    if (back != null && back.queue.isNotEmpty && back.src == _sourceKey) {
      session = back;
      _history.clear();
      flipped = false;
      _changed();
    } else {
      startSession();
    }
  }

  void toggleSentKanji() {
    settings.sentKanji = !settings.sentKanji;
    _changed();
  }

  String _pickDir() => reading ? 'jp' : settings.dir == 'mix' ? (_rand.nextBool() ? 'jp' : 'en') : settings.dir;

  void setDir(String d) {
    settings.dir = d;
    final s = session;
    if (s != null) {
      s.dirs.clear();
      for (final id in s.queue) {
        s.dirs[id] = _pickDir();
      }
    }
    _changed();
  }

  void toggleFuri() {
    settings.furi = !settings.furi;
    _changed();
  }

  void toggleRom() {
    settings.rom = !settings.rom;
    _changed();
  }

  void setShuffle(bool v) {
    settings.shuffle = v;
    _changed();
  }

  void setFilter(String f) {
    settings.filter = f;
    _changed();
  }

  void setDeck(String? collectionId) {
    settings.deck = collectionId;
    final kind = collectionId == null ? null : collectionById(collectionId)?.kind;
    if (kind != null && kind != settings.study) {
      _switchStudy(kind);
      startSession(); // the open session was for the other mode
    } else {
      _changed();
    }
  }

  /// Short description of what "Start" will drill.
  String get deckLabel {
    final c = settings.deck == null ? null : collectionById(settings.deck!);
    return c != null
        ? c.name
        : '${lvName(settings.lv)} #${settings.from}–${settings.to}';
  }

  /// What "Start" drills, as a key: a parked session is only resumed while the same thing is selected.
  String get _sourceKey =>
      '${settings.deck ?? '${settings.lv}:${settings.from}-${settings.to}'}|${settings.filter}';

  /// "N3 words": the level deck the range applies to.
  String get levelLabel => '${lvName(settings.lv)} words';

  // ---------- session ----------
  /// Cards that "Start" would put in a session with the current deck + filter.
  List<int> candidateIds() {
    final c = settings.deck == null ? null : collectionById(settings.deck!);
    final base = c != null ? c.ids : levelIds(settings.lv, settings.from, settings.to);
    return base.where((id) {
      if (!canStudy(id)) return false;
      final st = statsOf(settings.study)[id];
      if (settings.filter == 'missed') return st != null && st.last == 'b';
      if (settings.filter == 'new') return st == null;
      return true;
    }).toList();
  }

  void startSession({List<int>? ids, String? label, bool notify = true}) {
    var list = ids ?? candidateIds();
    if (settings.shuffle) list = [...list]..shuffle(_rand);
    session = Session(
      queue: List.of(list),
      dirs: {for (final id in list) id: _pickDir()},
      total: list.length,
      label: label ?? deckLabel,
      src: ids == null ? _sourceKey : null,
    );
    _history.clear();
    flipped = false;
    if (notify) _changed();
  }

  VocabCard? get current {
    final s = session;
    return (s == null || s.queue.isEmpty) ? null : byId[s.queue.first];
  }

  String dirFor(VocabCard c) => session?.dirs[c.id] ?? (settings.dir == 'en' ? 'en' : 'jp');

  void flip() {
    if (current == null) return;
    flipped = !flipped;
    notifyListeners();
  }

  void grade(bool ok) {
    final s = session;
    if (s == null || s.queue.isEmpty) return;
    // Good moves straight on, even unflipped; Bad on an unflipped card flips it first so you see the answer
    if (!ok && !flipped) return flip();
    final head = s.queue.first;
    final stats = statsOf(settings.study);
    _history.add(jsonEncode({'s': s.toJson(), 'id': head, 'st': stats[head]?.toJson()}));
    if (_history.length > 300) _history.removeAt(0);
    final id = s.queue.removeAt(0);
    final st = stats.putIfAbsent(id, CardStat.new);
    s.seen++;
    if (ok) {
      s.good++;
      st.g++;
      st.last = 'g';
    } else {
      s.bad++;
      st.b++;
      st.last = 'b';
      if (!s.missed.contains(id)) s.missed.add(id);
      // comes back after a few cards (or at the end if the queue is short)
      final pos = min(s.queue.length, 4 + _rand.nextInt(4));
      s.queue.insert(pos, id);
    }
    flipped = false;
    _changed();
  }

  void undo() {
    if (_history.isEmpty) return;
    final h = jsonDecode(_history.removeLast()) as Map<String, dynamic>;
    session = Session.fromJson(h['s'] as Map<String, dynamic>);
    final id = h['id'] as int;
    final stats = statsOf(settings.study); // history is cleared when the mode changes
    if (h['st'] != null) {
      stats[id] = CardStat.fromJson(h['st'] as Map<String, dynamic>);
    } else {
      stats.remove(id);
    }
    flipped = false;
    _changed();
  }

  void practiceMissed() {
    final s = session;
    if (s != null && s.missed.isNotEmpty) startSession(ids: [...s.missed], label: '${s.label} · missed');
  }

  void studySingle(int id) {
    final c = byId[id];
    if (c == null) return;
    tab = 0;
    if (!canStudy(id)) _switchStudy('meaning'); // kana only: no reading to ask for
    startSession(ids: [id], label: cardLabel(c));
  }

  /// Says the current card, or its example sentence.
  void speakCurrent({bool sentence = false}) {
    final c = current;
    if (c != null) Tts.speak(sentence && c.ex != null ? sentenceText(c.ex!) : c.word);
  }

  // ---------- collections ----------
  Collection? collectionById(String id) {
    for (final c in collections) {
      if (c.id == id) return c;
    }
    return null;
  }

  bool inAnyCollection(int cardId) => collections.any((c) => c.ids.contains(cardId));

  Collection createCollection(String name, {List<int> ids = const [], String? kind}) {
    final c = Collection(
      id: '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_rand.nextInt(1 << 20).toRadixString(36)}',
      name: name.trim(),
      kind: kind ?? settings.study,
      ids: [...ids],
      created: DateTime.now().millisecondsSinceEpoch,
    );
    collections.insert(0, c);
    _changed();
    return c;
  }

  /// The collection a card's bookmark adds to: the oldest one for the current mode.
  Collection? get quickCollection {
    Collection? best;
    for (final c in collections) {
      if (c.kind == settings.study && (best == null || c.created < best.created)) best = c;
    }
    return best;
  }

  /// Puts a card into the current mode's collection (made on first use), or takes it out again.
  ({Collection collection, bool added}) quickAdd(int cardId) {
    final c = quickCollection ?? createCollection(reading ? 'Reading words' : 'Meaning words');
    final added = !c.ids.contains(cardId);
    setInCollection(c, cardId, added);
    return (collection: c, added: added);
  }

  void setCollectionKind(Collection c, String kind) {
    c.kind = kind;
    if (settings.deck == c.id && settings.study != kind) {
      setMode(kind); // it was being studied the other way
    } else {
      _changed();
    }
  }

  void renameCollection(Collection c, String name) {
    c.name = name.trim();
    _changed();
  }

  void deleteCollection(Collection c) {
    collections.remove(c);
    if (settings.deck == c.id) settings.deck = null;
    _changed();
  }

  /// Puts a deleted collection back where it was (for the snackbar undo).
  void restoreCollection(Collection c, int index) {
    collections.insert(index.clamp(0, collections.length), c);
    _changed();
  }

  void setInCollection(Collection c, int cardId, bool on) {
    if (on && !c.ids.contains(cardId)) {
      c.ids.add(cardId);
    } else if (!on) {
      c.ids.remove(cardId);
    }
    _changed();
  }

  void addToCollection(Collection c, Iterable<int> ids) {
    for (final id in ids) {
      if (!c.ids.contains(id)) c.ids.add(id);
    }
    _changed();
  }

  void insertInCollection(Collection c, int index, int cardId) {
    if (c.ids.contains(cardId)) return;
    c.ids.insert(index.clamp(0, c.ids.length), cardId);
    _changed();
  }

  void reorderCollection(Collection c, int oldIndex, int newIndex) {
    final id = c.ids.removeAt(oldIndex);
    c.ids.insert(newIndex.clamp(0, c.ids.length), id); // newIndex is already adjusted for the removal
    _changed();
  }

  /// Make [c] the study deck in the mode it is for, start a session over it and jump to the Study tab.
  void practiceCollection(Collection c, {String filter = 'all'}) {
    _switchStudy(c.kind);
    settings.deck = c.id;
    settings.filter = filter;
    tab = 0;
    startSession();
  }

  /// How many cards of [ids] were last graded good / bad / never studied in [mode].
  /// Words that can't be studied in it (kana only, when reading) are left out.
  ({int good, int bad, int fresh}) tally(Iterable<int> ids, String mode) {
    var g = 0, b = 0, f = 0;
    for (final id in ids) {
      if (!canStudy(id, mode)) continue;
      final st = statsOf(mode)[id];
      if (st == null) {
        f++;
      } else if (st.last == 'b') {
        b++;
      } else {
        g++;
      }
    }
    return (good: g, bad: b, fresh: f);
  }
}

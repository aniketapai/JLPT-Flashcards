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

typedef _Deck = ({List<VocabCard> cards, List<VocabCard> kanji, Map<String, int> kanjiLevel});

final _tilde = RegExp(r'[～〜]');

/// A kanji card, shaped like a word card: word = the kanji, kana = its on and kun readings.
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
  );
}

/// JLPT levels in the deck, easiest first.
const levels = [5, 4, 3];
const modes = {'words': 'Words', 'kanji': 'Kanji'};

/// How far a card has got: never graded, or last graded Good / Bad.
enum CardStatus { fresh, good, bad }

/// App-wide state: the deck, settings, per-card stats, the current session and the user's collections.
/// Everything except undo history is saved to the local database ([LocalDb]).
class AppStore extends ChangeNotifier {
  static late AppStore instance;

  final List<VocabCard> cards; // vocabulary, N5 then N4 then N3
  final List<VocabCard> kanji; // kanji cards, same order
  final Map<int, VocabCard> byId;
  late final Dictionary dict = Dictionary.build(cards, kanji);
  final LocalDb db;
  late final Map<String, Map<int, List<VocabCard>>> _pools = {
    'words': {for (final lv in levels) lv: cards.where((c) => c.lv == lv).toList()},
    'kanji': {for (final lv in levels) lv: kanji.where((c) => c.lv == lv).toList()},
  };

  Settings settings;
  final Map<int, CardStat> stats;
  final List<Collection> collections;
  Session? session;
  bool flipped = false;
  int tab = 0; // 0 study · 1 dictionary · 2 collections
  final List<String> _history = []; // undo snapshots (not persisted)
  final _rand = Random();

  /// Cards in the current level and mode (the range slider's maximum).
  int get n => levelSize(settings.lv, settings.mode);
  int levelSize(int lv, [String mode = 'words']) => _pools[mode]?[lv]?.length ?? 0;

  /// Card ids of level [lv] (words or kanji), numbers [from]..[to] (1-based, inclusive).
  List<int> levelIds(int lv, int from, int to, [String mode = 'words']) {
    final pool = _pools[mode]?[lv] ?? const <VocabCard>[];
    return [for (final c in pool.sublist(min(from - 1, pool.length), min(to, pool.length))) c.id];
  }
  bool get canUndo => _history.isNotEmpty;

  AppStore._(this.cards, this.kanji, this.db, this.settings, this.stats, this.collections, this.session)
      : byId = {for (final c in cards) c.id: c, for (final k in kanji) k.id: k};

  CardStatus status(int id) {
    final st = stats[id];
    return st == null ? CardStatus.fresh : (st.last == 'b' ? CardStatus.bad : CardStatus.good);
  }

  /// A dictionary entry's status: a word in two levels has two cards, and a miss on either one counts.
  CardStatus entryStatus(DictEntry e) {
    var s = CardStatus.fresh;
    for (final id in e.cards) {
      final x = status(id);
      if (x == CardStatus.bad) return x;
      if (x == CardStatus.good) s = x;
    }
    return s;
  }

  /// "N4 #12" or "N5 kanji #3".
  static String cardLabel(VocabCard c) => 'N${c.lv}${c.isKanji ? ' kanji' : ''} #${c.no}';

  /// The vocabulary cards a kanji card is studied through (easiest first).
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
    final stats = <int, CardStat>{};
    final cols = <Collection>[];
    Session? session;
    try {
      if (saved['settings'] is Map) settings = Settings.fromJson(saved['settings'] as Map<String, dynamic>);
      for (final e in ((saved['stats'] ?? {}) as Map).entries) {
        stats[int.parse(e.key as String)] = CardStat.fromJson(e.value as Map<String, dynamic>);
      }
      for (final c in (saved['collections'] ?? []) as List) {
        cols.add(Collection.fromJson(c as Map<String, dynamic>));
      }
      if (saved['session'] is Map) session = Session.fromJson(saved['session'] as Map<String, dynamic>);
    } catch (_) {
      // corrupt or older data: keep whatever parsed
    }
    final s = AppStore._(deck.cards, deck.kanji, db, settings, stats, cols, session);
    final tab = saved['tab'];
    if (tab is int && tab >= 0 && tab <= 2) s.tab = tab;
    if (!levels.contains(s.settings.lv)) s.settings.lv = 3;
    if (!modes.containsKey(s.settings.mode)) s.settings.mode = 'words';
    if (s.settings.deck != null && s.collectionById(s.settings.deck!) == null) s.settings.deck = null;
    // a saved session may hold ids from an older deck
    if (s.session != null && s.session!.queue.any((id) => !s.byId.containsKey(id))) s.session = null;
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
      'collections': [for (final c in collections) c.toJson()],
      'session': session?.toJson(),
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

  static String _rangeKey(String mode, int lv) => mode == 'kanji' ? 'k$lv' : '$lv';

  /// Switch to level [lv] and/or [mode] ('words' | 'kanji'); each combination keeps its own range.
  void setLevel(int lv, [String? mode]) {
    mode ??= settings.mode;
    if (!levels.contains(lv) || !modes.containsKey(mode)) return;
    if (lv == settings.lv && mode == settings.mode && settings.deck == null) return;
    settings.ranges[_rangeKey(settings.mode, settings.lv)] = [settings.from, settings.to];
    settings.lv = lv;
    settings.mode = mode;
    final r = settings.ranges[_rangeKey(mode, lv)] ?? const [1, 20];
    setRange(r[0], r[1], notify: false);
    settings.deck = null;
    startSession();
  }

  void setMode(String mode) => setLevel(settings.lv, mode);

  void toggleSentKanji() {
    settings.sentKanji = !settings.sentKanji;
    _changed();
  }

  String _pickDir() => settings.dir == 'mix' ? (_rand.nextBool() ? 'jp' : 'en') : settings.dir;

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
    _changed();
  }

  /// Short description of what "Start" will drill.
  String get deckLabel {
    final c = settings.deck == null ? null : collectionById(settings.deck!);
    return c != null
        ? c.name
        : 'N${settings.lv}${settings.mode == 'kanji' ? ' kanji' : ''} #${settings.from}–${settings.to}';
  }

  /// "N3 words" / "N5 kanji": the level deck the range applies to.
  String get levelLabel => 'N${settings.lv} ${settings.mode == 'kanji' ? 'kanji' : 'words'}';

  // ---------- session ----------
  /// Cards that "Start" would put in a session with the current deck + filter.
  List<int> candidateIds() {
    final c = settings.deck == null ? null : collectionById(settings.deck!);
    final pool = _pools[settings.mode]![settings.lv]!;
    final base = c != null
        ? c.ids.where(byId.containsKey).toList()
        : [for (final card in pool.sublist(min(settings.from - 1, pool.length), min(settings.to, pool.length))) card.id];
    return base.where((id) {
      final st = stats[id];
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
    startSession(ids: [id], label: cardLabel(c));
  }

  /// Says the current card. Kanji are learnt through their word, so a kanji card says its key word.
  void speakCurrent({bool sentence = false}) {
    var c = current;
    if (c == null) return;
    if (c.isKanji) {
      final words = kanjiWords(c);
      if (sentence) {
        final withEx = words.where((w) => w.ex != null);
        if (withEx.isNotEmpty) {
          Tts.speak(sentenceText(withEx.first.ex!));
          return;
        }
      }
      c = words.isEmpty ? c : words.first;
    }
    Tts.speak(sentence && c.ex != null ? sentenceText(c.ex!) : c.word);
  }

  // ---------- collections ----------
  Collection? collectionById(String id) {
    for (final c in collections) {
      if (c.id == id) return c;
    }
    return null;
  }

  bool inAnyCollection(int cardId) => collections.any((c) => c.ids.contains(cardId));

  Collection createCollection(String name, {List<int> ids = const []}) {
    final c = Collection(
      id: DateTime.now().microsecondsSinceEpoch.toRadixString(36),
      name: name.trim(),
      ids: [...ids],
      created: DateTime.now().millisecondsSinceEpoch,
    );
    collections.insert(0, c);
    _changed();
    return c;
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

  /// Make [c] the study deck, start a session over it and jump to the Study tab.
  void practiceCollection(Collection c, {String filter = 'all'}) {
    settings.deck = c.id;
    settings.filter = filter;
    tab = 0;
    startSession();
  }

  /// How many cards of [ids] were last graded good / bad / never studied.
  ({int good, int bad, int fresh}) tally(Iterable<int> ids) {
    var g = 0, b = 0, f = 0;
    for (final id in ids) {
      final st = stats[id];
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

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kotobako/data/kana.dart';
import 'package:kotobako/data/kanji_levels.dart';
import 'package:kotobako/data/text_utils.dart';
import 'package:kotobako/main.dart';
import 'package:kotobako/services/local_db.dart';
import 'package:kotobako/services/local_db_io.dart';
import 'package:kotobako/state/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('kana', () {
    test('romaji to hiragana', () {
      expect(romajiToHiragana('jiken'), 'じけん');
      expect(romajiToHiragana('kitte'), 'きって');
      expect(romajiToHiragana("kon'ya"), 'こんや');
      expect(romajiToHiragana('shinbun'), 'しんぶん');
      expect(romajiToHiragana('tsuduku'), 'つづく');
    });
    test('katakana to hiragana', () => expect(toHiragana('カタカナ'), 'かたかな'));
    test('furigana split keeps okurigana outside', () {
      final r = rubyParts('食べる', 'たべる')!;
      expect([r.pre, r.core, r.rt, r.post], ['', '食', 'た', 'べる']);
      expect(rubyParts('のんびり', 'のんびり'), isNull);
    });
  });

  group('store', () {
    late AppStore store;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      store = await AppStore.load();
    });
    // a delayed save must not land in the next test's storage
    tearDown(() => store.save());

    test('loads the deck and builds the dictionary', () {
      expect(store.n, greaterThan(1800));
      expect(store.dict.search('jiken').first.w, '事件');
      expect(store.dict.search('incident').any((e) => e.w == '事件'), isTrue);
    });

    test('grading bad requeues the card and undo restores it', () {
      store.setRange(1, 10);
      store.startSession();
      final first = store.current!.id;
      store.grade(false); // first press only flips
      expect(store.flipped, isTrue);
      store.grade(false);
      expect(store.session!.queue.contains(first), isTrue);
      expect(store.stats[first]!.last, 'b');
      store.undo();
      expect(store.current!.id, first);
      expect(store.stats[first], isNull);
    });

    test('menu deck: its own cards, sections, notes and parts', () {
      store.setLevel(0);
      expect(store.n, greaterThan(2500));
      expect(store.deckLabel, 'Menu #1–20');
      expect(store.sections.first.from, 1);
      expect(store.sections.last.to, store.n);
      final sunagimo = store.dict.search('砂肝', lv: 0).first;
      expect(sunagimo.r, 'すなぎも');
      final c = store.byId[sunagimo.card]!;
      expect(c.ex!.tokens.any((t) => t.target && t.w == '砂肝'), isTrue);
      final shoyu = store.cards.firstWhere((c) => c.word == '豚骨醤油');
      expect([for (final t in shoyu.parts) t.w], ['豚骨', '醤油']);
      // the old ます sign has no kanji in it but still has a reading to learn
      expect(store.canStudy(store.cards.firstWhere((c) => c.word == '〼').id, 'reading'), isTrue);
      expect(store.dict.entries.any((e) => e.w == '680円'), isFalse);
    });

    test('collections: create, add, practise, delete', () {
      final c = store.createCollection('  Hard verbs ', ids: [5, 9]);
      expect(c.name, 'Hard verbs');
      store.addToCollection(c, [9, 12]);
      expect(c.ids, [5, 9, 12]);
      store.practiceCollection(c);
      expect(store.settings.deck, c.id);
      expect(store.session!.queue.toSet(), {5, 9, 12});
      expect(store.deckLabel, 'Hard verbs');
      store.reorderCollection(c, 0, 2);
      expect(c.ids, [9, 12, 5]);
      store.deleteCollection(c);
      expect(store.collections, isEmpty);
      expect(store.settings.deck, isNull);
    });

    test('levels: each has its own cards and range', () {
      expect(store.levelSize(5), 687);
      expect(store.levelSize(4), 639);
      expect(store.levelSize(3), 1893);
      store.setRange(5, 30);
      store.setLevel(5);
      expect([store.settings.from, store.settings.to], [1, 20]);
      expect(AppStore.cardLabel(store.current!), 'N5 #1');
      store.setLevel(3);
      expect([store.settings.from, store.settings.to], [5, 30]); // N3 range came back
      expect(store.current!.id, 5); // N3 ids are unchanged, so old progress still applies
    });

    test('reading mode: kanji words only, always from Japanese, its own progress', () {
      store.setLevel(5);
      store.setRange(155, 170); // has both kanji and kana-only words
      store.setDir('en');
      store.startSession();
      store.grade(true);
      final meaning = store.session!;
      final graded = store.stats.keys.single;

      store.setMode('reading');
      expect(store.session!.total, lessThan(16));
      expect(store.session!.queue.every((id) => hasKanji(store.byId[id]!.word)), isTrue);
      expect(store.session!.dirs.values.toSet(), {'jp'});
      final first = store.current!.id;
      store.grade(true);
      expect(store.readStats.keys.single, first);
      expect(store.stats.keys.single, graded); // meaning progress untouched
      store.undo();
      expect(store.readStats, isEmpty);

      store.setMode('meaning'); // the session left behind comes back
      expect(store.session, same(meaning));
      expect(store.settings.dir, 'en');

      store.setMode('reading');
      store.studySingle(50161); // ゆっくりと has no kanji
      expect(store.settings.study, 'meaning');
    });

    test('kanji in old collections become the word they were studied through', () async {
      SharedPreferences.setMockInitialValues({
        PrefsDb.key: '{"settings":{"mode":"kanji","ranges":{"k5":[1,9]}},'
            '"collections":[{"id":"a","name":"K","ids":[150029,50284,150006]}]}',
      });
      final s = await AppStore.load();
      expect(s.collections.single.ids, [50284, 50376]);
      expect(s.settings.ranges, isEmpty);
      expect(s.dict.search('南', cardsOnly: true).any((e) => e.kanji), isFalse);
    });

    test('collections belong to a mode: adding follows it, practising switches to it', () {
      store.setLevel(5);
      store.setMode('reading');
      final id = store.current!.id;
      final r = store.quickAdd(id).collection;
      expect([r.name, r.kind], ['Reading words', 'reading']);
      store.setMode('meaning');
      final m = store.quickAdd(store.current!.id).collection;
      expect([m.name, m.kind], ['Meaning words', 'meaning']);
      expect(r.ids, [id]);
      store.practiceCollection(r);
      expect(store.reading, isTrue);
      expect(store.session!.queue, [id]);
      store.setMode('meaning'); // leaves the reading collection
      expect(store.settings.deck, isNull);
      store.setDeck(r.id);
      expect(store.reading, isTrue);
      expect(store.session!.queue, [id]);
      expect(store.quickAdd(id).added, isFalse);
      expect(r.ids, isEmpty);
    });

    test('good moves on without flipping', () {
      store.startSession();
      final first = store.current!.id;
      store.grade(true);
      expect(store.flipped, isFalse);
      expect(store.current!.id, isNot(first));
      expect(store.stats[first]!.last, 'g');
    });

    test('dictionary: levels, kanji entries, either reading', () {
      expect(store.dict.search('taberu', lv: 5).first.w, '食べる');
      expect(store.dict.search('食べる', lv: 3).where((e) => e.w == '食べる'), isEmpty);
      final k = store.dict.search('一').firstWhere((e) => e.kanji);
      expect(k.card, greaterThan(100000));
      expect(kanjiLevel['一'], 5);
      expect(kanaToRomaji('きって'), 'kitte');
    });

    test('collections survive a reload', () async {
      store.createCollection('Saved', ids: [1, 2, 3]);
      store.save();
      final again = await AppStore.load();
      expect(again.collections.single.name, 'Saved');
      expect(again.collections.single.ids, [1, 2, 3]);
    });

    test('file database: progress, collections and the tab survive a restart', () async {
      final dir = await Directory.systemTemp.createTemp('kotobako_db_test');
      addTearDown(() {
        LocalDb.override = null;
        dir.deleteSync(recursive: true);
      });
      final file = File('${dir.path}/kotobako-db.json');
      // old data in preferences is carried over the first time
      SharedPreferences.setMockInitialValues({
        PrefsDb.key: '{"stats":{"7":{"g":1,"b":0,"last":"g"}}}',
      });
      LocalDb.override = FileDb(file, legacy: await PrefsDb.open());
      final a = await AppStore.load();
      expect(a.status(7), CardStatus.good);

      a.startSession(ids: [50001, 50002]);
      a.grade(true); // 50001 good
      a.flip();
      a.grade(false); // 50002 bad
      a.createCollection('Mine', ids: [50001]);
      a.showTab(1);
      await a.save();
      expect(file.existsSync(), isTrue);

      LocalDb.override = FileDb(file); // a new launch, without the old preferences
      final b = await AppStore.load();
      expect(b.status(50001), CardStatus.good);
      expect(b.status(50002), CardStatus.bad);
      expect(b.status(50003), CardStatus.fresh);
      expect(b.status(7), CardStatus.good);
      expect(b.collections.single.name, 'Mine');
      expect(b.tab, 1);
      // a word in the dictionary shows the status of its card
      final e = b.dict.entries.firstWhere((e) => e.cards.contains(50002));
      expect(b.entryStatus(e), CardStatus.bad);

      // a damaged file falls back to the backup of the save before it
      await b.save();
      file.writeAsStringSync('{broken');
      final c = await AppStore.load();
      expect(c.status(50002), CardStatus.bad);
      expect(c.collections.single.name, 'Mine');
    });
  });

  testWidgets('app boots to the study screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() => AppStore.load());
    await tester.pumpWidget(const KotobakoApp());
    await tester.pumpAndSettle();
    expect(find.text('Study'), findsWidgets);
    expect(find.text('Collections'), findsWidgets);
    await tester.tap(find.text('Collections').last);
    await tester.pumpAndSettle();
    expect(find.text('New collection'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  testWidgets('phone: flip a card, make a collection, practise it', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = (await tester.runAsync(() => AppStore.load()))!;
    await tester.pumpWidget(const KotobakoApp());
    await tester.pumpAndSettle();

    // flip shows the back with example + word breakdown
    await tester.tap(find.text('Flip'));
    await tester.pumpAndSettle();
    expect(find.text('EXAMPLE'), findsOneWidget);
    expect(find.text('WORDS · tap to hear'), findsOneWidget);

    // the bookmark adds to the collection for the current mode, made on first use
    await tester.tap(find.byIcon(Icons.bookmark_add_outlined).first);
    await tester.pumpAndSettle();
    expect(store.collections.single.ids, [store.current!.id]);
    expect(store.collections.single.name, 'Meaning words');
    store.renameCollection(store.collections.single, 'Food words');
    ScaffoldMessenger.of(tester.element(find.byType(NavigationBar))).clearSnackBars();
    await tester.pumpAndSettle();

    // collections tab -> detail -> practise
    await tester.tap(find.text('Collections').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food words'));
    await tester.pumpAndSettle();
    expect(find.text('Practise 1'), findsOneWidget);
    await tester.tap(find.text('Practise 1'));
    await tester.pumpAndSettle();
    expect(store.tab, 0);
    expect(store.session!.total, 1);
    expect(find.text('Food words'), findsOneWidget); // deck label on the study screen

    // study options sheet lists the collection
    await tester.tap(find.byIcon(Icons.tune));
    await tester.pumpAndSettle();
    expect(find.text('N3 words range'), findsOneWidget);
    expect(find.textContaining('Start · 1 card'), findsOneWidget);
  });

  testWidgets('phone: reading card, kanji dictionary entry', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = (await tester.runAsync(() => AppStore.load()))!;
    store.setLevel(5);
    await tester.pumpWidget(const KotobakoApp());
    await tester.pumpAndSettle();
    expect(find.text('JP → EN'), findsWidgets);
    await tester.tap(find.text('Meaning'));
    await tester.pumpAndSettle();
    expect(store.reading, isTrue);
    expect(find.textContaining('How do you read it?'), findsOneWidget);
    expect(find.text('JP → EN'), findsNothing);
    await tester.tap(find.text('Flip'));
    await tester.pumpAndSettle();
    expect(find.text(store.current!.kana), findsOneWidget);

    await tester.tap(find.text('Dictionary').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '一');
    await tester.pumpAndSettle();
    await tester.tap(find.text('N5 kanji #1').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('kun:'), findsOneWidget);
    expect(find.text('Collection'), findsNothing); // looked up only, not studied
    expect(find.byTooltip('Listen'), findsOneWidget);
  });
}

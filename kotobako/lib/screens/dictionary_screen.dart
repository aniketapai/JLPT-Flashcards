import 'package:material_ui/material_ui.dart';

import '../data/dict.dart';
import '../data/models.dart';
import '../data/text_utils.dart';
import '../services/tts.dart';
import '../state/store.dart';
import '../theme.dart';
import '../widgets/collection_picker.dart';
import '../widgets/furigana.dart';
import '../widgets/kanji_text.dart';
import '../widgets/status.dart';

class DictionaryScreen extends StatefulWidget {
  const DictionaryScreen({super.key});

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
  final _q = TextEditingController();
  final store = AppStore.instance;
  List<DictEntry> _results = [];
  DictEntry? _sel;
  int? _lv; // level filter, null = all

  @override
  void initState() {
    super.initState();
    _results = store.dict.search('');
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _search(String v) => setState(() {
        _results = store.dict.search(v, lv: _lv);
        _sel = _results.isEmpty ? null : _results.first;
      });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SafeArea(
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 820;
        // rebuilt when progress changes, so the green / red marks stay current
        final list = ListenableBuilder(
          listenable: store,
          builder: (context, _) => ListView.builder(
          padding: const EdgeInsets.only(bottom: 24),
          itemCount: _results.length,
          itemBuilder: (context, i) {
            final e = _results[i];
            return _ResultTile(
              e: e,
              selected: wide && identical(e, _sel),
              onTap: () {
                if (wide) {
                  setState(() => _sel = e);
                } else {
                  Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => Scaffold(
                      appBar: AppBar(),
                      body: EntryDetail(entry: e),
                    ),
                  ));
                }
              },
            );
          },
          ),
        );
        final total = store.dict.entries.length;
        final more = _results.length == Dictionary.maxResults ? '+' : '';
        final search = Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _q,
            onChanged: _search,
            textInputAction: TextInputAction.search,
            style: jp(size: 17),
            decoration: InputDecoration(
              hintText: 'Kanji, kana, romaji or English',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _q.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _q.clear();
                        _search('');
                      },
                    ),
              helperText: '${_results.length}$more of $total entries',
              helperStyle: TextStyle(color: p.muted),
            ),
          ),
        );
        final filter = Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                const ButtonSegment(value: -1, label: Text('All')),
                for (final lv in levels) ButtonSegment(value: lv, label: Text(lvName(lv))),
              ],
              selected: {_lv ?? -1},
              onSelectionChanged: (v) {
                _lv = v.first == -1 ? null : v.first;
                _search(_q.text);
              },
            ),
          ),
        );
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Column(children: [search, filter, Expanded(child: list)])),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 12, 16, 16),
                          child: Container(
                            decoration: BoxDecoration(
                              color: p.card,
                              border: Border.all(color: p.line),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: _sel == null
                                ? Center(child: Text('Select a word to see details.', style: TextStyle(color: p.muted)))
                                : EntryDetail(key: ValueKey(_sel), entry: _sel!),
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(children: [search, filter, Expanded(child: list)]),
          ),
        );
      }),
    );
  }
}

class _ResultTile extends StatelessWidget {
  final DictEntry e;
  final bool selected;
  final VoidCallback onTap;
  const _ResultTile({required this.e, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final status = AppStore.instance.entryStatus(e);
    final sc = statusColor(context, status);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Material(
        color: selected ? p.card : (sc?.withValues(alpha: .08) ?? Colors.transparent),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: selected ? p.line : Colors.transparent),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            // studied words get a bar on the left: green = known, red = missed
            decoration: BoxDecoration(border: Border(left: BorderSide(color: sc ?? Colors.transparent, width: 3))),
            padding: const EdgeInsets.fromLTRB(9, 9, 12, 9),
            child: Row(
              children: [
                SizedBox(
                  width: 104,
                  child: KanjiText(e.w,
                      style: jp(size: 18, height: 1.4, color: sc), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.m, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                      Text('${e.r} · ${e.rm}', style: jp(size: 12, color: p.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (status != CardStatus.fresh) ...[StatusMark(status, size: 13), const SizedBox(width: 6)],
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  decoration: BoxDecoration(border: Border.all(color: p.line), borderRadius: BorderRadius.circular(20)),
                  child: Text(
                    e.card == null
                        ? 'sentence'
                        : '${AppStore.instance.inAnyCollection(e.card!) ? '★ ' : ''}${AppStore.cardLabel((AppStore.instance.byId[e.card!] ?? AppStore.instance.kanjiById[e.card!])!)}',
                    style: TextStyle(fontSize: 10, color: p.muted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full detail for a dictionary entry: reading, meaning, the cards it is, and example sentences.
/// A kanji entry also lists its readings and the words that use it.
class EntryDetail extends StatelessWidget {
  final DictEntry entry;
  const EntryDetail({super.key, required this.entry});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final store = AppStore.instance;
    final e = entry;
    // a kanji is only looked up here; words can be studied and collected
    final cards = [if (!e.kanji) for (final id in e.cards) store.byId[id]!];
    final kCard = e.kanji ? store.kanjiById[e.cards.first] : null;
    final kWords = kCard == null ? const <VocabCard>[] : store.kanjiWords(kCard);
    // a kanji's examples are the sentences of the words it is used in
    final ids = kCard != null ? [for (final w in kWords) w.id] : <int>{...e.cards, ...e.refs}.toList();
    final examples = [for (final id in ids) store.byId[id]!].where((c) => c.ex != null).take(6).toList();
    // a kanji on its own has many readings: say the easiest word that uses it instead
    void say() => Tts.speak(kCard != null && kWords.isNotEmpty ? kWords.first.word : e.w);
    final small = TextStyle(fontSize: 12, color: p.muted);

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Row(
            children: [
              Flexible(child: KanjiText(e.w, style: jp(size: 40, weight: FontWeight.w500, height: 1.35))),
              const SizedBox(width: 12),
              IconButton.outlined(
                tooltip: 'Listen',
                onPressed: say,
                style: IconButton.styleFrom(side: BorderSide(color: p.line)),
                icon: const Icon(Icons.volume_up_outlined, size: 20),
              ),
            ],
          ),
          if (kCard != null)
            Wrap(spacing: 16, children: [
              if (kCard.kanji!.on.isNotEmpty)
                Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: p.muted), children: [
                  const TextSpan(text: 'on: '),
                  TextSpan(text: kCard.kanji!.on, style: jp(size: 15, color: p.fg)),
                ])),
              if (kCard.kanji!.kun.isNotEmpty)
                Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: p.muted), children: [
                  const TextSpan(text: 'kun: '),
                  TextSpan(text: kCard.kanji!.kun, style: jp(size: 15, color: p.fg)),
                ])),
            ])
          else
            Text.rich(TextSpan(children: [
              TextSpan(text: e.r, style: jp(size: 18)),
              TextSpan(text: '  ${e.rm}', style: TextStyle(fontSize: 14, color: p.muted)),
            ])),
          const SizedBox(height: 10),
          Text(e.m, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w500)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (e.pos != null && e.pos!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                  decoration: BoxDecoration(border: Border.all(color: p.line), borderRadius: BorderRadius.circular(20)),
                  child: Text(e.pos!, style: TextStyle(fontSize: 11, color: p.muted)),
                ),
              const KanjiLegend(),
            ],
          ),
          for (final card in cards)
            if (card.note != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(card.note!, style: TextStyle(fontSize: 14, height: 1.5, color: p.muted)),
              ),
          // one row per card (a word can be in two levels)
          for (final card in cards) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(AppStore.cardLabel(card), style: small),
                StatusPill(card.id, mode: 'meaning'),
                if (store.canStudy(card.id, 'reading')) StatusPill(card.id, mode: 'reading'),
                OutlinedButton.icon(
                  onPressed: () => showCollectionPicker(context, card),
                  icon: Icon(store.inAnyCollection(card.id) ? Icons.bookmark : Icons.bookmark_add_outlined, size: 18),
                  label: const Text('Collection'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    store.studySingle(card.id);
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  },
                  icon: const Icon(Icons.school_outlined, size: 18),
                  label: const Text('Study'),
                ),
              ],
            ),
          ],
          if (cards.isEmpty && kCard == null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Appears in example sentences'
                '${e.lvs.isEmpty ? '' : ' (${([...e.lvs]..sort((a, b) => b - a)).map(lvName).join(', ')})'}'
                ' but isn’t one of the cards.',
                style: small,
              ),
            ),
          if (kCard != null) ...[
            const SizedBox(height: 16),
            Divider(color: p.line),
            const SizedBox(height: 8),
            for (final w in kWords)
              _WordLine(
                  w: w.word, sub: '${w.kana} · ${w.romaji}', m: w.en, mark: kCard.word, lv: w.lv, status: store.wordStatus(w.id)),
            for (final w in kCard.kanji!.ex) _WordLine(w: w.w, sub: '${w.r} · ${w.rm}', m: w.m, mark: kCard.word),
          ],
          for (final c in examples) ...[
            const SizedBox(height: 16),
            Divider(color: p.line),
            const SizedBox(height: 12),
            FuriganaSentence(ex: c.ex!, size: 18, showRuby: store.settings.furi, klv: store.settings.sentKanji),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(child: Text(sentenceRomaji(c.ex!), style: TextStyle(fontSize: 13, color: p.muted))),
                IconButton(
                  tooltip: 'Play sentence',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Tts.speak(sentenceText(c.ex!)),
                  icon: Icon(Icons.volume_up_outlined, size: 18, color: p.muted),
                ),
              ],
            ),
            Text(c.ex!.en, style: const TextStyle(fontSize: 13)),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                onPressed: () {
                  store.studySingle(c.id);
                  Navigator.of(context).popUntil((r) => r.isFirst);
                },
                child: Text('${c.word} · ${AppStore.cardLabel(c)}', style: small),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A word using a kanji, in a kanji entry. Tap to hear it.
class _WordLine extends StatelessWidget {
  final String w, sub, m, mark;
  final int? lv;
  final CardStatus status;
  const _WordLine(
      {required this.w, required this.sub, required this.m, required this.mark, this.lv, this.status = CardStatus.fresh});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => Tts.speak(w),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 56),
              child: KanjiText(w, style: jp(size: 17, height: 1.4, color: statusColor(context, status)), mark: mark),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$sub${lv == null ? '' : '  ${lvName(lv!)}'}', style: jp(size: 11, color: p.muted)),
                  Text(m, style: const TextStyle(fontSize: 13, height: 1.3)),
                ],
              ),
            ),
            StatusMark(status),
            const SizedBox(width: 6),
            Icon(Icons.volume_up_outlined, size: 14, color: p.muted),
          ],
        ),
      ),
    );
  }
}

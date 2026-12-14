import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/text_utils.dart';
import '../services/tts.dart';
import '../state/store.dart';
import '../theme.dart';
import '../widgets/collection_picker.dart';
import '../widgets/furigana.dart';
import '../widgets/kanji_text.dart';
import '../widgets/status.dart';
import 'study_options.dart';

const _dirLabels = {'jp': 'JP → EN', 'en': 'EN → JP', 'mix': 'Mixed'};

class StudyScreen extends StatelessWidget {
  const StudyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store.session;
        final card = store.current;
        final left = s?.queue.length ?? 0;
        final mode = (s == null || s.total == 0)
            ? _Mode.empty
            : card == null
                ? _Mode.done
                : store.flipped
                    ? _Mode.back
                    : _Mode.front;
        final dir = card == null ? store.settings.dir : store.dirFor(card);
        final key = '${mode.name}:${card?.id}:$dir:${s?.seen}';

        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.space): store.flip,
            const SingleActivator(LogicalKeyboardKey.enter): store.flip,
            const SingleActivator(LogicalKeyboardKey.arrowRight): () => store.grade(true),
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () => store.grade(false),
            const SingleActivator(LogicalKeyboardKey.keyZ): store.undo,
            const SingleActivator(LogicalKeyboardKey.backspace): store.undo,
            const SingleActivator(LogicalKeyboardKey.keyP): store.speakCurrent,
            const SingleActivator(LogicalKeyboardKey.keyP, shift: true): () => store.speakCurrent(sentence: true),
            const SingleActivator(LogicalKeyboardKey.keyF): store.toggleFuri,
            const SingleActivator(LogicalKeyboardKey.keyR): store.toggleRom,
            const SingleActivator(LogicalKeyboardKey.keyU): store.toggleSentKanji,
            const SingleActivator(LogicalKeyboardKey.keyK): () =>
                store.setMode(store.settings.mode == 'kanji' ? 'words' : 'kanji'),
            const SingleActivator(LogicalKeyboardKey.digit5): () => store.setLevel(5),
            const SingleActivator(LogicalKeyboardKey.digit4): () => store.setLevel(4),
            const SingleActivator(LogicalKeyboardKey.digit3): () => store.setLevel(3),
            const SingleActivator(LogicalKeyboardKey.digit2): () => store.grade(true),
            const SingleActivator(LogicalKeyboardKey.digit1): () => store.grade(false),
            const SingleActivator(LogicalKeyboardKey.keyD): () {
              const order = ['jp', 'en', 'mix'];
              store.setDir(order[(order.indexOf(store.settings.dir) + 1) % 3]);
            },
            const SingleActivator(LogicalKeyboardKey.keyB): () {
              final c = store.current;
              if (c != null) showCollectionPicker(context, c);
            },
            const SingleActivator(LogicalKeyboardKey.keyN): () => store.startSession(),
            const SingleActivator(LogicalKeyboardKey.keyM): store.practiceMissed,
          },
          child: Focus(
            autofocus: true,
            child: SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        _TopBar(), // not const: it reads the store, so it must rebuild with it
                        _Progress(session: s, left: left),
                        const SizedBox(height: 12),
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            transitionBuilder: (child, a) => FadeTransition(
                              opacity: a,
                              child: SlideTransition(
                                position: Tween(begin: const Offset(0, 0.015), end: Offset.zero).animate(a),
                                child: child,
                              ),
                            ),
                            child: _SwipeCard(
                              key: ValueKey(key),
                              canSwipe: mode == _Mode.front || mode == _Mode.back,
                              onTap: mode == _Mode.front ? store.flip : null,
                              child: switch (mode) {
                                _Mode.empty => _EmptyFace(),
                                _Mode.done => _DoneFace(session: s!),
                                _Mode.front => _FrontFace(card: card!, dir: dir),
                                _Mode.back => _BackFace(card: card!, dir: dir),
                              },
                            ),
                          ),
                        ),
                        _Actions(left: left),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

enum _Mode { empty, done, front, back }


class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final p = context.pal;
    final inCollection = store.settings.deck != null;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => showStudyOptions(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(inCollection ? 'Collection' : 'Kotobako · ${store.levelLabel}',
                        style: TextStyle(fontSize: 11, color: p.muted, letterSpacing: .6)),
                    Row(
                      children: [
                        if (inCollection) ...[Icon(Icons.bookmark, size: 18, color: p.fg), const SizedBox(width: 4)],
                        Flexible(
                          child: Text(
                            store.deckLabel,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: -0.3),
                          ),
                        ),
                        Icon(Icons.expand_more, color: p.muted),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              const order = ['jp', 'en', 'mix'];
              final next = order[(order.indexOf(store.settings.dir) + 1) % 3];
              store.setDir(next);
            },
            style: TextButton.styleFrom(
              side: BorderSide(color: p.line),
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text(_dirLabels[store.settings.dir]!, style: const TextStyle(fontSize: 13)),
          ),
          IconButton(
            tooltip: 'Study options',
            onPressed: () => showStudyOptions(context),
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  final Session? session;
  final int left;
  const _Progress({required this.session, required this.left});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = session;
    final frac = (s == null || s.total == 0) ? 0.0 : (s.total - s.queue.toSet().length) / s.total;
    final small = TextStyle(fontSize: 12, color: p.muted);
    Widget dot(Color c) => Container(
          width: 7,
          height: 7,
          margin: const EdgeInsets.only(right: 5),
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        );
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: frac),
            duration: const Duration(milliseconds: 250),
            builder: (context, v, _) =>
                LinearProgressIndicator(value: v, minHeight: 3, backgroundColor: p.line, color: p.fg),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: Text(s == null ? '' : '$left left · ${s.total} in session', style: small)),
            dot(p.good),
            Text('${s?.good ?? 0}', style: small),
            const SizedBox(width: 14),
            dot(p.bad),
            Text('${s?.bad ?? 0}', style: small),
          ],
        ),
      ],
    );
  }
}

/// The card container. Tap to flip; swipe right for Good, left for Bad.
class _SwipeCard extends StatefulWidget {
  final Widget child;
  final bool canSwipe;
  final VoidCallback? onTap;
  const _SwipeCard({super.key, required this.child, required this.canSwipe, this.onTap});

  @override
  State<_SwipeCard> createState() => _SwipeCardState();
}

class _SwipeCardState extends State<_SwipeCard> with SingleTickerProviderStateMixin {
  double _dx = 0;
  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))
    ..addListener(() => setState(() => _dx = _from * (1 - Curves.easeOut.transform(_back.value))));
  double _from = 0;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _end(DragEndDetails d) {
    final store = AppStore.instance;
    final v = d.primaryVelocity ?? 0;
    final w = context.size?.width ?? 400;
    final go = _dx.abs() > w * 0.28 || (v.abs() > 900 && v.sign == _dx.sign);
    if (go) {
      HapticFeedback.lightImpact();
      // Good moves on; Again on the front first shows the answer. Either way a new card face replaces this one.
      store.grade(_dx > 0);
      return;
    }
    _from = _dx;
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final store = AppStore.instance;
    final t = (_dx / 140).clamp(-1.0, 1.0);
    final showGrade = store.flipped || _dx > 0; // on the front only Good grades; a left swipe just flips
    final tint = !showGrade ? null : (t > 0 ? p.good : p.bad).withValues(alpha: 0.12 * t.abs());
    return GestureDetector(
      onTap: widget.onTap,
      onHorizontalDragUpdate: widget.canSwipe ? (d) => setState(() => _dx += d.delta.dx) : null,
      onHorizontalDragEnd: widget.canSwipe ? _end : null,
      child: Transform.translate(
        offset: Offset(_dx, 0),
        child: Transform.rotate(
          angle: _dx / 2400,
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.line),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 2, offset: const Offset(0, 1)),
                BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 30, offset: const Offset(0, 8)),
              ],
            ),
            foregroundDecoration: tint == null
                ? null
                : BoxDecoration(color: tint, borderRadius: BorderRadius.circular(16)),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned.fill(child: widget.child),
                if (showGrade && _dx.abs() > 30)
                  Positioned(
                    top: 16,
                    left: _dx > 0 ? 18 : null,
                    right: _dx < 0 ? 18 : null,
                    child: Opacity(
                      opacity: min(1, (_dx.abs() - 30) / 60),
                      child: Text(
                        _dx > 0 ? 'GOOD' : 'AGAIN',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                          color: _dx > 0 ? p.good : p.bad,
                        ),
                      ),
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

class _Meta extends StatelessWidget {
  final VocabCard card;
  final String dir;
  const _Meta({required this.card, required this.dir});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final store = AppStore.instance;
    final saved = store.inAnyCollection(card.id);
    final style = TextStyle(fontSize: 11, color: p.muted, letterSpacing: .6);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 4, 0),
      child: Row(
        children: [
          Text(AppStore.cardLabel(card), style: style),
          const SizedBox(width: 6),
          StatusMark(store.status(card.id), size: 11),
          const SizedBox(width: 6),
          Text(dir == 'jp' ? 'JP → EN' : 'EN → JP', style: style),
          const Spacer(),
          IconButton(
            tooltip: 'Add to collection',
            visualDensity: VisualDensity.compact,
            onPressed: () => showCollectionPicker(context, card),
            icon: Icon(saved ? Icons.bookmark : Icons.bookmark_add_outlined, color: saved ? p.fg : p.muted),
          ),
        ],
      ),
    );
  }
}

class _Pos extends StatelessWidget {
  final String pos;
  const _Pos(this.pos);

  @override
  Widget build(BuildContext context) {
    if (pos.isEmpty) return const SizedBox.shrink();
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: BoxDecoration(border: Border.all(color: p.line), borderRadius: BorderRadius.circular(20)),
      child: Text(pos, style: TextStyle(fontSize: 11, color: p.muted)),
    );
  }
}

class _FrontFace extends StatelessWidget {
  final VocabCard card;
  final String dir;
  const _FrontFace({required this.card, required this.dir});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final store = AppStore.instance;
    final width = MediaQuery.sizeOf(context).width;
    final big = jp(size: width < 600 ? 60 : 76, weight: FontWeight.w500);
    // kanji cards are studied through words: the front shows the key word (the easiest one) as well
    final key = card.isKanji ? store.kanjiWords(card).firstOrNull : null;
    final String hint;
    final List<Widget> body;
    if (dir == 'jp') {
      hint = card.isKanji ? 'Read the word · meaning? · tap to flip' : 'Meaning? · tap to flip';
      body = [
        FittedBox(fit: BoxFit.scaleDown, child: KanjiText(card.word, style: big)),
        if (key != null) ...[
          const SizedBox(height: 10),
          KanjiText(key.word, style: jp(size: 26), mark: card.word),
        ],
      ];
    } else {
      hint = card.isKanji ? 'Which kanji? · tap to flip' : 'Japanese? · tap to flip';
      body = [
        Text(
          card.en,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w500, height: 1.3),
        ),
        const SizedBox(height: 10),
        if (key != null)
          Text('as in “${key.en}”', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: p.muted))
        else
          _Pos(card.pos),
      ];
    }
    return Column(
      children: [
        _Meta(card: card, dir: dir),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...body,
                  const SizedBox(height: 14),
                  Text(hint, style: TextStyle(fontSize: 12, color: p.muted)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BackFace extends StatefulWidget {
  final VocabCard card;
  final String dir;
  const _BackFace({required this.card, required this.dir});

  @override
  State<_BackFace> createState() => _BackFaceState();
}

class _BackFaceState extends State<_BackFace> {
  int _sel = -1;

  /// Example sentence with furigana, romaji, translation and its toggles.
  List<Widget> _sentence(Example ex, {bool selectable = true}) {
    final p = context.pal;
    final store = AppStore.instance;
    final st = store.settings;
    return [
      FuriganaSentence(
        ex: ex,
        size: 22,
        showRuby: st.furi,
        klv: st.sentKanji,
        selected: selectable ? _sel : -1,
        onTap: selectable
            ? (i) {
                setState(() => _sel = i);
                if (i >= 0) Tts.speak(ex.tokens[i].w);
              }
            : null,
      ),
      if (st.rom) ...[
        const SizedBox(height: 4),
        Text(sentenceRomaji(ex), style: TextStyle(fontSize: 14, color: p.muted)),
      ],
      const SizedBox(height: 8),
      Text(ex.en, style: const TextStyle(fontSize: 15)),
      const SizedBox(height: 14),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          _Toggle(label: 'Furigana', on: st.furi, onTap: store.toggleFuri),
          _Toggle(label: 'Romaji', on: st.rom, onTap: store.toggleRom),
          _Toggle(label: 'Kanji colours', on: st.sentKanji, onTap: store.toggleSentKanji),
          _Toggle(label: '🔊 Sentence', on: false, onTap: () => Tts.speak(sentenceText(ex))),
        ],
      ),
    ];
  }

  Widget _layout(Widget main, Widget? side) {
    final p = context.pal;
    return Column(
      children: [
        _Meta(card: widget.card, dir: widget.dir),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 720;
            // wide: the words get their own column that scrolls on its own, so a long list
            // never pushes the rest of the card down (same as the site)
            if (wide && side != null) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(22, 4, 28, 24),
                      child: main,
                    ),
                  ),
                  Container(
                    width: 300,
                    decoration: BoxDecoration(border: Border(left: BorderSide(color: p.line))),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
                      child: side,
                    ),
                  ),
                ],
              );
            }
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  main,
                  if (side != null) ...[
                    const SizedBox(height: 20),
                    Divider(color: p.line),
                    const SizedBox(height: 16),
                    side,
                  ],
                ],
              ),
            );
          }),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => widget.card.isKanji ? _kanjiBack() : _wordBack();

  Widget _wordBack() {
    final p = context.pal;
    final card = widget.card;
    final ex = card.ex;
    final label = TextStyle(fontSize: 11, color: p.muted, letterSpacing: .8, fontWeight: FontWeight.w500);

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 16,
          runSpacing: 4,
          children: [
            GestureDetector(
              onTap: () => Tts.speak(card.word),
              child: KanjiText(card.word, style: jp(size: 44, weight: FontWeight.w500, height: 1.3)),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(card.kana, style: jp(size: 20)),
                Text(card.romaji, style: TextStyle(fontSize: 14, color: p.muted)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(card.en, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [_Pos(card.pos), const KanjiLegend()],
        ),
        const SizedBox(height: 20),
        Divider(color: p.line),
        const SizedBox(height: 16),
        Text('EXAMPLE', style: label),
        const SizedBox(height: 8),
        if (ex != null)
          ..._sentence(ex)
        else if (card.src != null) ...[
          Text(card.src!.ja, style: jp(size: 20, height: 1.8)),
          const SizedBox(height: 6),
          Text(card.src!.en, style: const TextStyle(fontSize: 15)),
        ] else
          Text('No example sentence yet.', style: TextStyle(fontSize: 13, color: p.muted)),
      ],
    );

    final words = ex == null
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('WORDS · tap to hear', style: label),
              const SizedBox(height: 8),
              for (var i = 0; i < ex.tokens.length; i++)
                if (!isPunct(ex.tokens[i]))
                  _TokenRow(
                    w: ex.tokens[i].w,
                    sub: '${ex.tokens[i].r != ex.tokens[i].w ? '${ex.tokens[i].r} · ' : ''}${ex.tokens[i].rm}',
                    m: ex.tokens[i].m,
                    target: ex.tokens[i].target,
                    sel: i == _sel,
                    onTap: () {
                      setState(() => _sel = _sel == i ? -1 : i);
                      Tts.speak(ex.tokens[i].w);
                    },
                  ),
            ],
          );
    return _layout(main, words);
  }

  Widget _kanjiBack() {
    final p = context.pal;
    final store = AppStore.instance;
    final card = widget.card;
    final k = card.kanji!;
    final kWords = store.kanjiWords(card);
    final key = kWords.firstOrNull;
    final withEx = kWords.where((w) => w.ex != null).firstOrNull; // example: the first word that has one
    final label = TextStyle(fontSize: 11, color: p.muted, letterSpacing: .8, fontWeight: FontWeight.w500);

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 16,
          runSpacing: 4,
          children: [
            KanjiText(k.k, style: jp(size: 64, weight: FontWeight.w500, height: 1.2)),
            if (key != null)
              GestureDetector(
                onTap: () => Tts.speak(key.word),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(TextSpan(children: [
                      ...kanjiSpans(key.word, jp(size: 20), mark: k.k, markColor: p.hl),
                      TextSpan(text: ' · ${key.kana}', style: jp(size: 20)),
                    ])),
                    Text('${key.romaji} — ${key.en}', style: TextStyle(fontSize: 14, color: p.muted)),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(card.en, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w500)),
        const SizedBox(height: 8),
        const KanjiLegend(),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          children: [
            if (k.on.isNotEmpty)
              Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: p.muted), children: [
                const TextSpan(text: 'on: '),
                TextSpan(text: k.on, style: jp(size: 14, color: p.fg)),
              ])),
            if (k.kun.isNotEmpty)
              Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: p.muted), children: [
                const TextSpan(text: 'kun: '),
                TextSpan(text: k.kun, style: jp(size: 14, color: p.fg)),
              ])),
          ],
        ),
        if (withEx != null) ...[
          const SizedBox(height: 20),
          Divider(color: p.line),
          const SizedBox(height: 16),
          Text('EXAMPLE · ${withEx.word}', style: label),
          const SizedBox(height: 8),
          ..._sentence(withEx.ex!, selectable: false),
        ],
      ],
    );

    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('WORDS WITH ${k.k} (${kWords.length + k.ex.length}) · tap to hear', style: label),
        const SizedBox(height: 8),
        for (final w in kWords)
          _TokenRow(
            w: w.word,
            sub: '${w.kana} · ${w.romaji}',
            m: w.en,
            mark: k.k,
            lv: w.lv,
            status: store.status(w.id),
            target: identical(w, key),
            onTap: () => Tts.speak(w.word),
          ),
        for (final w in k.ex)
          _TokenRow(w: w.w, sub: '${w.r} · ${w.rm}', m: w.m, mark: k.k, onTap: () => Tts.speak(w.w)),
      ],
    );
    return _layout(main, side);
  }
}

/// A word in a list (sentence breakdown, words with a kanji). Tap to hear it.
class _TokenRow extends StatelessWidget {
  final String w, sub, m;
  final String? mark; // kanji to highlight
  final int? lv; // level tag, for words that are cards
  final bool target, sel;
  final CardStatus status; // for words that are cards
  final VoidCallback onTap;
  const _TokenRow({
    required this.w,
    required this.sub,
    required this.m,
    required this.onTap,
    this.mark,
    this.lv,
    this.status = CardStatus.fresh,
    this.target = false,
    this.sel = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: sel ? p.line : (target ? p.hl : Colors.transparent),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 48),
                  child: KanjiText(w, style: jp(size: 17, height: 1.4, color: statusColor(context, status)), mark: mark),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(TextSpan(children: [
                        TextSpan(text: sub, style: jp(size: 11, color: p.muted)),
                        if (lv != null) TextSpan(text: '  N$lv', style: TextStyle(fontSize: 9, color: p.muted)),
                      ])),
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
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback onTap;
  const _Toggle({required this.label, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        shape: const StadiumBorder(),
        side: BorderSide(color: on ? p.fg : p.line),
        foregroundColor: on ? p.fg : p.muted,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: const TextStyle(fontSize: 12),
      ),
      child: Text(label),
    );
  }
}

class _EmptyFace extends StatelessWidget {
  const _EmptyFace();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final store = AppStore.instance;
    final col = store.settings.deck == null ? null : store.collectionById(store.settings.deck!);
    final msg = col != null && col.ids.isEmpty
        ? '“${col.name}” has no words yet. Add some from the Dictionary or from any card’s bookmark.'
        : 'No cards match. Change the deck, range or filter in options.';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.layers_clear_outlined, size: 40, color: p.muted),
            const SizedBox(height: 12),
            Text(msg, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
            const SizedBox(height: 16),
            FilledButton.tonal(onPressed: () => showStudyOptions(context), child: const Text('Options')),
          ],
        ),
      ),
    );
  }
}

class _DoneFace extends StatelessWidget {
  final Session session;
  const _DoneFace({required this.session});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final store = AppStore.instance;
    final s = session;
    Widget num(int v, String label, [Color? c]) => Column(
          children: [
            Text('$v', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w500, color: c)),
            Text(label, style: TextStyle(color: p.muted, fontSize: 13)),
          ],
        );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Session complete', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            Text(s.label, style: TextStyle(color: p.muted)),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                num(s.total, 'cards'),
                const SizedBox(width: 36),
                num(s.total - s.missed.length, 'first try', p.good),
                const SizedBox(width: 36),
                num(s.missed.length, 'missed', p.bad),
              ],
            ),
            const SizedBox(height: 28),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton(onPressed: () => store.startSession(), child: const Text('Restart')),
                if (s.missed.isNotEmpty)
                  OutlinedButton(onPressed: store.practiceMissed, child: const Text('Practice missed')),
                if (s.missed.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () async {
                      final name = await askCollectionName(context, initial: 'Missed · ${s.label}');
                      if (name == null) return;
                      store.createCollection(name, ids: s.missed);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Saved ${s.missed.length} missed words to “$name”')),
                        );
                      }
                    },
                    icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                    label: const Text('Save missed as collection'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  final int left;
  const _Actions({required this.left});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final store = AppStore.instance;
    final has = left > 0;
    ButtonStyle gradeStyle(Color c) => OutlinedButton.styleFrom(
          foregroundColor: c,
          side: BorderSide(color: has ? c : p.line),
          minimumSize: const Size(0, 52),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 12),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Undo',
              onPressed: store.canUndo ? store.undo : null,
              icon: const Icon(Icons.undo),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: OutlinedButton(
                onPressed: has ? () => store.grade(false) : null,
                style: gradeStyle(p.bad),
                child: const Text('Again'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: has ? store.flip : null,
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                child: const Text('Flip'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: has ? () => store.grade(true) : null,
                style: gradeStyle(p.good),
                child: const Text('Good'),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'Pronounce',
              onPressed: has ? store.speakCurrent : null,
              icon: const Icon(Icons.volume_up_outlined),
            ),
          ],
        ),
      ),
    );
  }
}

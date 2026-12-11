import 'package:material_ui/material_ui.dart';

import '../data/kanji_levels.dart';
import '../theme.dart';

/// Underline colour of each kanji level (same as the web site).
const kanjiColors = {
  5: Color(0xFF2F9E6B),
  4: Color(0xFFE0A800),
  3: Color(0xFFD9534F),
  0: Color(0xFF9A9A94),
};

/// Spans for [text] with each kanji underlined in the colour of its JLPT kanji deck
/// (N5 green, N4 yellow, N3 red, other grey dashed). [mark] is a kanji to highlight as well.
List<InlineSpan> kanjiSpans(String text, TextStyle style, {bool on = true, String? mark, Color? markColor}) {
  if (!on) return [TextSpan(text: text, style: style)];
  return [
    for (final r in kanjiRuns(text))
      if (r.lv == null)
        TextSpan(text: r.t, style: style)
      else
        TextSpan(
          text: r.t,
          style: kanjiStyle(style, r.lv!).copyWith(backgroundColor: mark != null && r.t == mark ? markColor : null),
        ),
  ];
}

/// [style] underlined in the colour of kanji level [lv].
TextStyle kanjiStyle(TextStyle style, int lv) => style.copyWith(
      decoration: TextDecoration.underline,
      decorationColor: kanjiColors[lv],
      decorationThickness: (style.fontSize ?? 16) >= 30 ? 2.2 : 2.6,
      decorationStyle: lv == 0 ? TextDecorationStyle.dashed : TextDecorationStyle.solid,
    );

/// Text with kanji underlined by level. See [kanjiSpans].
class KanjiText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final bool on;
  final String? mark;
  final int? maxLines;
  final TextOverflow? overflow;

  const KanjiText(this.text,
      {super.key, required this.style, this.on = true, this.mark, this.maxLines, this.overflow});

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: kanjiSpans(text, style, on: on, mark: mark, markColor: context.pal.hl)),
        maxLines: maxLines,
        overflow: overflow,
      );
}

/// "字 N5 · 字 N4 · 字 N3 · 字 N2+": what the underline colours mean.
class KanjiLegend extends StatelessWidget {
  const KanjiLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final label = TextStyle(fontSize: 11, color: p.muted);
    return Tooltip(
      message: 'Each kanji is underlined in the colour of the JLPT kanji deck it belongs to',
      child: Wrap(
        spacing: 12,
        children: [
          for (final (lv, name) in kanjiLegend)
            Text.rich(TextSpan(children: [
              TextSpan(text: '字', style: kanjiStyle(jp(size: 13, color: p.fg), lv)),
              TextSpan(text: ' $name', style: label),
            ])),
        ],
      ),
    );
  }
}

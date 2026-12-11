import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/text_utils.dart';
import '../theme.dart';
import 'kanji_text.dart';

/// A word with its reading set above the kanji part, like HTML `<ruby>`.
/// When [showRuby] is false the reading is hidden but keeps its space, so lines don't jump.
class RubyWord extends StatelessWidget {
  final String w;
  final String? r;
  final double size;
  final bool showRuby;
  final Color? color;
  final bool klv; // underline kanji by JLPT level

  const RubyWord(
      {super.key, required this.w, this.r, this.size = 22, this.showRuby = true, this.color, this.klv = false});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final base = jp(size: size, color: color ?? p.fg, height: 1.25);
    final rubyStyle = jp(size: size * 0.46, color: p.muted, height: 1.1);
    final parts = rubyParts(w, r);
    Widget ruby(String text) => Opacity(opacity: showRuby ? 1 : 0, child: Text(text, style: rubyStyle, maxLines: 1));
    if (parts == null) {
      return Column(mainAxisSize: MainAxisSize.min, children: [ruby(' '), KanjiText(w, style: base, on: klv)]);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (parts.pre.isNotEmpty) Text(parts.pre, style: base),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [ruby(parts.rt), KanjiText(parts.core, style: base, on: klv)],
        ),
        if (parts.post.isNotEmpty) Text(parts.post, style: base),
      ],
    );
  }
}

/// An example sentence, token by token, with furigana. The card's own word is highlighted;
/// tapping a token selects it (and reports it through [onTap]).
class FuriganaSentence extends StatelessWidget {
  final Example ex;
  final double size;
  final bool showRuby;
  final int selected;
  final ValueChanged<int>? onTap;
  final bool klv; // underline kanji by JLPT level

  const FuriganaSentence({
    this.klv = false,
    super.key,
    required this.ex,
    this.size = 22,
    this.showRuby = true,
    this.selected = -1,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      runSpacing: 6,
      children: [
        for (var i = 0; i < ex.tokens.length; i++)
          Builder(builder: (context) {
            final t = ex.tokens[i];
            if (isPunct(t)) {
              return RubyWord(w: t.w, size: size, showRuby: showRuby);
            }
            final bg = i == selected ? p.line : (t.target ? p.hl : null);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap == null ? null : () => onTap!(i == selected ? -1 : i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.symmetric(horizontal: 1),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
                child: RubyWord(w: t.w, r: t.r, size: size, showRuby: showRuby, klv: klv),
              ),
            );
          }),
      ],
    );
  }
}

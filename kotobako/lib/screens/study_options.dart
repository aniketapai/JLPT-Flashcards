import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state/store.dart';
import '../theme.dart';

Future<void> showStudyOptions(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => const _StudyOptions(),
  );
}

/// Meaning / Reading: what a card asks for.
class StudyModeSwitch extends StatelessWidget {
  const StudyModeSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [for (final m in modes.entries) ButtonSegment(value: m.key, label: Text(m.value))],
        selected: {store.settings.study},
        onSelectionChanged: (v) => store.setMode(v.first),
      ),
    );
  }
}

class _StudyOptions extends StatelessWidget {
  const _StudyOptions();

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final p = context.pal;
    final label = TextStyle(fontSize: 11, color: p.muted, letterSpacing: .8, fontWeight: FontWeight.w500);

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final st = store.settings;
        final count = store.candidateIds().length;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('LEVEL', style: label),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: [for (final lv in levels) ButtonSegment(value: lv, label: Text(lvName(lv)))],
                  selected: {st.lv},
                  onSelectionChanged: (v) => store.setLevel(v.first),
                ),
                const SizedBox(height: 20),
                Text('STUDY', style: label),
                const SizedBox(height: 8),
                const StudyModeSwitch(),
                const SizedBox(height: 20),
                Text('DECK', style: label),
                const SizedBox(height: 8),
                _DeckTile(
                  icon: Icons.layers_outlined,
                  title: '${store.levelLabel} range',
                  subtitle: '${store.n} cards · pick a range',
                  selected: st.deck == null,
                  onTap: () => store.setDeck(null),
                ),
                for (final c in store.collections)
                  _DeckTile(
                    icon: Icons.bookmark_outline,
                    title: c.name,
                    subtitle: '${modes[c.kind]} · ${c.ids.length} word${c.ids.length == 1 ? '' : 's'}',
                    selected: st.deck == c.id,
                    onTap: () => store.setDeck(c.id),
                  ),
                if (store.collections.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                    child: Text('Your collections show up here. Make one in the Collections tab.',
                        style: TextStyle(fontSize: 12, color: p.muted)),
                  ),
                if (st.deck == null) ...[
                  const SizedBox(height: 20),
                  Text('RANGE', style: label),
                  _RangePicker(key: ValueKey(st.lv)), // new level: fresh text fields
                ],
                const SizedBox(height: 20),
                Text('DIRECTION', style: label),
                const SizedBox(height: 8),
                if (store.reading)
                  Text('Kanji → reading. Always from the Japanese.', style: TextStyle(fontSize: 13, color: p.muted))
                else
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'jp', label: Text('JP → EN')),
                      ButtonSegment(value: 'en', label: Text('EN → JP')),
                      ButtonSegment(value: 'mix', label: Text('Mixed')),
                    ],
                    selected: {st.dir},
                    onSelectionChanged: (v) => store.setDir(v.first),
                  ),
                const SizedBox(height: 20),
                Text('WHICH CARDS', style: label),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 'all', label: Text('All')),
                    ButtonSegment(value: 'missed', label: Text('Last missed')),
                    ButtonSegment(value: 'new', label: Text('Not studied')),
                  ],
                  selected: {st.filter},
                  onSelectionChanged: (v) => store.setFilter(v.first),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Shuffle'),
                  value: st.shuffle,
                  onChanged: store.setShuffle,
                ),
                const SizedBox(height: 8),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: () {
                    store.startSession();
                    Navigator.pop(context);
                  },
                  child: Text(count == 0 ? 'No cards match' : 'Start · $count card${count == 1 ? '' : 's'}'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DeckTile extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final bool selected;
  final VoidCallback onTap;
  const _DeckTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected ? p.line : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? p.fg : p.line),
        ),
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          leading: Icon(icon, color: selected ? p.fg : p.muted),
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(subtitle, style: TextStyle(color: p.muted, fontSize: 12)),
          trailing: selected ? Icon(Icons.check, color: p.fg) : null,
          onTap: onTap,
        ),
      ),
    );
  }
}

class _RangePicker extends StatefulWidget {
  const _RangePicker({super.key});

  @override
  State<_RangePicker> createState() => _RangePickerState();
}

class _RangePickerState extends State<_RangePicker> {
  final store = AppStore.instance;
  late final _from = TextEditingController(text: '${store.settings.from}');
  late final _to = TextEditingController(text: '${store.settings.to}');

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  void _sync() {
    _from.text = '${store.settings.from}';
    _to.text = '${store.settings.to}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final st = store.settings;
    Widget box(TextEditingController c, String which) => SizedBox(
          width: 76,
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 10)),
            onSubmitted: (v) {
              final n = int.tryParse(v);
              if (n != null) {
                which == 'from' ? store.setRange(n, st.to, which: 'from') : store.setRange(st.from, n, which: 'to');
              }
              _sync();
            },
          ),
        );
    Widget step(IconData i, VoidCallback f) =>
        IconButton(visualDensity: VisualDensity.compact, onPressed: () {
          f();
          _sync();
        }, icon: Icon(i, size: 18));

    final sections = store.sections;
    final at = sections.indexWhere((s) => s.from == st.from && s.to == st.to);
    return Column(
      children: [
        if (sections.isNotEmpty)
          DropdownButton<int>(
            isExpanded: true,
            value: at < 0 ? null : at,
            hint: const Text('Pick a section…'),
            items: [
              for (final (i, s) in sections.indexed)
                DropdownMenuItem(
                  value: i,
                  child: Text('${s.name} (${s.to - s.from + 1})', overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (i) {
              if (i == null) return;
              store.setRange(sections[i].from, sections[i].to);
              _sync();
            },
          ),
        RangeSlider(
          min: 1,
          max: store.n.toDouble(),
          values: RangeValues(st.from.toDouble(), st.to.toDouble()),
          onChanged: (v) {
            store.setRange(v.start, v.end);
            _sync();
          },
        ),
        Row(
          children: [
            step(Icons.remove, () => store.setRange(st.from - 1, st.to, which: 'from')),
            box(_from, 'from'),
            step(Icons.add, () => store.setRange(st.from + 1, st.to, which: 'from')),
            Expanded(
              child: Text('${st.to - st.from + 1} cards',
                  textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
            ),
            step(Icons.remove, () => store.setRange(st.from, st.to - 1, which: 'to')),
            box(_to, 'to'),
            step(Icons.add, () => store.setRange(st.from, st.to + 1, which: 'to')),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          children: [
            for (final size in [10, 20, 50, 100])
              ActionChip(
                label: Text('Next $size'),
                onPressed: () {
                  final from = st.to >= store.n ? 1 : st.to + 1;
                  store.setRange(from, from + size - 1);
                  _sync();
                },
              ),
          ],
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../data/dict.dart';
import '../data/models.dart';
import '../state/store.dart';
import '../theme.dart';
import '../widgets/collection_picker.dart';
import '../widgets/status.dart';
import 'collections_screen.dart';
import 'dictionary_screen.dart';

class CollectionDetailScreen extends StatelessWidget {
  final Collection collection;
  const CollectionDetailScreen({super.key, required this.collection});

  Future<void> _addWords(BuildContext context) async {
    final picked = await Navigator.of(context).push<Set<int>>(
      MaterialPageRoute(builder: (_) => WordPickerScreen(collection: collection)),
    );
    if (picked == null || picked.isEmpty) return;
    AppStore.instance.addToCollection(collection, picked);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added ${picked.length} word${picked.length == 1 ? '' : 's'}')),
      );
    }
  }

  Future<void> _menu(BuildContext context, String action) async {
    final store = AppStore.instance;
    final c = collection;
    switch (action) {
      case 'rename':
        final name = await askCollectionName(context, initial: c.name, title: 'Rename collection');
        if (name != null) store.renameCollection(c, name);
      case 'delete':
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Delete “${c.name}”?'),
            content: const Text('The words stay in the deck and keep their progress; only this collection goes.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: context.pal.bad),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (ok != true || !context.mounted) return;
        final index = store.collections.indexOf(c);
        final messenger = ScaffoldMessenger.of(context);
        store.deleteCollection(c);
        Navigator.pop(context);
        messenger.showSnackBar(SnackBar(
          content: Text('Deleted “${c.name}”'),
          action: SnackBarAction(label: 'Undo', onPressed: () => store.restoreCollection(c, index)),
        ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final p = context.pal;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final c = collection;
        final cards = [for (final id in c.ids) store.byId[id]].whereType<VocabCard>().toList();
        final t = store.tally(c.ids, c.kind);
        final total = t.good + t.bad + t.fresh;
        return Scaffold(
          appBar: AppBar(
            title: Text(c.name),
            actions: [
              IconButton(tooltip: 'Add words', onPressed: () => _addWords(context), icon: const Icon(Icons.add)),
              PopupMenuButton<String>(
                onSelected: (v) => _menu(context, v),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('Rename')),
                  PopupMenuItem(value: 'delete', child: Text('Delete collection')),
                ],
              ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (cards.isNotEmpty) ...[
                            SegmentedButton<String>(
                              showSelectedIcon: false,
                              segments: [
                                for (final m in modes.entries) ButtonSegment(value: m.key, label: Text(m.value)),
                              ],
                              selected: {c.kind},
                              onSelectionChanged: (v) => store.setCollectionKind(c, v.first),
                            ),
                            const SizedBox(height: 14),
                            MasteryBar(good: t.good, bad: t.bad, fresh: t.fresh),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                                    onPressed: total == 0
                                        ? null
                                        : () {
                                            store.practiceCollection(c);
                                            Navigator.of(context).popUntil((r) => r.isFirst);
                                          },
                                    icon: const Icon(Icons.play_arrow_rounded),
                                    label: Text('Practise $total'),
                                  ),
                                ),
                                if (t.bad > 0) ...[
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size.fromHeight(50),
                                        foregroundColor: p.bad,
                                      ),
                                      onPressed: () {
                                        store.practiceCollection(c, filter: 'missed');
                                        Navigator.of(context).popUntil((r) => r.isFirst);
                                      },
                                      child: Text('Missed ${t.bad}'),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (cards.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('No words yet', style: TextStyle(fontSize: 17, color: p.muted)),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: () => _addWords(context),
                                icon: const Icon(Icons.add),
                                label: const Text('Add words'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    SliverReorderableList(
                      itemCount: cards.length,
                      onReorderItem: (a, b) => store.reorderCollection(c, a, b),
                      itemBuilder: (context, i) {
                        final card = cards[i];
                        return _WordRow(key: ValueKey(card.id), index: i, card: card, collection: c);
                      },
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 40)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _WordRow extends StatelessWidget {
  final int index;
  final VocabCard card;
  final Collection collection;
  const _WordRow({super.key, required this.index, required this.card, required this.collection});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final p = context.pal;
    final dot = statusColor(context, store.status(card.id, collection.kind)) ?? p.line;
    return Dismissible(
      key: ValueKey('d${card.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: p.bad,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      onDismissed: (_) {
        final at = collection.ids.indexOf(card.id);
        store.setInCollection(collection, card.id, false);
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Removed ${card.word}'),
          action: SnackBarAction(label: 'Undo', onPressed: () => store.insertInCollection(collection, at, card.id)),
        ));
      },
      child: Material(
        color: p.bg,
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 16, right: 4),
          leading: Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          minLeadingWidth: 8,
          title: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(card.word, style: jp(size: 19)),
              const SizedBox(width: 10),
              Flexible(
                child: Text(card.kana, style: jp(size: 13, color: p.muted), overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          subtitle: Text(card.en, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () {
            final entry = store.dict.entries.firstWhere((e) => e.cards.contains(card.id));
            Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => Scaffold(appBar: AppBar(), body: EntryDetail(entry: entry)),
            ));
          },
          trailing: ReorderableDragStartListener(
            index: index,
            child: Padding(padding: const EdgeInsets.all(12), child: Icon(Icons.drag_handle, color: p.muted)),
          ),
        ),
      ),
    );
  }
}

/// Search the deck and tick words to add. Pops with the set of picked card ids.
class WordPickerScreen extends StatefulWidget {
  final Collection collection;
  const WordPickerScreen({super.key, required this.collection});

  @override
  State<WordPickerScreen> createState() => _WordPickerScreenState();
}

class _WordPickerScreenState extends State<WordPickerScreen> {
  final store = AppStore.instance;
  final _q = TextEditingController();
  final Set<int> _picked = {};
  late List<DictEntry> _results = store.dict.search('', cardsOnly: true, limit: 300);
  final _from = TextEditingController();
  final _to = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  void _search(String v) => setState(() => _results = store.dict.search(v, cardsOnly: true, limit: 300));

  Future<void> _addRange() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Add a range of ${store.levelLabel}'),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _from,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'From #'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _to,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'To #'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Select')),
        ],
      ),
    );
    if (ok != true) return;
    final fa = int.tryParse(_from.text.trim());
    final fb = int.tryParse(_to.text.trim()) ?? fa;
    if (fa == null || fb == null) return;
    final a = fa.clamp(1, store.n), b = fb.clamp(1, store.n);
    // card numbers within the current level, not raw ids (N4 and N5 ids are offset)
    final ids = store.levelIds(store.settings.lv, a < b ? a : b, a < b ? b : a);
    setState(() {
      for (final id in ids) {
        if (!widget.collection.ids.contains(id)) _picked.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final already = widget.collection.ids.toSet();
    return Scaffold(
      appBar: AppBar(
        title: Text('Add to ${widget.collection.name}', overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(tooltip: 'Add a range by card number', onPressed: _addRange, icon: const Icon(Icons.format_list_numbered)),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _q,
              autofocus: true,
              onChanged: _search,
              style: jp(size: 17),
              decoration: const InputDecoration(
                hintText: 'Search kanji, kana, romaji or English',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: _results.length,
              itemBuilder: (context, i) {
                final e = _results[i];
                final id = e.card!;
                final isIn = already.contains(id);
                final status = store.status(id);
                return CheckboxListTile(
                  value: isIn || _picked.contains(id),
                  onChanged: isIn
                      ? null
                      : (v) => setState(() => v == true ? _picked.add(id) : _picked.remove(id)),
                  title: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(e.w, style: jp(size: 18, color: statusColor(context, status))),
                      const SizedBox(width: 10),
                      Flexible(child: Text(e.r, style: jp(size: 12, color: p.muted), overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                  subtitle: Text(isIn ? 'Already in this collection' : e.m, maxLines: 1, overflow: TextOverflow.ellipsis),
                  secondary: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusMark(status),
                      const SizedBox(width: 4),
                      Text(AppStore.cardLabel(store.byId[id]!), style: TextStyle(fontSize: 11, color: p.muted)),
                    ],
                  ),
                  controlAffinity: ListTileControlAffinity.trailing,
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: _picked.isEmpty ? null : () => Navigator.pop(context, _picked),
                child: Text(_picked.isEmpty ? 'Tick words to add' : 'Add ${_picked.length} word${_picked.length == 1 ? '' : 's'}'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

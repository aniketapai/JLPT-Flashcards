import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state/store.dart';
import '../theme.dart';
import '../widgets/collection_picker.dart';
import 'collection_detail_screen.dart';

class CollectionsScreen extends StatelessWidget {
  const CollectionsScreen({super.key});

  Future<void> _create(BuildContext context) async {
    final store = AppStore.instance;
    final name = await askCollectionName(context);
    if (name == null || !context.mounted) return;
    final c = store.createCollection(name);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => CollectionDetailScreen(collection: c)));
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final p = context.pal;
    return Scaffold(
      appBar: AppBar(title: const Text('Collections')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context),
        backgroundColor: p.fg,
        foregroundColor: p.bg,
        icon: const Icon(Icons.add),
        label: const Text('New collection'),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          if (store.collections.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.collections_bookmark_outlined, size: 48, color: p.muted),
                    const SizedBox(height: 16),
                    const Text('Make your own decks', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 8),
                    Text(
                      'Name a collection, add words to it from the Dictionary, a card’s bookmark, or the word picker, '
                      'and practise just those words.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.muted),
                    ),
                  ],
                ),
              ),
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                itemCount: store.collections.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) => _CollectionCard(collection: store.collections[i]),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CollectionCard extends StatelessWidget {
  final Collection collection;
  const _CollectionCard({required this.collection});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final p = context.pal;
    final c = collection;
    final t = store.tally(c.ids, c.kind);
    final preview = c.ids.take(6).map((id) => store.byId[id]?.word).whereType<String>().join('  ');
    final active = store.settings.deck == c.id;

    return Material(
      color: p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: active ? p.fg : p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => CollectionDetailScreen(collection: c)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      '${modes[c.kind]} · ${c.ids.length} word${c.ids.length == 1 ? '' : 's'}${active ? ' · studying now' : ''}',
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                    if (preview.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(preview,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: jp(size: 15, color: p.muted)),
                    ],
                    if (c.ids.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      MasteryBar(good: t.good, bad: t.bad, fresh: t.fresh),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'Practise ${c.kind}',
                style: IconButton.styleFrom(backgroundColor: p.fg, foregroundColor: p.bg),
                onPressed: t.good + t.bad + t.fresh == 0 ? null : () => store.practiceCollection(c),
                icon: const Icon(Icons.play_arrow_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Thin stacked bar: known (green) / missed (red) / not studied (grey).
class MasteryBar extends StatelessWidget {
  final int good, bad, fresh;
  const MasteryBar({super.key, required this.good, required this.bad, required this.fresh});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final total = good + bad + fresh;
    if (total == 0) return const SizedBox.shrink();
    Widget seg(int n, Color c) => n == 0 ? const SizedBox.shrink() : Expanded(flex: n, child: Container(color: c));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(height: 5, child: Row(children: [seg(good, p.good), seg(bad, p.bad), seg(fresh, p.line)])),
        ),
        const SizedBox(height: 4),
        Text('$good known · $bad missed · $fresh new', style: TextStyle(fontSize: 11, color: p.muted)),
      ],
    );
  }
}

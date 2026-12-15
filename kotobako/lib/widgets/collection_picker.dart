import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state/store.dart';
import '../theme.dart';

/// Asks for a collection name. Returns the trimmed name, or null if cancelled.
Future<String?> askCollectionName(BuildContext context, {String initial = '', String title = 'New collection'}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _NameDialog(initial: initial, title: title),
  );
}

class _NameDialog extends StatefulWidget {
  final String initial;
  final String title;
  const _NameDialog({required this.initial, required this.title});

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final v = _c.text.trim();
    if (v.isNotEmpty) Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _c,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'e.g. Verbs I keep forgetting', counterText: ''),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ListenableBuilder(
          listenable: _c,
          builder: (context, _) => FilledButton(
            onPressed: _c.text.trim().isEmpty ? null : _submit,
            child: const Text('Save'),
          ),
        ),
      ],
    );
  }
}

/// The bookmark on a study card: adds it to the Reading or Meaning collection, whichever is being studied,
/// or takes it out. The snackbar offers the full picker.
void quickCollect(BuildContext context, VocabCard card) {
  final nav = Navigator.of(context); // outlives the card, which is replaced when it is graded
  final r = AppStore.instance.quickAdd(card.id);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 3),
      persist: false,
      content: Text('${r.added ? 'Added to' : 'Removed from'} “${r.collection.name}”'),
      action: SnackBarAction(
        label: 'Other…',
        onPressed: () {
          if (nav.mounted) showCollectionPicker(nav.context, card);
        },
      ),
    ));
}

/// Bottom sheet that lets the user put [card] into (or take it out of) any of their collections,
/// or make a new collection with it.
Future<void> showCollectionPicker(BuildContext context, VocabCard card) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => _CollectionPicker(card: card),
  );
}

class _CollectionPicker extends StatelessWidget {
  final VocabCard card;
  const _CollectionPicker({required this.card});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final p = context.pal;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text('Add ', style: TextStyle(fontSize: 18, color: p.muted)),
                    Text(card.word, style: jp(size: 22, weight: FontWeight.w500)),
                    Text(' to…', style: TextStyle(fontSize: 18, color: p.muted)),
                  ],
                ),
              ),
              ListTile(
                leading: const Icon(Icons.add),
                title: const Text('New collection'),
                onTap: () async {
                  final name = await askCollectionName(context);
                  if (name == null) return;
                  final c = store.createCollection(name, ids: [card.id]);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Added to “${c.name}”')));
                  }
                },
              ),
              const Divider(),
              Flexible(
                child: store.collections.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text('No collections yet. Make one to group words you want to drill together.',
                            style: TextStyle(color: p.muted)),
                      )
                    : ListView(
                        shrinkWrap: true,
                        children: [
                          for (final c in store.collections)
                            CheckboxListTile(
                              value: c.ids.contains(card.id),
                              onChanged: (v) => store.setInCollection(c, card.id, v ?? false),
                              title: Text(c.name),
                              subtitle: Text('${modes[c.kind]} · ${c.ids.length} word${c.ids.length == 1 ? '' : 's'}'),
                              controlAffinity: ListTileControlAffinity.trailing,
                            ),
                        ],
                      ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

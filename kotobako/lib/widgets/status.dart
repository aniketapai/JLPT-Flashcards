import 'package:material_ui/material_ui.dart';

import '../state/store.dart';
import '../theme.dart';

/// Colour of a studied card (green = last marked Good, red = last marked Bad); null when not studied.
Color? statusColor(BuildContext context, CardStatus s) => switch (s) {
      CardStatus.good => context.pal.good,
      CardStatus.bad => context.pal.bad,
      CardStatus.fresh => null,
    };

const statusText = {
  CardStatus.fresh: 'Not studied yet',
  CardStatus.good: 'Studied · last marked Good',
  CardStatus.bad: 'Studied · last marked Bad',
};

/// ✓ or ✗ in the status colour; nothing for a card not studied yet.
class StatusMark extends StatelessWidget {
  final CardStatus status;
  final double size;
  const StatusMark(this.status, {super.key, this.size = 12});

  @override
  Widget build(BuildContext context) {
    if (status == CardStatus.fresh) return const SizedBox.shrink();
    return Tooltip(
      message: statusText[status]!,
      child: Text(
        status == CardStatus.good ? '✓' : '✗',
        style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: statusColor(context, status)),
      ),
    );
  }
}

/// "Reading: ✓ Known · 3 good / 1 bad" for one card in one study mode, outlined in its status colour.
class StatusPill extends StatelessWidget {
  final int id;
  final String mode; // 'meaning' | 'reading'
  const StatusPill(this.id, {super.key, required this.mode});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final st = store.statsOf(mode)[id];
    final s = store.status(id, mode);
    final color = statusColor(context, s) ?? context.pal.muted;
    final text = st == null
        ? 'Not studied yet'
        : '${s == CardStatus.bad ? '✗ Missed last time' : '✓ Known'} · ${st.g} good / ${st.b} bad';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: s == CardStatus.fresh ? context.pal.line : color),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text('${modes[mode]}: $text', style: TextStyle(fontSize: 11, color: color)),
    );
  }
}

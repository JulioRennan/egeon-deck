import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/goto_section.dart';
import '../cubit/goto_cubit.dart';
import 'goto_rows.dart';

/// Os grupos da paleta, rolando; a linha escolhida pelas setas fica à vista.
class GotoList extends StatefulWidget {
  const GotoList({required this.state, required this.onOpen, super.key});

  final GotoState state;
  final ValueChanged<GotoEntry> onOpen;

  @override
  State<GotoList> createState() => _GotoListState();
}

class _GotoListState extends State<GotoList> {
  final _scroll = ScrollController();
  final _chosen = GlobalKey();

  @override
  void didUpdateWidget(GotoList old) {
    super.didUpdateWidget(old);
    final now = widget.state;
    final before = old.state;
    if (now is! GotoListing) return;
    if (before is GotoListing && before.chosen.id == now.chosen.id) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(now.selected));
  }

  void _reveal(int selected) {
    if (!mounted || !_scroll.hasClients) return;
    // Na primeira, o topo: o título do grupo fica junto.
    if (selected == 0) {
      _scroll.jumpTo(0);
      return;
    }
    final row = _chosen.currentContext;
    if (row == null) return;
    for (final policy in const [
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    ]) {
      Scrollable.ensureVisible(row, alignmentPolicy: policy);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  static String _title(GotoSection section) => switch (section.kind) {
    GotoSectionKind.waiting => 'Esperando você',
    GotoSectionKind.benches => 'Bancadas',
    GotoSectionKind.conversations => 'Conversas em ${section.bench!.name}',
  };

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final muted = EgeonType.caption.copyWith(
      color: c.textMuted,
      decoration: TextDecoration.none,
    );
    final children = <Widget>[];
    switch (widget.state) {
      case GotoLoading():
        break;
      case GotoNoMatch():
        children.add(
          Padding(
            padding: const EdgeInsets.all(EgeonSpace.s2),
            child: Text('Nada encontrado.', style: muted),
          ),
        );
      case GotoListing(:final sections, :final chosen):
        for (final (i, section) in sections.indexed) {
          children.add(
            Padding(
              padding: EdgeInsets.fromLTRB(
                EgeonSpace.s2,
                i == 0 ? EgeonSpace.s2 : EgeonSpace.s3,
                EgeonSpace.s2,
                EgeonSpace.s1,
              ),
              child: Text(_title(section), style: muted),
            ),
          );
          for (final entry in section.entries) {
            final selected = entry.id == chosen.id;
            children.add(
              KeyedSubtree(
                key: ValueKey('goto-${entry.id}'),
                child: GotoRow(
                  key: selected ? _chosen : null,
                  entry: entry,
                  selected: selected,
                  onPressed: () => widget.onOpen(entry),
                ),
              ),
            );
          }
        }
    }
    return SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.all(EgeonSpace.s2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: EgeonSpace.s05,
        children: children,
      ),
    );
  }
}

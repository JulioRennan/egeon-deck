import 'package:flutter/widgets.dart';

import '../../../../core/domain/entities/bench_panels.dart';
import '../../../voice/domain/entities/voice_conversation.dart';
import '../../../voice/presentation/widgets/voice_float.dart';
import '../../domain/entities/shell_snapshot.dart';
import '../widgets/bench_division.dart';
import '../widgets/settings_dialog.dart';
import '../widgets/split_row.dart';
import 'shell_actions.dart';
import 'shell_cover.dart';
import 'shell_division_view.dart';
import 'shell_limits.dart';

/// O meio da janela: as bancadas à vista, ou o que as cobre, e a esfera da voz
/// por cima.
class ShellBody extends StatelessWidget {
  const ShellBody({
    required this.snapshot,
    required this.covered,
    required this.collapsed,
    required this.panels,
    required this.actions,
    required this.duoTalk,
    super.key,
  });

  final ShellSnapshot snapshot;
  final bool covered;
  final bool collapsed;
  final ShellPanels panels;
  final ShellActions actions;
  final ValueNotifier<String?> duoTalk;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      NotificationListener<VoiceWordsRequested>(
        onNotification: (_) {
          actions.openVoiceWords();
          return true;
        },
        child: ShellCoverView(
          actions: actions,
          duoTalk: duoTalk,
          frame: (child) => DivisionFrame(
            colorName: null,
            split: false,
            focused: true,
            beside: !collapsed,
            child: child,
          ),
          bench: _benches,
        ),
      ),
      ValueListenableBuilder(
        valueListenable: duoTalk,
        builder: (context, talking, _) => VoiceFloat(
          onWords: actions.openVoiceWords,
          hidden: (talk) => switch (talk.partner) {
            VoiceWithAgent(:final workbenchId) => _showsChatOf(workbenchId),
            VoiceWithDuo(:final id) => talking == id,
          },
        ),
      ),
    ],
  );

  bool _showsChatOf(String bench) =>
      !covered &&
      snapshot.divisions.any(
        (d) => d.bench.id == bench && d.bench.panels.isOpen(PanelKind.chat),
      );

  Widget _benches(BuildContext context) {
    final divisions = snapshot.divisions;
    if (divisions.isEmpty) return panels.canvas(context, null);
    if (!snapshot.split) {
      return ShellDivisionView(
        division: divisions.single,
        panels: panels,
        actions: actions,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        0,
        ShellLimits.gap,
        ShellLimits.gap,
        ShellLimits.gap,
      ),
      child: SplitRow(
        ids: [for (final d in divisions) d.bench.id],
        gap: ShellLimits.gap,
        builder: (context, i) => ShellDivisionView(
          division: divisions[i],
          panels: panels,
          actions: actions,
          index: i,
          split: true,
          focused: divisions[i].bench.id == snapshot.focused?.bench.id,
        ),
      ),
    );
  }
}

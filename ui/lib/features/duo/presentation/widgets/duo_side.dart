import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/counter.dart';
import '../../../../commons/widgets/eg/segmented_control.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../cubit/duo_screen_cubit.dart';
import 'duo_benches.dart';
import 'duo_jobs.dart';
import 'duo_memory.dart';
import 'duo_routines.dart';

/// As abas da tela do Duo. Com lugar, só as da direita; numa janela estreita,
/// a conversa vira a primeira delas.
class DuoTabs extends StatelessWidget {
  const DuoTabs({
    required this.duo,
    required this.value,
    required this.onChanged,
    this.withTalk = false,
    super.key,
  });

  final Duo duo;
  final DuoTab value;
  final ValueChanged<DuoTab> onChanged;
  final bool withTalk;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
    child: Align(
      alignment: Alignment.centerLeft,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SegmentedControl<DuoTab>(
          label: 'O que ver de ${duo.name}',
          value: value,
          onChanged: onChanged,
          options: [
            if (withTalk) const SegmentOption(DuoTab.talk, 'Conversa'),
            SegmentOption(
              DuoTab.jobs,
              'Tarefas',
              trailing: duo.waiting == 0
                  ? null
                  : Counter(
                      duo.waiting,
                      tone: CounterTone.attention,
                      label: '${duo.waiting} esperando você',
                    ),
            ),
            const SegmentOption(DuoTab.benches, 'Bancadas'),
            SegmentOption(
              DuoTab.routines,
              duo.routines.isEmpty
                  ? 'Rotinas'
                  : 'Rotinas ${duo.routines.length}',
            ),
            const SegmentOption(DuoTab.memory, 'Memória'),
          ],
        ),
      ),
    ),
  );
}

/// O que a aba mostra.
class DuoTabBody extends StatelessWidget {
  const DuoTabBody({
    required this.duo,
    required this.board,
    required this.tab,
    required this.onBench,
    this.job,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final DuoTab tab;
  final ValueChanged<String> onBench;
  final String? job;

  @override
  Widget build(BuildContext context) => switch (tab) {
    DuoTab.talk || DuoTab.jobs => DuoJobs(
      duo: duo,
      board: board,
      onBench: onBench,
      focus: job,
    ),
    DuoTab.benches => DuoBenches(duo: duo, board: board, onBench: onBench),
    DuoTab.routines => DuoRoutines(duo, key: ValueKey('routines-${duo.id}')),
    DuoTab.memory => DuoMemory(duo),
  };

  static const width = 500.0;

  /// Daqui para baixo a conversa e a coluna não cabem lado a lado.
  static const sideBySide = width + 420 + EgeonSpace.s6;
}

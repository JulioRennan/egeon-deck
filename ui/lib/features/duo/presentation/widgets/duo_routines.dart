import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_routine.dart';
import '../cubit/duos_cubit.dart';
import 'duo_parts.dart';
import 'duo_words.dart';
import 'routine_form.dart';

/// O que ele olha sozinho, na hora marcada. O formulário abre no lugar da
/// lista: a conversa continua ao lado.
class DuoRoutines extends StatefulWidget {
  const DuoRoutines(this.duo, {super.key});

  final Duo duo;

  @override
  State<DuoRoutines> createState() => _DuoRoutinesState();
}

class _DuoRoutinesState extends State<DuoRoutines> {
  /// O formulário aberto: vazio, uma rotina nova; nulo, a lista.
  String? _editing;

  void _edit(String? routine) => setState(() => _editing = routine);

  @override
  Widget build(BuildContext context) {
    final duo = widget.duo;
    final editing = _editing;
    // A que sumiu enquanto se editava (você pediu na conversa) volta à lista.
    if (editing != null && (editing.isEmpty || duo.routine(editing) != null)) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: RoutineFormCard(
          key: ValueKey('routine-form-$editing'),
          duo: duo,
          routine: duo.routine(editing),
          onClose: () => _edit(null),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, EgeonSpace.s4),
          child: Row(
            spacing: EgeonSpace.s4,
            children: [
              Expanded(
                child: Text(
                  'Peça na conversa ou crie aqui. Elas não param as tarefas.',
                  style: duoSmall(context),
                ),
              ),
              Button(
                key: const ValueKey('duo-routine-new'),
                label: 'Nova rotina',
                size: ButtonSize.sm,
                onPressed: () => _edit(''),
              ),
            ],
          ),
        ),
        for (final routine in duo.routines)
          Padding(
            key: ValueKey('duo-routine-${routine.id}'),
            padding: const EdgeInsets.only(bottom: EgeonSpace.s3),
            child: _RoutineCard(
              duo: duo,
              routine: routine,
              onEdit: () => _edit(routine.id),
            ),
          ),
      ],
    );
  }
}

class _RoutineCard extends StatelessWidget {
  const _RoutineCard({
    required this.duo,
    required this.routine,
    required this.onEdit,
  });

  final Duo duo;
  final DuoRoutine routine;
  final VoidCallback onEdit;

  void _more(BuildContext context) {
    final duos = context.read<DuosCubit>();
    void act(DuoRoutineAction action) =>
        unawaited(duos.actOnRoutine(duo.id, routine.id, action));
    showMenu(
      context,
      anchor: globalRectOf(context),
      placement: PopoverPlacement.bottomEnd,
      items: [
        MenuItem('Editar', onSelected: onEdit),
        MenuItem(
          'Rodar agora',
          onSelected: routine.running ? null : () => act(DuoRoutineAction.run),
        ),
        if (routine.paused)
          MenuItem(
            'Voltar a rodar',
            onSelected: () => act(DuoRoutineAction.resume),
          )
        else
          MenuItem('Parar', onSelected: () => act(DuoRoutineAction.pause)),
        const MenuSeparator(),
        MenuItem(
          'Apagar',
          danger: true,
          onSelected: () => act(DuoRoutineAction.remove),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final last = routine.last;
    return DuoBox(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
      child: Row(
        spacing: EgeonSpace.s3,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  routineName(routine.form),
                  style: duoText(context, strong: true),
                ),
                Text(whenText(routine.form.when), style: duoSmall(context)),
                const SizedBox(height: 6),
                Text(
                  last == null || last.isEmpty ? 'Ainda não rodou' : last,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: duoSmall(
                    context,
                    color: last == null ? null : context.eg.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: EgeonSpace.s2,
            children: [
              if (routine.history.isNotEmpty) RoutineRuns(routine.history),
              Text(
                routineNext(routine, DateTime.now()),
                style: duoSmall(context),
              ),
            ],
          ),
          Builder(
            builder: (context) => IconButton(
              key: ValueKey('duo-routine-more-${routine.id}'),
              icon: EgIcons.more,
              tooltip: 'Mais ações',
              compact: true,
              onPressed: () => _more(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// As últimas sete rodadas, um traço cada. A que falhou tem a metade da
/// altura: a cor sozinha não chega a todo mundo.
class RoutineRuns extends StatelessWidget {
  const RoutineRuns(this.runs, {super.key});

  final List<DuoRunResult> runs;

  static const shown = 7;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final last = runs.length <= shown
        ? runs
        : runs.sublist(runs.length - shown);
    int count(DuoRunResult result) => last.where((r) => r == result).length;
    String said(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    final summary = [
      if (count(DuoRunResult.quiet) case final n when n > 0) '$n sem novidade',
      if (count(DuoRunResult.found) case final n when n > 0)
        said(n, 'achou algo', 'acharam algo'),
      if (count(DuoRunResult.failed) case final n when n > 0)
        said(n, 'falhou', 'falharam'),
      if (count(DuoRunResult.skipped) case final n when n > 0)
        said(n, 'pulada, com tudo parado', 'puladas, com tudo parado'),
    ].join(', ');
    return Tooltip(
      message: 'Últimas rodadas: $summary',
      child: Semantics(
        label: 'Últimas rodadas: $summary',
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 3,
          children: [
            for (final run in last)
              Container(
                width: 8,
                height: run == DuoRunResult.failed ? 9 : 18,
                decoration: BoxDecoration(
                  color: switch (run) {
                    DuoRunResult.quiet => c.success,
                    DuoRunResult.found => c.accent,
                    DuoRunResult.failed => c.danger,
                    DuoRunResult.skipped => c.lineHover,
                  },
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

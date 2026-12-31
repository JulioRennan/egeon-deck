import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/motion.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/menu_entry.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../sidebar/presentation/widgets/sidebar_section.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../../domain/entities/duo_job.dart';
import '../cubit/duo_screen_cubit.dart';
import '../cubit/duos_cubit.dart';
import 'duo_face.dart';
import 'duo_words.dart';

/// Os Duos no menu lateral aberto (decisão 148): cada um com as bancadas em
/// que trabalha, que por isso não aparecem em "Suas bancadas".
class DuoMenuSection extends StatefulWidget {
  const DuoMenuSection({
    required this.onOpen,
    required this.onBench,
    required this.onCreate,
    required this.onAll,
    super.key,
  });

  /// Pôr o Duo na tela; com [job], já na tarefa.
  final void Function(String duo, {String? job}) onOpen;
  final ValueChanged<String> onBench;
  final VoidCallback onCreate;

  /// Todos eles, lado a lado.
  final VoidCallback onAll;

  @override
  State<DuoMenuSection> createState() => _DuoMenuSectionState();
}

class _DuoMenuSectionState extends State<DuoMenuSection> {
  bool _open = true;

  /// O que se abriu ou fechou à mão; sem isso, só o Duo em que se está vem
  /// aberto.
  final _expanded = <String, bool>{};

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DuosCubit>().state;
    if (state is DuosWaiting) return const SizedBox.shrink();
    final board = state.board;
    final screen = context.watch<DuoScreenCubit>().state;
    final onScreen = screen.duo;
    return SidebarSection(
      emblem: const DuoEmblem.section(),
      title: 'Duos',
      open: _open,
      onToggle: () => setState(() => _open = !_open),
      attention: board.duos.fold(0, (sum, d) => sum + d.waiting),
      addTooltip: 'Criar um Duo',
      onAdd: widget.onCreate,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: EgeonSpace.s2,
        children: [
          if (board.duos.isEmpty) _Egg(onPressed: widget.onCreate),
          for (final duo in board.duos)
            _DuoEntry(
              key: ValueKey('menu-duo-${duo.id}'),
              duo: duo,
              board: board,
              selected: duo.id == onScreen,
              expanded:
                  _expanded[duo.id] ??
                  (board.duos.length == 1 || duo.id == onScreen),
              // Com o Duo na tela, a bancada de trás não está à vista.
              currentBench: screen.isOpen
                  ? null
                  : board.organization.activeBench?.id,
              onToggle: (open) => setState(() => _expanded[duo.id] = open),
              onOpen: widget.onOpen,
              onBench: widget.onBench,
            ),
          if (board.duos.isNotEmpty)
            _SeeAll(selected: screen is DuoScreenAll, onPressed: widget.onAll),
        ],
      ),
    );
  }
}

class _SeeAll extends StatelessWidget {
  const _SeeAll({required this.selected, required this.onPressed});

  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      key: const ValueKey('menu-duo-all'),
      onPressed: onPressed,
      semanticLabel: 'Ver todos os Duos',
      builder: (context, s) => Container(
        height: MenuEntry.height,
        padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: selected
              ? c.steel
              : s.hovered
              ? EgeonColors.overlay4
              : null,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
        ),
        child: Text(
          'Ver todos',
          style: _detail(
            selected || s.hovered ? c.textPrimary : c.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Sem Duo nenhum: o convite.
class _Egg extends StatelessWidget {
  const _Egg({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      key: const ValueKey('menu-duo-create'),
      onPressed: onPressed,
      semanticLabel: 'Criar um Duo',
      builder: (context, s) => Container(
        height: _DuoEntry.height,
        padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
        decoration: BoxDecoration(
          color: s.hovered ? EgeonColors.overlay4 : null,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
        ),
        child: Row(
          spacing: EgeonSpace.s3,
          children: [
            const DuoEmblem.egg(),
            Text(
              'Criar um Duo',
              style: _name(c).copyWith(fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
    );
  }
}

TextStyle _name(EgeonColors c) => EgeonType.label.copyWith(
  color: c.textPrimary,
  fontWeight: FontWeight.w600,
  decoration: TextDecoration.none,
);

TextStyle _detail(Color color) => EgeonType.caption.copyWith(
  color: color,
  fontWeight: FontWeight.w400,
  letterSpacing: 0,
  decoration: TextDecoration.none,
);

/// O que espera você vem primeiro.
int _weight(DuoJobState state) => switch (state) {
  DuoJobState.asking || DuoJobState.blocked => 0,
  DuoJobState.ready => 1,
  _ => 2,
};

/// As tarefas que têm (ou estão abrindo) bancada, na ordem do menu.
List<DuoJob> duoMenuJobs(Duo duo) {
  final jobs = [
    for (final job in duo.jobs)
      if (!job.state.isOver &&
          (job.workbench != null || job.state != DuoJobState.queued))
        job,
  ];
  // `sort` não promete manter a ordem dos iguais: o índice desempata.
  final order = [for (final (i, job) in jobs.indexed) (job, i)]
    ..sort((a, b) {
      final byWeight = _weight(a.$1.state).compareTo(_weight(b.$1.state));
      return byWeight != 0 ? byWeight : a.$2.compareTo(b.$2);
    });
  return [for (final (job, _) in order) job];
}

class _DuoEntry extends StatelessWidget {
  const _DuoEntry({
    required this.duo,
    required this.board,
    required this.selected,
    required this.expanded,
    required this.currentBench,
    required this.onToggle,
    required this.onOpen,
    required this.onBench,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final bool selected;
  final bool expanded;
  final String? currentBench;
  final ValueChanged<bool> onToggle;
  final void Function(String duo, {String? job}) onOpen;
  final ValueChanged<String> onBench;

  static const height = 44.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final color = duoColor(duo.profile.face);
    final jobs = duoMenuJobs(duo);
    final waiting = duo.jobs
        .where((j) => j.state == DuoJobState.queued && j.workbench == null)
        .length;
    final has = jobs.isNotEmpty || waiting > 0;
    final toggle = '${expanded ? 'Esconder' : 'Ver'} as bancadas: ${duo.name}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: height,
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.15) : null,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
          ),
          child: Row(
            children: [
              Expanded(
                child: Pressable(
                  onPressed: () => onOpen(duo.id),
                  semanticLabel: duo.waiting == 0
                      ? duo.name
                      : '${duo.name}, ${duo.waiting} esperando você',
                  builder: (context, s) => Container(
                    height: height,
                    padding: const EdgeInsets.symmetric(
                      horizontal: EgeonSpace.s2,
                    ),
                    decoration: BoxDecoration(
                      color: s.hovered && !selected
                          ? EgeonColors.overlay4
                          : null,
                      borderRadius: BorderRadius.circular(EgeonRadius.md),
                    ),
                    child: Row(
                      children: [
                        DuoFace(duo),
                        const SizedBox(width: EgeonSpace.s3),
                        Expanded(
                          child: Text(
                            duo.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _name(c),
                          ),
                        ),
                        if (duo.waiting > 0) AttentionCount(duo.waiting),
                      ],
                    ),
                  ),
                ),
              ),
              if (has)
                Tooltip(
                  message: toggle,
                  child: Pressable(
                    key: ValueKey('menu-duo-toggle-${duo.id}'),
                    onPressed: () => onToggle(!expanded),
                    semanticLabel: toggle,
                    builder: (context, s) => Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: s.hovered ? EgeonColors.overlay4 : null,
                        borderRadius: BorderRadius.circular(EgeonRadius.sm),
                      ),
                      child: AnimatedRotation(
                        turns: expanded ? 0.25 : 0,
                        duration: egDuration(context, EgeonMotion.fast),
                        child: EgIcon(
                          EgIcons.chevronRight,
                          size: EgIconSize.xs,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: EgeonBorder.hairline),
            ],
          ),
        ),
        if (has && expanded)
          Container(
            margin: const EdgeInsets.only(left: 21, top: 2),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: color.withValues(alpha: 0.33)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final job in jobs)
                  _DuoBench(
                    key: ValueKey('menu-duo-job-${job.id}'),
                    job: job,
                    name: board.benchOf(job)?.name ?? job.title,
                    project: board.projectName(job.project),
                    selected:
                        job.workbench != null && job.workbench == currentBench,
                    onPressed: () => switch (job.workbench) {
                      final bench? => onBench(bench),
                      null => onOpen(duo.id, job: job.id),
                    },
                  ),
                if (waiting > 0)
                  Pressable(
                    key: ValueKey('menu-duo-queue-${duo.id}'),
                    onPressed: () => onOpen(duo.id),
                    semanticLabel: '$waiting na fila. Ver as tarefas',
                    builder: (context, s) => Container(
                      height: MenuEntry.height,
                      padding: const EdgeInsets.symmetric(
                        horizontal: MenuEntry.inset,
                      ),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '$waiting na fila',
                        style: _detail(
                          s.hovered ? c.textPrimary : c.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Uma bancada do Duo: o nome, o projeto embaixo e o que ela pede.
class _DuoBench extends StatelessWidget {
  const _DuoBench({
    required this.job,
    required this.name,
    required this.project,
    required this.selected,
    required this.onPressed,
    super.key,
  });

  final DuoJob job;
  final String name;
  final String project;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final note = benchNote(job.state);
    return Pressable(
      onPressed: onPressed,
      semanticLabel: '$name, ${note ?? jobNow(job)}',
      builder: (context, s) => Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: MenuEntry.inset),
        decoration: BoxDecoration(
          color: selected
              ? c.steel
              : s.hovered
              ? EgeonColors.overlay4
              : null,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
        ),
        child: Row(
          spacing: EgeonSpace.s3,
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _name(c).copyWith(fontWeight: FontWeight.w400),
                  ),
                  if (project.isNotEmpty)
                    Text(
                      project,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _detail(c.textSecondary),
                    ),
                ],
              ),
            ),
            if (note != null)
              Text(
                note,
                style: _detail(switch (_weight(job.state)) {
                  0 => c.attention,
                  1 => c.success,
                  _ => c.textSecondary,
                }),
              )
            else
              Tooltip(message: jobNow(job), child: const Spinner(size: 12)),
          ],
        ),
      ),
    );
  }
}

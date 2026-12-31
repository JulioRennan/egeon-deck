import 'dart:async';

import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../new_bench/presentation/page/pick_project_page.dart';
import '../../domain/bench_words.dart';
import '../cubit/bench_cast_cubit.dart';

/// Todas as bancadas, como na barra lateral do computador: workspace, projeto
/// e bancada. Recolher vale só aqui.
class BenchTree extends StatefulWidget {
  const BenchTree({
    required this.org,
    required this.team,
    required this.onOpen,
    super.key,
  });

  final Organization org;
  final TeamState team;
  final ValueChanged<OrgBench> onOpen;

  @override
  State<BenchTree> createState() => _BenchTreeState();
}

class _BenchTreeState extends State<BenchTree> {
  final _closed = <String>{};

  @override
  Widget build(BuildContext context) {
    final org = widget.org;
    final orphans = [for (final id in org.orphans) ?org.bench(id)];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      children: [
        for (final (i, space) in org.workspaces.indexed) ...[
          if (i > 0) const SizedBox(height: 16),
          _workspace(space),
          for (final project in space.projects) ...[
            const SizedBox(height: 8),
            _project(project),
          ],
        ],
        if (orphans.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Sem projeto',
            style: TouchType.section.copyWith(color: context.eg.textSecondary),
          ),
          for (final bench in orphans) _bench(bench),
        ],
      ],
    );
  }

  Widget _workspace(OrgWorkspace space) {
    final c = context.eg;
    final count = space.projects.fold(0, (sum, p) => sum + p.benches.length);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.steel,
              borderRadius: BorderRadius.circular(EgeonRadius.md),
            ),
            child: Text(
              space.name.isEmpty
                  ? '?'
                  : space.name.characters.first.toUpperCase(),
              style: TouchType.section.copyWith(color: c.textPrimary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  space.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.body.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  count == 1 ? '1 bancada' : '$count bancadas',
                  style: TouchType.small.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
          TouchIcon(
            EgIcons.more,
            label: 'Mais de ${space.name}',
            onPressed: () => unawaited(_more(space)),
          ),
        ],
      ),
    );
  }

  Future<void> _more(OrgWorkspace space) {
    final ids = {for (final p in space.projects) p.id};
    final open = ids.difference(_closed).isNotEmpty;
    return showActions(
      context,
      title: space.name,
      actions: [
        (
          icon: EgIcons.plus,
          label: 'Nova bancada…',
          run: () => unawaited(push(context, const PickProjectPage())),
          danger: false,
        ),
        (
          icon: open ? EgIcons.chevronRight : EgIcons.chevronDown,
          label: open ? 'Recolher os projetos' : 'Abrir os projetos',
          run: () => setState(
            () => open ? _closed.addAll(ids) : _closed.removeAll(ids),
          ),
          danger: false,
        ),
      ],
    );
  }

  Widget _project(OrgProject project) {
    final c = context.eg;
    final open = !_closed.contains(project.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: open,
          child: Pressable(
            semanticLabel: '${project.name}, ${project.benches.length}',
            onPressed: () => setState(
              () => open ? _closed.add(project.id) : _closed.remove(project.id),
            ),
            builder: (context, s) => ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  EgIcon(
                    open ? EgIcons.chevronDown : EgIcons.chevronRight,
                    size: 16,
                    color: c.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  EgIcon(EgIcons.folder, size: 18, color: c.textSecondary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      project.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TouchType.body.copyWith(
                        fontWeight: FontWeight.w500,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    '${project.benches.length}',
                    style: TouchType.mono(13).copyWith(
                      fontWeight: FontWeight.w500,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (open)
          for (final id in project.benches)
            if (widget.org.bench(id) case final bench?)
              Padding(
                padding: const EdgeInsets.only(left: 26),
                child: _bench(bench, project),
              ),
      ],
    );
  }

  Widget _bench(OrgBench bench, [OrgProject? project]) {
    final c = context.eg;
    final named = benchSays(bench, widget.team.of(bench.id).thread);
    // O nome de quem só importa quando ele precisa de você.
    final says = named.tone == BenchTone.attention
        ? named
        : benchSays(bench, null);
    final worktree =
        project != null &&
        project.path.isNotEmpty &&
        bench.path != project.path;
    return Pressable(
      key: ValueKey('bench-${bench.id}'),
      semanticLabel: '${bench.name}. ${says.text}',
      onPressed: () => widget.onOpen(bench),
      builder: (context, s) => ColoredBox(
        color: s.pressed ? c.carbon : EgeonColors.clear,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            bench.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TouchType.body.copyWith(
                              fontWeight: FontWeight.w600,
                              color: benchColor(c, bench),
                            ),
                          ),
                        ),
                        if (worktree) ...[
                          const SizedBox(width: 8),
                          EgIcon(
                            EgIcons.branch,
                            size: 16,
                            color: c.textSecondary,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      says.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TouchType.small.copyWith(
                        color: says.tone == BenchTone.attention
                            ? c.attention
                            : c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (bench.agents > 0) ...[
                const SizedBox(width: 12),
                BlocProvider(
                  key: ValueKey(bench.id),
                  create: (_) => inject<BenchCastCubit>(bench.id),
                  child: BlocBuilder<BenchCastCubit, List<CanvasCard>>(
                    builder: (context, agents) => FaceStack([
                      for (final a in agents)
                        Persona(a.id, avatar: a.avatar, color: a.color),
                    ], size: 32),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

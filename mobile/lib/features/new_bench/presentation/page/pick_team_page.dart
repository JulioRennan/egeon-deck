import 'dart:async';

import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';
import 'package:egeon_client/features/workbench/domain/entities/new_bench.dart';
import 'package:egeon_client/features/workbench/domain/entities/project_choice.dart';
import 'package:egeon_client/features/workbench/domain/repository/workbench_repository.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/controls.dart';
import '../../../../commons/widgets/entry.dart';
import '../../../../commons/widgets/footer.dart';
import '../../../../commons/widgets/panel.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/skill_tile.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../commons/widgets/team_map.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../bench/presentation/page/bench_page.dart';

/// O segundo passo: quem vai trabalhar, e se numa worktree.
class PickTeamPage extends StatefulWidget {
  const PickTeamPage({required this.project, this.template, super.key});

  final ProjectChoice project;
  final String? template;

  @override
  State<PickTeamPage> createState() => _PickTeamPageState();
}

class _PickTeamPageState extends State<PickTeamPage> {
  final _benches = inject<WorkbenchRepository>();
  final _name = TextEditingController();
  List<BenchTemplate>? _templates;
  NewBenchInfo? _info;
  late var _picked = widget.template;
  late var _worktree = widget.project.isMulti;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final ok = await attempt(context, () async {
      final (templates, info) = await (
        _benches.templates(),
        _benches.newBenchInfo(widget.project.id),
      ).wait;
      if (!mounted) return;
      setState(() {
        _templates = templates;
        _info = info;
        // Já há bancada na pasta: outra nela mexeria nos mesmos arquivos.
        _worktree = widget.project.isMulti || (info.isGit && info.here > 0);
        _picked ??= templates.firstOrNull?.name;
      });
    });
    if (!ok && mounted) await Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    setState(() => _busy = true);
    final name = _name.text.trim();
    final template = (_picked?.isEmpty ?? true) ? null : _picked;
    String? id;
    await attempt(context, () async {
      id = _worktree
          ? await _benches.createInWorktree(
              NewBenchRequest(
                project: widget.project.id,
                branch: _info!.suggestedBranch,
                base: _info!.base,
                name: name.isEmpty ? null : name,
                template: template,
              ),
            )
          : await _benches.create(
              path: widget.project.path,
              project: widget.project.id,
              name: name.isEmpty ? null : name,
              template: template,
            );
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (id case final id?) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      await push(context, BenchPage(benchId: id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final templates = _templates;
    // O projeto não tem cor própria: vale a da primeira bancada dele.
    final sibling = context
        .read<TeamCubit>()
        .state
        .org
        ?.workbenches
        .where((bench) => bench.project == widget.project.id)
        .firstOrNull;
    return Screen(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenBar(
            title: 'Quem vai trabalhar?',
            subtitle: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Nova bancada em '),
                  named(
                    widget.project.name,
                    sibling == null ? c.accent : benchColor(c, sibling),
                  ),
                ],
              ),
            ),
          ),
          if (templates == null)
            const Expanded(child: Center(child: Spinner(size: 24)))
          else ...[
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  Tiles(
                    columns: 2,
                    gap: 10,
                    children: [
                      for (final item in templates) _team(c, item),
                      _empty(c),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_info!.isGit)
                    ToggleRow(
                      key: const ValueKey('worktree'),
                      title: 'Criar numa worktree nova',
                      detail: widget.project.isMulti
                          ? 'Um multi-projeto só nasce em worktree'
                          : 'O que já está aberto no projeto não é tocado',
                      on: _worktree,
                      onChanged: widget.project.isMulti
                          ? null
                          : (on) => setState(() => _worktree = on),
                    ),
                  const SizedBox(height: 14),
                  Labeled(
                    label: 'Nome',
                    child: Entry(
                      key: const ValueKey('bench-name'),
                      controller: _name,
                      placeholder: 'Em branco, a IA nomeia',
                    ),
                  ),
                ],
              ),
            ),
            Footer(
              child: TouchButton(
                tall: true,
                key: const ValueKey('create-bench'),
                label: 'Criar bancada',
                kind: TouchKind.primary,
                loading: _busy,
                onPressed: () => unawaited(_create()),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _team(EgeonColors c, BenchTemplate item) => _card(
    c,
    id: item.name,
    name: item.name,
    detail: crewText(item),
    top: TeamMap(
      item,
      size: MapSize.choice,
      edge: (_picked ?? '') == item.name ? 2 : 1,
    ),
  );

  Widget _empty(EgeonColors c) => _card(
    c,
    id: '',
    name: 'Vazia',
    detail: 'Você chama quem quiser',
    top: Stage(
      glow: c.accent,
      at: const Offset(0.5, 0.5),
      strength: 0.08,
      ground: c.obsidian,
      child: SizedBox(
        height: 118,
        child: Center(
          child: EgIcon.scaled(
            EgIcons.plus,
            dimension: 28,
            color: c.textSecondary,
          ),
        ),
      ),
    ),
  );

  Widget _card(
    EgeonColors c, {
    required String id,
    required String name,
    required String detail,
    required Widget top,
  }) {
    final on = (_picked ?? '') == id;
    return Semantics(
      selected: on,
      child: Panel(
        key: ValueKey('team-$name'),
        radius: EgeonRadius.xl,
        edge: on ? c.accent : null,
        edgeWidth: on ? 2 : 1,
        semanticLabel: '$name. $detail',
        onPressed: () => setState(() => _picked = id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            top,
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 7, 12, 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TouchType.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    detail,
                    style: TouchType.small.copyWith(
                      height: 22 / 13,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

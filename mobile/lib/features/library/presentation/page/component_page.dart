import 'dart:async';

import 'package:collection/collection.dart';
import 'package:egeon_client/commons/utils/effort_names.dart';
import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_tool.dart';
import 'package:egeon_client/features/canvas/domain/repository/canvas_repository.dart';
import 'package:egeon_client/features/library/domain/entities/library.dart';
import 'package:egeon_client/features/library/domain/repository/library_repository.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/feed.dart';
import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/footer.dart';
import '../../../../commons/widgets/portrait_stage.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../bench/presentation/page/bench_page.dart';
import '../../../benches/domain/bench_order.dart';
import '../../domain/bench_place.dart';
import '../widgets/bench_choice.dart';
import '../widgets/model_tag.dart';
import 'component_form_page.dart';
import 'library_page.dart';

/// Um agente pronto da biblioteca: quem é, e para qual bancada levar.
class ComponentPage extends StatelessWidget {
  const ComponentPage(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) => Screen(
    top: false,
    bottom: false,
    child: Feed<Library>(
      open: () => inject<LibraryRepository>().watch(),
      builder: (context, library) {
        final item = library?.components.firstWhereOrNull(
          (i) => i.name == name,
        );
        if (item != null) return _Component(item);
        return SafeArea(
          child: Column(
            children: [
              const ScreenBar(title: ''),
              Expanded(
                child: Center(
                  child: library == null
                      ? const Spinner(size: 24)
                      : const EmptyNote(
                          title: 'Este componente saiu da biblioteca',
                        ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _Component extends StatefulWidget {
  const _Component(this.item);

  final ComponentInfo item;

  @override
  State<_Component> createState() => _ComponentState();
}

class _ComponentState extends State<_Component> {
  String? _picked;
  var _busy = false;

  Future<void> _bring(OrgBench bench) async {
    setState(() => _busy = true);
    final canvas = inject<CanvasRepository>();
    final done = await attempt(context, () async {
      final now = await canvas.watch(bench.id).first;
      const tool = CanvasTool.agent;
      await canvas.placeNode(
        bench.id,
        tool,
        freeCorner(now.cards) & tool.defaultNodeSize,
        component: widget.item.name,
      );
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (done) await swap(context, BenchPage(benchId: bench.id));
  }

  Future<void> _more() {
    final library = inject<LibraryRepository>();
    final name = widget.item.name;
    return showActions(
      context,
      title: name,
      actions: [
        (
          icon: EgIcons.edit,
          label: 'Editar…',
          run: () => unawaited(push(context, ComponentFormPage(name: name))),
          danger: false,
        ),
        (
          icon: EgIcons.layers,
          label: 'Duplicar',
          run: () => unawaited(
            attempt(
              context,
              () => library.duplicate(LibrarySection.components, name),
            ),
          ),
          danger: false,
        ),
        (
          icon: EgIcons.x,
          label: 'Apagar…',
          run: () => unawaited(_remove(library, name)),
          danger: true,
        ),
      ],
    );
  }

  Future<void> _remove(LibraryRepository library, String name) async {
    final sure = await confirm(
      context,
      title: 'Apagar $name?',
      text: 'Ele sai da biblioteca. Os agentes já criados continuam.',
      action: 'Apagar',
    );
    if (!sure || !mounted) return;
    final gone = await attempt(
      context,
      () => library.remove(LibrarySection.components, name),
    );
    if (gone && mounted) await Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final item = widget.item;
    final who = componentPersona(item);
    final template = item.template;
    final effort = template.byAgent[template.agent]?.effort;
    final prompt = item.prompt ?? template.prompt ?? '';
    return BlocBuilder<TeamCubit, TeamState>(
      builder: (context, team) {
        final org = team.org;
        final benches = org == null ? const <OrgBench>[] : liveBenches(org);
        final picked =
            benches.firstWhereOrNull((b) => b.id == _picked) ??
            benches.firstOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PortraitStage(
              who: who,
              height: 256,
              action: TouchIcon(
                EgIcons.edit,
                label: 'Editar, duplicar ou apagar',
                color: c.textPrimary,
                onPressed: _more,
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                children: [
                  Text(
                    item.name,
                    style: TouchType.hero.copyWith(color: who.tint(c)),
                  ),
                  Text(
                    template.description ?? item.subtitle,
                    style: TouchType.body.copyWith(color: c.textSecondary),
                  ),
                  if (prompt.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(prompt, maxLines: 6, overflow: TextOverflow.ellipsis),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FactBox(
                          label: 'Modelo',
                          child: ModelTag(
                            cli: template.agent,
                            model: item.model,
                            logo: 16,
                            style: TouchType.button,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FactBox(
                          label: 'Esforço',
                          child: Text(
                            effort == null ? 'padrão' : effortName(effort),
                            style: TouchType.button,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Section(
                    title: 'Levar para',
                    gap: 8,
                    children: [
                      if (benches.isEmpty)
                        Text(
                          'Abra uma bancada para chamar alguém.',
                          style: TouchType.hint.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                      for (final bench in benches)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: BenchChoice(
                            bench: bench,
                            on: bench.id == picked?.id,
                            onPressed: () => setState(() => _picked = bench.id),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Footer(
              child: TouchButton(
                tall: true,
                key: const ValueKey('bring'),
                label: picked == null ? 'Chamar' : 'Chamar para ${picked.name}',
                kind: TouchKind.primary,
                loading: _busy,
                onPressed: picked == null
                    ? null
                    : () => unawaited(_bring(picked)),
              ),
            ),
          ],
        );
      },
    );
  }
}

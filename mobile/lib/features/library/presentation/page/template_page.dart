import 'dart:async';

import 'package:collection/collection.dart';
import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/repository/canvas_repository.dart';
import 'package:egeon_client/features/library/domain/entities/library.dart';
import 'package:egeon_client/features/library/domain/repository/library_repository.dart';
import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/feed.dart';
import '../../../../commons/navigation.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/footer.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/team_map.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../bench/presentation/page/bench_page.dart';
import '../../../benches/domain/bench_order.dart';
import '../../../new_bench/presentation/page/pick_project_page.dart';
import '../../domain/bench_place.dart';
import '../widgets/model_tag.dart';

/// Um time pronto: quem é cada um, e começar uma bancada com ele ou somá-lo a
/// uma que existe.
class TemplatePage extends StatelessWidget {
  const TemplatePage(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) => Screen(
    bottom: false,
    child: Feed<Library>(
      open: () => inject<LibraryRepository>().watch(),
      builder: (context, library) {
        final item = library?.templates.firstWhereOrNull((t) => t.name == name);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScreenBar(
              title: name,
              actions: [
                if (item != null)
                  TouchIcon(
                    EgIcons.edit,
                    label: 'Duplicar ou apagar',
                    onPressed: () => unawaited(_more(context)),
                  ),
              ],
            ),
            if (item == null)
              Expanded(
                child: Center(
                  child: library == null
                      ? const Spinner(size: 24)
                      : const EmptyNote(
                          title: 'Este template saiu da biblioteca',
                        ),
                ),
              )
            else ...[
              Expanded(child: _team(context, library!, item)),
              Footer(
                child: ButtonRow([
                  TouchButton(
                    tall: true,
                    label: 'Chamar para…',
                    padding: 8,
                    onPressed: () => unawaited(_bring(context)),
                  ),
                  TouchButton(
                    tall: true,
                    key: const ValueKey('create-from'),
                    label: 'Criar bancada',
                    kind: TouchKind.primary,
                    padding: 8,
                    onPressed: () => unawaited(
                      push(context, PickProjectPage(template: name)),
                    ),
                  ),
                ]),
              ),
            ],
          ],
        );
      },
    ),
  );

  Widget _team(BuildContext context, Library library, BenchTemplate item) {
    final c = context.eg;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        TeamMap(item, size: MapSize.page),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(crewText(item), style: TextStyle(color: c.textSecondary)),
              const SizedBox(height: 8),
              ...ruled(context, [
                for (final card in item.crew) _member(c, library, card),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  /// Um core mais antigo não manda a função e o modelo; se o membro saiu de um
  /// componente da biblioteca, vêm dele.
  Widget _member(EgeonColors c, Library library, TemplateCard card) {
    final from = library.components.firstWhereOrNull((i) => i.name == card.id);
    if (card.kind == NodeKind.shell) {
      return ListRow(
        minHeight: 58,
        leading: SizedBox.square(
          dimension: 40,
          child: Center(
            child: EgIcon(
              EgIcons.terminal,
              size: EgIconSize.lg,
              color: c.textSecondary,
            ),
          ),
        ),
        title: card.id,
        detail: 'Terminal',
      );
    }
    final who = personaOf(card);
    final agent = card.agent ?? from?.template.agent;
    final model = card.model ?? from?.model;
    return ListRow(
      minHeight: 58,
      leading: RoundFace(who, size: 40, crown: card.maestro),
      name: named(card.id, who.tint(c)),
      detail: card.description ?? from?.template.description ?? from?.subtitle,
      trailing: agent == null || model == null
          ? null
          : ModelTag(cli: agent, model: model),
    );
  }

  Future<void> _bring(BuildContext context) async {
    final org = context.read<TeamCubit>().state.org;
    final benches = org == null ? const <OrgBench>[] : liveBenches(org);
    final id = await pickOne<String>(
      context,
      title: benches.isEmpty ? 'Nenhuma bancada aberta' : 'Chamar para',
      options: [
        for (final b in benches) (value: b.id, label: b.name, detail: null),
      ],
      selected: null,
    );
    if (id == null || !context.mounted) return;
    final canvas = inject<CanvasRepository>();
    final done = await attempt(context, () async {
      final now = await canvas.watch(id).first;
      await canvas.addTemplate(id, name, freeCorner(now.cards));
    });
    if (done && context.mounted) await push(context, BenchPage(benchId: id));
  }

  Future<void> _more(BuildContext context) {
    final library = inject<LibraryRepository>();
    return showActions(
      context,
      title: name,
      actions: [
        (
          icon: EgIcons.copy,
          label: 'Duplicar',
          run: () => unawaited(
            attempt(
              context,
              () => library.duplicate(LibrarySection.templates, name),
            ),
          ),
          danger: false,
        ),
        (
          icon: EgIcons.x,
          label: 'Apagar…',
          run: () => unawaited(_remove(context, library)),
          danger: true,
        ),
      ],
    );
  }

  Future<void> _remove(BuildContext context, LibraryRepository library) async {
    final sure = await confirm(
      context,
      title: 'Apagar $name?',
      text: 'Ele sai da biblioteca. As bancadas já criadas continuam.',
      action: 'Apagar',
    );
    if (!sure || !context.mounted) return;
    final gone = await attempt(
      context,
      () => library.remove(LibrarySection.templates, name),
    );
    if (gone && context.mounted) await Navigator.of(context).maybePop();
  }
}

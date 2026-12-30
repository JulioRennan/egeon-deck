import 'dart:async';

import 'package:egeon_client/commons/utils/search_fold.dart';
import 'package:egeon_client/features/library/domain/entities/library.dart';
import 'package:egeon_client/features/library/domain/repository/library_repository.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/feed.dart';
import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/entry.dart';
import '../../../../commons/widgets/panel.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/segments.dart';
import '../../../../commons/widgets/skill_tile.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../commons/widgets/team_map.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../connection/presentation/widgets/lost_computer.dart';
import '../../../skills/presentation/widgets/skills_shelf.dart';
import '../../../skills/presentation/page/skill_form_page.dart';
import '../widgets/model_tag.dart';
import 'component_form_page.dart';
import 'component_page.dart';
import 'template_page.dart';

/// Os componentes, os times prontos e as skills que o computador guarda.
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, this.section = 0});

  /// A parte que abre: componentes, templates ou skills.
  final int section;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _query = TextEditingController();
  late var _section = widget.section;
  var _searching = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool _matches(Iterable<String?> texts) {
    final wanted = _searching ? searchFold(_query.text) : '';
    return wanted.isEmpty ||
        texts.any((t) => t != null && searchFold(t).contains(wanted));
  }

  @override
  Widget build(BuildContext context) {
    final ready = context.select<TeamCubit, bool>((t) => t.state.org != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TabHeader(
          title: 'Biblioteca',
          actions: [
            TouchIcon(
              _searching ? EgIcons.x : EgIcons.search,
              label: _searching ? 'Fechar a busca' : 'Buscar na biblioteca',
              onPressed: () => setState(() {
                _searching = !_searching;
                _query.clear();
              }),
            ),
            // Template nasce do canvas de uma bancada, no computador.
            if (_section != 1)
              TouchIcon(
                EgIcons.plus,
                key: const ValueKey('library-new'),
                label: _section == 0 ? 'Novo componente' : 'Nova skill',
                color: context.eg.textPrimary,
                onPressed: () => unawaited(
                  push(
                    context,
                    _section == 0
                        ? const ComponentFormPage()
                        : const SkillFormPage(),
                  ),
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Segments(
            items: const [
              (label: 'Componentes', count: null),
              (label: 'Templates', count: null),
              (label: 'Skills', count: null),
            ],
            selected: _section,
            onChanged: (i) => setState(() => _section = i),
          ),
        ),
        if (_searching)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Entry(
              controller: _query,
              placeholder: 'Buscar',
              icon: EgIcons.search,
              autofocus: true,
              onChanged: (_) => setState(() {}),
            ),
          ),
        Expanded(
          child: !ready
              ? const LostComputer(orElse: Center(child: Spinner(size: 24)))
              : _section == 2
              ? SkillsShelf(
                  matches: (skill) => _matches([skill.name, skill.description]),
                )
              : Feed<Library>(
                  open: () => inject<LibraryRepository>().watch(),
                  builder: (context, library) => library == null
                      ? const Center(child: Spinner(size: 24))
                      : _section == 0
                      ? _components(library)
                      : _templates(library),
                ),
        ),
      ],
    );
  }

  static const _padding = EdgeInsets.fromLTRB(16, 0, 16, 12);

  Widget _components(Library library) {
    final shown = [
      for (final item in library.components)
        if (_matches([item.name, item.subtitle, item.prompt])) item,
    ];
    if (shown.isEmpty) {
      return ListView(
        padding: _padding,
        children: const [
          LostComputer(),
          EmptyNote(
            title: 'Nenhum componente',
            text:
                'Um componente é um agente pronto: personagem, papel e modelo.',
            child: Cast(),
          ),
        ],
      );
    }
    return ListView(
      padding: _padding,
      children: [
        const LostComputer(),
        Tiles(
          columns: 2,
          children: [for (final item in shown) _ComponentCard(item)],
        ),
      ],
    );
  }

  Widget _templates(Library library) {
    final shown = [
      for (final item in library.templates)
        if (_matches([item.name])) item,
    ];
    return ListView(
      padding: _padding,
      children: [
        const LostComputer(),
        if (shown.isEmpty)
          const EmptyNote(
            title: 'Nenhum template',
            text:
                'Salve o canvas de uma bancada como template, no computador, e '
                'o time inteiro aparece aqui.',
            child: Cast(),
          ),
        for (final item in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _TemplateCard(item),
          ),
      ],
    );
  }
}

Persona componentPersona(ComponentInfo item) => Persona(
  item.nodeId,
  avatar: item.template.avatar,
  color: item.template.color,
);

class _ComponentCard extends StatelessWidget {
  const _ComponentCard(this.item);

  final ComponentInfo item;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final who = componentPersona(item);
    final color = who.tint(c);
    return Panel(
      key: ValueKey('component-${item.name}'),
      edge: color.withValues(alpha: 0.35),
      semanticLabel: '${item.name}. ${item.subtitle}',
      onPressed: () => unawaited(push(context, ComponentPage(item.name))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stage(
            glow: color,
            at: const Offset(0.5, 0.85),
            strength: 0.34,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Center(child: Figure(who, size: 96)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.name.copyWith(color: color),
                ),
                Text(
                  item.template.description ?? item.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.small.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: 6),
                ModelTag(cli: item.template.agent, model: item.model),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard(this.item);

  final BenchTemplate item;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Panel(
      key: ValueKey('template-${item.name}'),
      edge: glowOf(c, item).withValues(alpha: 0.35),
      semanticLabel: '${item.name}. ${crewText(item)}',
      onPressed: () => unawaited(push(context, TemplatePage(item.name))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TeamMap(
            item,
            height: item.crew.length > 2 ? 142 : 108,
            face: item.crew.length > 2 ? 46 : 52,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.name,
                ),
                const SizedBox(height: 2),
                Text(
                  crewText(item),
                  style: TouchType.hint.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

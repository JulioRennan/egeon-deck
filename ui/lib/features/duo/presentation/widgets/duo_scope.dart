import 'package:egeon_client/commons/utils/search_fold.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/checkbox.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/workspace_mark.dart';
import '../../../../core/domain/entities/organization.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import 'duo_parts.dart';

/// Do que ele cuida: os projetos sob o workspace deles. Marcar o workspace
/// marca os projetos que ele tem hoje.
class DuoScope extends StatefulWidget {
  const DuoScope({
    required this.workspaces,
    required this.chosen,
    required this.onChanged,
    super.key,
  });

  final List<OrgWorkspace> workspaces;

  /// Ids dos projetos marcados.
  final Set<String> chosen;
  final ValueChanged<Set<String>> onChanged;

  @override
  State<DuoScope> createState() => _DuoScopeState();
}

class _DuoScopeState extends State<DuoScope> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// O que a busca deixa ver: o workspace que casa vem inteiro.
  List<(OrgWorkspace, List<OrgProject>)> get _shown {
    final query = searchFold(_query.text);
    bool matches(String name) => searchFold(name).contains(query);
    return [
      for (final workspace in widget.workspaces)
        if (workspace.projects.isNotEmpty)
          if (query.isEmpty || matches(workspace.name))
            (workspace, workspace.projects)
          else if ([
                for (final p in workspace.projects)
                  if (matches(p.name)) p,
              ]
              case final found when found.isNotEmpty)
            (workspace, found),
    ];
  }

  void _set(Iterable<OrgProject> projects, {required bool on}) {
    final ids = {
      for (final p in projects)
        if (p.exists || !on) p.id,
    };
    widget.onChanged(
      on ? {...widget.chosen, ...ids} : widget.chosen.difference(ids),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('duo-scope-search'),
          controller: _query,
          icon: EgIcons.search,
          placeholder: 'Buscar projeto ou workspace',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: EgeonSpace.s3),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.all(EgeonSpace.s2),
            child: Text(
              widget.workspaces.every((w) => w.projects.isEmpty)
                  ? 'Você ainda não tem projeto. Crie um no menu e volte aqui.'
                  : 'Nenhum projeto com esse nome.',
              style: duoSmall(context),
            ),
          ),
        for (final (workspace, projects) in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _Workspace(
              workspace: workspace,
              projects: projects,
              chosen: widget.chosen,
              onSet: _set,
            ),
          ),
      ],
    );
  }
}

class _Workspace extends StatelessWidget {
  const _Workspace({
    required this.workspace,
    required this.projects,
    required this.chosen,
    required this.onSet,
  });

  final OrgWorkspace workspace;

  /// Os que a busca deixou.
  final List<OrgProject> projects;
  final Set<String> chosen;
  final void Function(Iterable<OrgProject> projects, {required bool on}) onSet;

  @override
  Widget build(BuildContext context) {
    final all = workspace.projects;
    final marked = all.where((p) => chosen.contains(p.id)).length;
    final possible = all.where((p) => p.exists).length;
    final whole = marked > 0 && marked >= possible;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Row(
          key: ValueKey('duo-scope-${workspace.id}'),
          label: workspace.name,
          strong: true,
          leading: WorkspaceMark(
            name: workspace.name,
            iconPath: workspace.icon,
            side: 20,
            radius: 6,
          ),
          note: marked == 0
              ? '${all.length} ${all.length == 1 ? 'projeto' : 'projetos'}'
              : '$marked de ${all.length}',
          checked: whole,
          partly: marked > 0 && !whole,
          onPressed: possible == 0 ? null : () => onSet(all, on: !whole),
        ),
        Container(
          margin: const EdgeInsets.only(left: 17),
          padding: const EdgeInsets.only(left: EgeonSpace.s2),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: context.eg.line)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final project in projects)
                _Row(
                  key: ValueKey('duo-scope-${project.id}'),
                  label: project.name,
                  note: project.exists ? project.path : 'pasta ausente',
                  checked: chosen.contains(project.id),
                  onPressed: project.exists || chosen.contains(project.id)
                      ? () => onSet([project], on: !chosen.contains(project.id))
                      : null,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.note,
    required this.checked,
    required this.onPressed,
    this.partly = false,
    this.strong = false,
    this.leading,
    super.key,
  });

  final String label;
  final String note;
  final bool checked;

  /// Uma parte do workspace: o traço, em vez do certo.
  final bool partly;
  final bool strong;
  final Widget? leading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      checked: checked,
      mixed: partly,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: '$label, $note',
        builder: (context, s) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: s.hovered ? EgeonColors.overlay4 : null,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
          ),
          child: Row(
            spacing: EgeonSpace.s2,
            children: [
              ?leading,
              Text(
                label,
                style: duoText(
                  context,
                  strong: strong,
                  color: onPressed == null ? c.textDisabled : null,
                ),
              ),
              Expanded(
                child: Text(
                  note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: duoSmall(context),
                ),
              ),
              ControlBox(
                on: checked || partly,
                state: s,
                shape: BoxShape.rectangle,
                child: checked || partly
                    ? EgIcon(
                        partly ? EgIcons.minus : EgIcons.check,
                        size: EgIconSize.xs,
                        bold: true,
                        color: c.onAccent,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

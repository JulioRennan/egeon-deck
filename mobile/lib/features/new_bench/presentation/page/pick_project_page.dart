import 'dart:async';

import 'package:egeon_client/core/adapters/organization_feed.dart';
import 'package:egeon_client/features/workbench/domain/entities/project_choice.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/home_path.dart';
import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/entry.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import 'pick_team_page.dart';

/// O primeiro passo de uma bancada nova: em que projeto ela nasce.
class PickProjectPage extends StatefulWidget {
  const PickProjectPage({this.template, super.key});

  /// O time já escolhido, quando se vem da Biblioteca.
  final String? template;

  @override
  State<PickProjectPage> createState() => _PickProjectPageState();
}

class _PickProjectPageState extends State<PickProjectPage> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _pick(ProjectChoice project) => unawaited(
    push(context, PickTeamPage(project: project, template: widget.template)),
  );

  @override
  Widget build(BuildContext context) => Screen(
    bottom: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ScreenBar(
          title: 'Nova bancada',
          subtitle: Text('Escolha onde ela nasce'),
        ),
        Expanded(
          child: BlocBuilder<TeamCubit, TeamState>(
            builder: (context, team) {
              final all = [
                for (final space in team.org?.workspaces ?? const [])
                  ProjectGroup.fromOrg(space),
              ];
              final shown = [
                for (final group in all) ?group.matching(_query.text),
              ];
              return ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(16, 8, 16, footerInset(context)),
                children: [
                  Entry(
                    controller: _query,
                    placeholder: 'Buscar projeto ou workspace',
                    icon: EgIcons.search,
                    onChanged: (_) => setState(() {}),
                  ),
                  for (final group in shown) ...[
                    const SizedBox(height: 24),
                    Section(
                      title: group.workspaceName,
                      children: ruled(context, [
                        for (final project in group.projects)
                          _project(context, project),
                      ]).toList(),
                    ),
                  ],
                  if (all.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    ListRow(
                      key: const ValueKey('new-project'),
                      semanticLabel: 'Novo projeto',
                      leading: EgIcon(
                        EgIcons.plus,
                        size: EgIconSize.lg,
                        color: context.eg.textSecondary,
                      ),
                      title: 'Novo projeto…',
                      detail: 'Cria a pasta no computador',
                      opens: true,
                      onPressed: () => unawaited(_create(all)),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    ),
  );

  Widget _project(BuildContext context, ProjectChoice project) {
    final c = context.eg;
    return ListRow(
      key: ValueKey('project-${project.id}'),
      semanticLabel: project.name,
      leading: EgIcon(
        EgIcons.folder,
        size: EgIconSize.lg,
        color: c.textSecondary,
      ),
      title: project.name,
      detailSpan: TextSpan(
        text: project.exists
            ? homePath(project.path)
            : 'A pasta não existe mais',
        style: project.exists
            ? TouchType.mono(12, 18).copyWith(color: c.textSecondary)
            : TextStyle(color: c.danger),
      ),
      opens: project.exists,
      onPressed: project.exists ? () => _pick(project) : null,
    );
  }

  Future<void> _create(List<ProjectGroup> groups) async {
    final made = await showSheet<ProjectChoice>(
      context,
      (_) => _NewProject(groups),
    );
    if (made != null && mounted) _pick(made);
  }
}

/// Um projeto novo: o nome e em que workspace. A pasta nasce ao lado das dos
/// outros projetos dele.
class _NewProject extends StatefulWidget {
  const _NewProject(this.groups);

  final List<ProjectGroup> groups;

  @override
  State<_NewProject> createState() => _NewProjectState();
}

class _NewProjectState extends State<_NewProject> {
  final _name = TextEditingController();
  late var _group = widget.groups.first;
  var _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _parent {
    final paths = [
      for (final group in [_group, ...widget.groups])
        for (final project in group.projects)
          if (!project.isMulti && project.path.contains('/')) project.path,
    ];
    if (paths.isEmpty) return '~';
    return paths.first.substring(0, paths.first.lastIndexOf('/'));
  }

  Future<void> _create() async {
    setState(() => _busy = true);
    final name = _name.text.trim();
    ProjectChoice? made;
    final ok = await attempt(context, () async {
      final feed = inject<OrganizationFeed>();
      final reply = await feed.command('create_project', {
        'workspace': _group.workspaceId,
        'name': name,
        'parent': _parent,
        'git': true,
      });
      final path = reply['path'] as String? ?? '';
      final org = await feed
          .watch()
          .firstWhere(
            (org) => org.workspaces.any(
              (w) => w.projects.any((p) => p.path == path),
            ),
          )
          .timeout(const Duration(seconds: 5));
      for (final space in org.workspaces) {
        for (final project in space.projects) {
          if (project.path == path) made = ProjectChoice.fromOrg(project);
        }
      }
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).pop(made);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Novo projeto', style: TouchType.sheet),
      const SizedBox(height: 16),
      Labeled(
        label: 'Nome',
        hint: 'A pasta nasce em $_parent',
        child: Entry(
          key: const ValueKey('project-name'),
          controller: _name,
          placeholder: 'loja',
          autofocus: true,
          onChanged: (_) => setState(() {}),
        ),
      ),
      if (widget.groups.length > 1) ...[
        const SizedBox(height: 12),
        PickButton(
          label: 'Workspace',
          value: _group.workspaceName,
          onPressed: () async {
            final id = await pickOne<String>(
              context,
              title: 'Workspace',
              options: [
                for (final g in widget.groups)
                  (value: g.workspaceId, label: g.workspaceName, detail: null),
              ],
              selected: _group.workspaceId,
            );
            if (id == null) return;
            setState(
              () =>
                  _group = widget.groups.firstWhere((g) => g.workspaceId == id),
            );
          },
        ),
      ],
      const SizedBox(height: 20),
      TouchButton(
        key: const ValueKey('create-project'),
        label: 'Criar projeto',
        kind: TouchKind.primary,
        loading: _busy,
        onPressed: _name.text.trim().isEmpty
            ? null
            : () => unawaited(_create()),
      ),
    ],
  );
}

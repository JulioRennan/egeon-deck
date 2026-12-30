import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/workspace_mark.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/workbench/domain/entities/project_choice.dart';

const _markSide = 30.0;

/// O fio dos projetos desce sob a marca do workspace.
const _threadInset = 18.0;

/// O passo 1 da bancada nova: a busca e os projetos sob o workspace deles. A
/// busca tem o teclado desde que abre; setas andam, Enter e o clique escolhem.
class NewBenchProjects extends StatefulWidget {
  const NewBenchProjects({
    required this.groups,
    required this.onPick,
    this.selected,
    super.key,
  });

  final List<ProjectGroup> groups;
  final ValueChanged<ProjectChoice> onPick;

  /// O projeto de antes, ao voltar do passo 2: já abre marcado.
  final ProjectChoice? selected;

  @override
  State<NewBenchProjects> createState() => _NewBenchProjectsState();
}

class _NewBenchProjectsState extends State<NewBenchProjects> {
  final _query = TextEditingController();
  final _highlightedRow = GlobalKey();

  /// A posição marcada entre os projetos que se pode escolher, de cima a
  /// baixo.
  late var _highlighted = _initial();

  int _initial() {
    final at = _choosable.indexWhere((p) => p.id == widget.selected?.id);
    return at < 0 ? 0 : at;
  }

  @override
  void initState() {
    super.initState();
    if (_highlighted > 0) _reveal();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<ProjectGroup> get _shown => [
    for (final group in widget.groups) ?group.matching(_query.text),
  ];

  /// Os que se pode escolher: o de pasta ausente aparece, mas fica de fora — o
  /// core criaria a bancada num caminho que não existe.
  List<ProjectChoice> get _choosable => [
    for (final group in _shown)
      for (final project in group.projects)
        if (project.exists) project,
  ];

  void _move(int step) {
    final count = _choosable.length;
    if (count == 0) return;
    setState(() => _highlighted = (_highlighted + step) % count);
    _reveal();
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _highlightedRow.currentContext;
      if (row == null || !row.mounted) return;
      // As duas pontas: a linha só rola o que falta para caber, de um lado ou
      // do outro.
      for (final policy in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ]) {
        Scrollable.ensureVisible(row, alignmentPolicy: policy);
      }
    });
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    // Com o acento ainda sendo composto, as teclas são do método de entrada.
    final composing = _query.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        _move(1);
      case LogicalKeyboardKey.arrowUp:
        _move(-1);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        final choosable = _choosable;
        if (event is KeyDownEvent && _highlighted < choosable.length) {
          widget.onPick(choosable[_highlighted]);
        }
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    var next = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s6,
            EgeonSpace.s4,
            EgeonSpace.s6,
            EgeonSpace.s3,
          ),
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (_, event) => _onKey(event),
            child: TextField(
              controller: _query,
              icon: EgIcons.search,
              placeholder: 'Buscar projeto ou workspace',
              autofocus: true,
              onChanged: (_) => setState(() => _highlighted = 0),
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              EgeonSpace.s6,
              0,
              EgeonSpace.s6,
              EgeonSpace.s4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (shown.isEmpty) _Empty(query: _query.text.trim()),
                for (final group in shown) ...[
                  _WorkspaceHeader(group),
                  _Indented(
                    children: [
                      for (final project in group.projects)
                        _row(project, project.exists ? next++ : null),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// [index] é a posição entre os que se pode escolher; nulo, não se pode.
  Widget _row(ProjectChoice project, int? index) {
    final highlighted = index == _highlighted;
    return KeyedSubtree(
      key: highlighted ? _highlightedRow : null,
      // Só o ponteiro que se mexe marca: a lista que rola pelas setas por baixo
      // de um ponteiro parado não rouba a marca.
      child: MouseRegion(
        onHover: (_) {
          if (index != null && _highlighted != index) {
            setState(() => _highlighted = index);
          }
        },
        child: _ProjectRow(
          key: ValueKey('project-${project.id}'),
          project: project,
          highlighted: highlighted,
          onPressed: index == null ? null : () => widget.onPick(project),
        ),
      ),
    );
  }
}

/// O cabeçalho de um grupo: a marca do workspace (a foto ou a inicial) e o nome.
class _WorkspaceHeader extends StatelessWidget {
  const _WorkspaceHeader(this.group);

  final ProjectGroup group;

  @override
  Widget build(BuildContext context) => Padding(
    key: ValueKey('workspace-${group.workspaceId}'),
    padding: const EdgeInsets.symmetric(
      horizontal: EgeonSpace.s1,
      vertical: EgeonSpace.s2,
    ),
    child: Row(
      children: [
        WorkspaceMark(
          name: group.workspaceName,
          iconPath: group.icon,
          side: _markSide,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                group.workspaceName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: EgeonType.label.copyWith(
                  color: context.eg.textPrimary,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                ),
              ),
              Text(
                group.projects.length == 1
                    ? '1 projeto'
                    : '${group.projects.length} projetos',
                style: EgeonType.caption.copyWith(
                  letterSpacing: 0,
                  color: context.eg.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Os projetos ficam recuados sob a marca do workspace, presos por um fio.
class _Indented extends StatelessWidget {
  const _Indented({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: _threadInset),
    padding: const EdgeInsets.only(left: EgeonSpace.s05),
    decoration: BoxDecoration(
      border: Border(left: BorderSide(color: context.eg.line)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class _ProjectRow extends StatelessWidget {
  const _ProjectRow({
    required this.project,
    required this.highlighted,
    required this.onPressed,
    super.key,
  });

  final ProjectChoice project;
  final bool highlighted;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final meta = EgeonType.monoMeta.copyWith(
      fontWeight: FontWeight.w400,
      decoration: TextDecoration.none,
    );
    // Sem a pasta no disco não há onde criar: o motivo no lugar da conta.
    final (note, noteColor) = !project.exists
        ? ('pasta ausente', c.danger)
        : project.stored
        ? ('na gaveta', c.textMuted)
        : ('${project.benches}', c.textMuted);
    return Semantics(
      selected: highlighted,
      child: Pressable(
        onPressed: onPressed,
        // O teclado fica na busca: quem anda pela lista são as setas.
        canRequestFocus: false,
        semanticLabel: project.name,
        builder: (context, _) => Container(
          margin: const EdgeInsets.only(bottom: EgeonSpace.s05),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: highlighted ? c.accentSoft : null,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
            border: Border.all(
              color: highlighted ? c.accent : EgeonColors.clear,
            ),
          ),
          child: Row(
            children: [
              EgIcon(
                EgIcons.folder,
                color: project.exists ? c.textSecondary : c.textDisabled,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  project.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.small.copyWith(
                    fontWeight: FontWeight.w500,
                    color: project.exists ? c.textPrimary : c.textDisabled,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              const SizedBox(width: EgeonSpace.s2),
              Text(note, style: meta.copyWith(color: noteColor)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s3),
    child: Text(
      query.isEmpty
          ? 'Nenhum projeto ainda. Crie um workspace com a pasta dele pelo + da '
                'barra lateral.'
          : 'Nenhum projeto com "$query".',
      style: EgeonType.small.copyWith(
        color: context.eg.textMuted,
        decoration: TextDecoration.none,
      ),
    ),
  );
}

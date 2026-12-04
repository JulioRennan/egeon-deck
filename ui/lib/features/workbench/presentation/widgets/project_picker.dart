import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../commons/widgets/workspace_mark.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/project_choice.dart';

/// Onde a bancada nova vai nascer.
sealed class ProjectPick {
  const ProjectPick();
}

class PickedProject extends ProjectPick {
  const PickedProject(this.project);

  final ProjectChoice project;
}

/// Uma pasta solta, fora de qualquer projeto: quem abriu a janela a pergunta.
class PickedFolder extends ProjectPick {
  const PickedFolder();
}

/// A altura a partir da qual a lista rola.
const _listHeight = 320.0;

const _markSide = 20.0;

/// O fio dos projetos desce do meio da marca do workspace.
const _threadInset = _markSide / 2 - 1;

/// A janela da bancada nova: só escolher o projeto, agrupado por workspace. A
/// busca tem o teclado desde que abre; setas andam e Enter escolhe. Não pede
/// nome: o core nomeia a bancada pelo primeiro prompt.
Future<ProjectPick?> showProjectPicker(
  BuildContext context, {
  required List<ProjectGroup> groups,
  String title = 'Nova bancada',
}) => showFormDialog<ProjectPick>(
  context,
  builder: (_, close) => _Body(title: title, groups: groups, close: close),
);

class _Body extends StatefulWidget {
  const _Body({required this.title, required this.groups, required this.close});

  final String title;
  final List<ProjectGroup> groups;
  final void Function([ProjectPick? result]) close;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final _query = TextEditingController();
  final _highlightedRow = GlobalKey();

  /// A posição marcada entre os projetos que se pode escolher, de cima a
  /// baixo.
  var _highlighted = 0;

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

  void _pick(ProjectChoice project) => widget.close(PickedProject(project));

  void _move(int step) {
    final count = _choosable.length;
    if (count == 0) return;
    setState(() => _highlighted = (_highlighted + step) % count);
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
          _pick(choosable[_highlighted]);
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
    return FormDialogBody(
      title: widget.title,
      actions: [
        FormDialogButton(
          'Outra pasta…',
          onTap: () => widget.close(const PickedFolder()),
        ),
        FormDialogButton('Cancelar', onTap: widget.close),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Focus(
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
          const SizedBox(height: EgeonSpace.s3),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _listHeight),
            child: shown.isEmpty
                ? _Empty(query: _query.text.trim())
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, group) in shown.indexed) ...[
                          if (i > 0) const SizedBox(height: EgeonSpace.s3),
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
      ),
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
          onPressed: index == null ? null : () => _pick(project),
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
    padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s1),
    child: Row(
      children: [
        WorkspaceMark(
          name: group.workspaceName,
          iconPath: group.icon,
          side: _markSide,
        ),
        const SizedBox(width: EgeonSpace.s2),
        Expanded(
          child: Text(
            group.workspaceName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.label.copyWith(
              color: context.eg.textPrimary,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.none,
            ),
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
    padding: const EdgeInsets.only(left: EgeonSpace.s2),
    decoration: BoxDecoration(
      border: Border(left: BorderSide(color: context.eg.lineSubtle)),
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
      color: c.textMuted,
      decoration: TextDecoration.none,
    );
    final note = !project.exists
        ? 'pasta ausente'
        : project.isMulti
        ? 'multi · worktree'
        : project.stored
        ? 'na gaveta'
        : null;
    return Semantics(
      selected: highlighted,
      child: Pressable(
        onPressed: onPressed,
        // O teclado fica na busca: quem anda pela lista são as setas.
        canRequestFocus: false,
        semanticLabel: project.name,
        builder: (context, _) => DecoratedBox(
          decoration: BoxDecoration(
            color: highlighted ? c.accentSoft : null,
            borderRadius: BorderRadius.circular(EgeonRadius.sm),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: EgeonSpace.s2,
              vertical: EgeonSpace.s1,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        project.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: EgeonType.small.copyWith(
                          color: highlighted
                              ? c.accent
                              : project.exists
                              ? c.textPrimary
                              : c.textDisabled,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    if (note != null) ...[
                      const SizedBox(width: EgeonSpace.s2),
                      Text(
                        note,
                        style: project.exists
                            ? meta
                            : meta.copyWith(color: c.danger),
                      ),
                    ],
                  ],
                ),
                if (project.path.isNotEmpty)
                  Text(
                    project.path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: meta,
                  ),
              ],
            ),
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
          ? 'Nenhum projeto cadastrado.'
          : 'Nenhum projeto com "$query".',
      style: EgeonType.small.copyWith(
        color: context.eg.textMuted,
        decoration: TextDecoration.none,
      ),
    ),
  );
}

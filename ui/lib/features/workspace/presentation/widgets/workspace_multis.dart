import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/checkbox.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/first_line.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/workspace_draft.dart';
import 'workspace_section.dart';

/// O bloco Multi-projetos: uma linha por multi-projeto, e o aberto mostra o
/// nome e os projetos que ele junta ali mesmo.
class WorkspaceMultis extends StatelessWidget {
  const WorkspaceMultis({
    required this.multis,
    required this.open,
    required this.folders,
    required this.nameOf,
    required this.savedName,
    required this.onToggle,
    required this.onChanged,
    required this.onRemove,
    required this.onNew,
    super.key,
  });

  final List<MultiDraft> multis;

  /// O que está aberto para editar; nulo, nenhum.
  final int? open;
  final List<String> folders;

  /// O nome do projeto de uma pasta.
  final String Function(String folder) nameOf;

  /// O nome gravado de um multi-projeto: é o que vale se o campo ficar vazio.
  final String? Function(MultiDraft multi) savedName;
  final ValueChanged<int> onToggle;
  final void Function(int index, MultiDraft multi) onChanged;
  final ValueChanged<int> onRemove;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) => WorkspaceSection(
    title: 'Multi-projetos',
    hint: 'Juntam projetos numa pasta só, para uma bancada mexer em todos',
    action: folders.isEmpty
        ? null
        : Button(
            label: 'Novo multi-projeto',
            icon: EgIcons.plus,
            kind: ButtonKind.ghost,
            size: ButtonSize.sm,
            onPressed: onNew,
          ),
    children: [
      for (final (i, multi) in multis.indexed)
        if (i == open)
          _OpenBox(
            children: [
              _row(context, i, multi, line: false),
              _Editor(
                // Outro multi-projeto é outro campo de nome.
                key: ValueKey('multi-editor-$i-${multi.id}'),
                multi: multi,
                folders: folders,
                nameOf: nameOf,
                savedName: savedName(multi),
                onChanged: (multi) => onChanged(i, multi),
              ),
            ],
          )
        else
          _row(context, i, multi),
      if (multis.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s4,
            EgeonSpace.s1,
            EgeonSpace.s4,
            14,
          ),
          child: Text(
            'Com dois projetos ou mais, dá para juntar alguns num '
            'multi-projeto.',
            style: workspaceHint(context),
          ),
        ),
    ],
  );

  Widget _row(
    BuildContext context,
    int index,
    MultiDraft multi, {
    bool line = true,
  }) {
    final c = context.eg;
    final name = [
      multi.name,
      savedName(multi) ?? '',
      'Novo multi-projeto',
    ].firstWhere((name) => name.isNotEmpty);
    return WorkspaceRow(
      key: ValueKey('multi-$index'),
      line: line,
      children: [
        EgIcon(EgIcons.folders, color: c.textSecondary),
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220),
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.small.copyWith(
              color: c.textPrimary,
              fontWeight: FontWeight.w500,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 20,
            child: FirstLine(
              children: [
                for (final folder in multi.folders)
                  Padding(
                    padding: const EdgeInsets.only(right: EgeonSpace.s1),
                    child: WorkspaceChip(nameOf(folder)),
                  ),
              ],
            ),
          ),
        ),
        IconButton(
          key: ValueKey('multi-edit-$index'),
          icon: EgIcons.edit,
          tooltip: line ? 'Editar multi-projeto' : 'Fechar a edição',
          compact: true,
          onPressed: () => onToggle(index),
        ),
        IconButton(
          key: ValueKey('multi-remove-$index'),
          icon: EgIcons.x,
          tooltip: 'Tirar multi-projeto',
          compact: true,
          onPressed: () => onRemove(index),
        ),
      ],
    );
  }
}

class _OpenBox extends StatelessWidget {
  const _OpenBox({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(6, EgeonSpace.s05, 6, EgeonSpace.s2),
    decoration: BoxDecoration(
      color: context.eg.accent.withValues(alpha: 0.04),
      borderRadius: BorderRadius.circular(EgeonRadius.md),
      border: Border.all(color: context.eg.accent),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class _Editor extends StatelessWidget {
  const _Editor({
    required this.multi,
    required this.folders,
    required this.nameOf,
    required this.savedName,
    required this.onChanged,
    super.key,
  });

  final MultiDraft multi;
  final List<String> folders;
  final String Function(String folder) nameOf;
  final String? savedName;
  final ValueChanged<MultiDraft> onChanged;

  /// Na ordem das pastas do workspace, e não na dos cliques.
  void _toggle(String folder) => onChanged(
    multi.copyWith(
      folders: [
        for (final f in folders)
          if (multi.folders.contains(f) != (f == folder)) f,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, EgeonSpace.s1, 10, EgeonSpace.s3),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('multi-name'),
          initialValue: multi.name,
          label: 'Nome',
          placeholder: savedName ?? 'Em branco, junta os nomes dos projetos',
          autofocus: true,
          onChanged: (name) => onChanged(multi.copyWith(name: name.trim())),
        ),
        const SizedBox(height: 10),
        Text(
          'Projetos que ele junta',
          style: EgeonType.caption.copyWith(
            letterSpacing: 0,
            fontWeight: FontWeight.w500,
            color: context.eg.textSecondary,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) => Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final folder in folders)
                SizedBox(
                  width: (box.maxWidth - 6) / 2,
                  child: _Pick(
                    key: ValueKey('multi-pick-$folder'),
                    name: nameOf(folder),
                    on: multi.folders.contains(folder),
                    onPressed: () => _toggle(folder),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text.rich(
          TextSpan(
            children: [
              if (multi.id == null)
                const TextSpan(text: 'Fica numa pasta própria')
              else ...[
                const TextSpan(text: 'Fica em '),
                TextSpan(
                  text: 'projects/${multi.id}/',
                  style: EgeonType.monoMeta.copyWith(
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
              const TextSpan(
                text:
                    ', com um link para cada repositório. Em worktree, nasce '
                    'uma por repositório.',
              ),
            ],
          ),
          style: workspaceHint(context),
        ),
      ],
    ),
  );
}

class _Pick extends StatelessWidget {
  const _Pick({
    required this.name,
    required this.on,
    required this.onPressed,
    super.key,
  });

  final String name;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      checked: on,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: name,
        builder: (context, state) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: on ? c.accentSoft : c.obsidian,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
            border: Border.all(
              color: on
                  ? c.accent
                  : state.hovered
                  ? c.lineHover
                  : c.line,
            ),
          ),
          child: Row(
            children: [
              ControlBox(
                on: on,
                state: state,
                shape: BoxShape.rectangle,
                child: on
                    ? EgIcon(
                        EgIcons.check,
                        size: EgIconSize.xs,
                        bold: true,
                        color: c.onAccent,
                      )
                    : null,
              ),
              const SizedBox(width: EgeonSpace.s2),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.small.copyWith(
                    color: on ? c.textPrimary : c.textSecondary,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/widgets.dart';

import '../../../../commons/utils/path_names.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/dashed_border.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/workspace_folder.dart';
import 'workspace_section.dart';

/// O bloco Projetos: uma linha por pasta. Sem pasta nenhuma, uma área grande
/// que abre o seletor.
class WorkspaceProjects extends StatelessWidget {
  const WorkspaceProjects({
    required this.folders,
    required this.known,
    required this.onAdd,
    required this.onRemove,
    super.key,
  });

  final List<String> folders;

  /// O que o core já disse de cada pasta, por caminho.
  final Map<String, WorkspaceFolder> known;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) => WorkspaceSection(
    title: 'Projetos',
    count: switch (folders.length) {
      0 => '',
      1 => '1 pasta',
      final n => '$n pastas',
    },
    action: folders.isEmpty
        ? null
        : Button(
            label: 'Adicionar pastas…',
            icon: EgIcons.plus,
            kind: ButtonKind.ghost,
            size: ButtonSize.sm,
            onPressed: onAdd,
          ),
    children: [
      for (final folder in folders)
        _FolderRow(
          key: ValueKey('folder-$folder'),
          folder: folder,
          info: known[folder],
          onRemove: () => onRemove(folder),
        ),
      if (folders.isEmpty) _Empty(onAdd: onAdd),
    ],
  );
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({
    required this.folder,
    required this.info,
    required this.onRemove,
    super.key,
  });

  final String folder;

  /// Nula enquanto o core não respondeu: a linha fica sem branch e sem conta,
  /// em vez de dizer "sem git" antes de saber.
  final WorkspaceFolder? info;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final info = this.info;
    return WorkspaceRow(
      children: [
        EgIcon(EgIcons.folder, color: c.textSecondary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                info?.name ?? lastPathComponent(folder),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: EgeonType.small.copyWith(
                  color: c.textPrimary,
                  fontWeight: FontWeight.w500,
                  decoration: TextDecoration.none,
                ),
              ),
              Text(
                folder,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: EgeonType.monoMeta.copyWith(
                  fontWeight: FontWeight.w400,
                  color: c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        if (info != null) ...[
          WorkspaceChip(
            info.exists ? info.branch ?? 'sem git' : 'pasta ausente',
            outlined: info.branch == null,
          ),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 70),
            child: Text(
              info.benches == 1 ? '1 bancada' : '${info.benches} bancadas',
              textAlign: TextAlign.end,
              style: workspaceHint(context),
            ),
          ),
          const SizedBox(width: 10),
        ],
        IconButton(
          key: ValueKey('remove-$folder'),
          icon: EgIcons.x,
          tooltip: 'Tirar do workspace',
          compact: true,
          onPressed: onRemove,
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        EgeonSpace.s3,
        EgeonSpace.s1,
        EgeonSpace.s3,
        EgeonSpace.s3,
      ),
      child: Pressable(
        onPressed: onAdd,
        semanticLabel: 'Adicionar pastas…',
        builder: (context, state) => DashedBorder(
          radius: 10,
          color: c.accent.withValues(
            alpha: state.hovered || state.focused ? 1 : 0.35,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: EgeonSpace.s4,
              vertical: 26,
            ),
            decoration: BoxDecoration(
              color: c.accent.withValues(alpha: state.hovered ? 0.06 : 0.03),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                EgIcon.scaled(EgIcons.folder, dimension: 26, color: c.accent),
                const SizedBox(height: EgeonSpace.s2),
                Text(
                  'Adicionar pastas…',
                  style: EgeonType.small.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w500,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: EgeonSpace.s1),
                Text(
                  'Dá para escolher várias de uma vez.',
                  style: workspaceHint(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

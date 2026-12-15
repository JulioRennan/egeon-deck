import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/editor_layout.dart';
import '../cubit/files_cubit.dart';

/// "cart.ts aberto à direita" no card do agente: um arquivo ativo do painel
/// ao lado foi editado ou lido por ele. Clicar leva o foco ao grupo dele.
class FilesCardBadge extends StatelessWidget {
  const FilesCardBadge({required this.nodeId, super.key});

  final String nodeId;

  @override
  Widget build(BuildContext context) {
    // O painel fechado já basta para não mostrar: o layout vem do
    // `workspaces` e o quadro, que diz quem mexeu, nem está assinado.
    final found = context.select((FilesCubit f) {
      final layout = f.layout;
      final board = f.state.board;
      if (!layout.side || board == null) return null;
      // O grupo com foco primeiro: é o que a pessoa olha.
      final order = [
        layout.focused,
        for (var i = 0; i < layout.groups.length; i++)
          if (i != layout.focused) i,
      ];
      for (final i in order) {
        // A prévia de um markdown conta como o arquivo dela (decisão 98).
        final path = switch (layout.groups[i].active) {
          final tab? => EditorTab.of(tab).filePath,
          null => null,
        };
        if (path != null && board.touchedBy(path, nodeId)) return (i, path);
      }
      return null;
    });
    if (found == null) return const SizedBox.shrink();
    final (group, path) = found;
    final c = context.eg;
    return Padding(
      padding: const EdgeInsets.only(right: EgeonSpace.s2),
      child: Pressable(
        key: ValueKey('card-file-$nodeId'),
        onPressed: () => context.read<FilesCubit>().focus(group),
        builder: (context, s) => Container(
          height: EgeonEditorSize.badge,
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
          decoration: BoxDecoration(
            color: s.hovered ? c.accent.withValues(alpha: 0.16) : c.accentSoft,
            borderRadius: BorderRadius.circular(EgeonRadius.sm),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              EgIcon(
                EgIcons.file,
                size: EgeonEditorSize.iconXs,
                color: c.accent,
              ),
              Text(
                '${path.split('/').last} aberto à direita',
                style: EgeonType.caption.copyWith(
                  color: c.accent,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

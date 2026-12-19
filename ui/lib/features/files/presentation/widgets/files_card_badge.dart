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

/// "cart.ts aberto à direita" no card do agente: a aba ativa do painel ao
/// lado foi aberta por ele (`openedBy`, decisões 98 e 100), ou é um arquivo
/// que ele editou ou leu. Clicar leva o foco ao grupo dela.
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
        final active = layout.groups[i].active;
        if (active == null) continue;
        // A aba que o agente abriu vem antes; senão, a prévia de um markdown
        // conta como o arquivo dela.
        switch (EditorTab.of(active)) {
          case WebTab(:final url) when f.openerOf(active) == nodeId:
            return (i, Uri.tryParse(url)?.authority ?? url, true);
          case final tab when f.openerOf(active) == nodeId:
            return (i, (tab.filePath ?? active).split('/').last, false);
          case final tab:
            final path = tab.filePath;
            if (path != null && board.touchedBy(path, nodeId)) {
              return (i, path.split('/').last, false);
            }
        }
      }
      return null;
    });
    if (found == null) return const SizedBox.shrink();
    final (group, name, web) = found;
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
                web ? EgIcons.globe : EgIcons.file,
                size: EgeonEditorSize.iconXs,
                color: c.accent,
              ),
              Text(
                '$name aberto à direita',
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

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

/// "cart.ts aberto à direita" no card do agente: uma aba da janela de prévia
/// que ele abriu (decisão 101), ou a aba ativa do editor ao lado aberta por
/// ele (`openedBy`, decisões 98 e 100) ou de um arquivo que ele editou ou
/// leu. Clicar mostra a aba na janela de prévia, ou leva o foco ao grupo.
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
      // A janela de prévia: a ativa primeiro, depois as outras abas dele.
      // Com ela à vista, é só ela; com o editor, ela vem depois dele.
      final window = layout.preview;
      Object? inWindow() {
        for (final tab in [?window.active, ...window.tabs]) {
          if (f.openerOf(tab) != nodeId) continue;
          return (tab, _name(tab), EditorTab.of(tab) is WebTab);
        }
        return null;
      }

      if (layout.showsPreview) return inWindow();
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
          case final tab when f.openerOf(active) == nodeId:
            return (i, _name(active), tab is WebTab);
          case final tab:
            final path = tab.filePath;
            if (path != null && board.touchedBy(path, nodeId)) {
              return (i, path.split('/').last, false);
            }
        }
      }
      return inWindow();
    });
    if (found is! (Object, String, bool)) return const SizedBox.shrink();
    final (where, name, web) = found;
    final c = context.eg;
    return Padding(
      padding: const EdgeInsets.only(right: EgeonSpace.s2),
      child: Pressable(
        key: ValueKey('card-file-$nodeId'),
        onPressed: () => switch (where) {
          final int group => context.read<FilesCubit>().focus(group),
          final String tab => context.read<FilesCubit>().showPreview(tab),
          _ => null,
        },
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

/// O nome da aba no selo: o endereço sem esquema na web, o arquivo no resto.
String _name(String tab) => switch (EditorTab.of(tab)) {
  WebTab(:final url) => Uri.tryParse(url)?.authority ?? url,
  final other => (other.filePath ?? tab).split('/').last,
};

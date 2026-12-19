import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/file_type_icon.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/editor_layout.dart';
import 'files_rows.dart';

/// Uma aba: ícone e nome; a ativa com fundo `graphite` e o risco de 2 em cima
/// na cor do agente que mexeu por último; o ponto quando não salvo; o ×.
class EditorTabChip extends StatelessWidget {
  const EditorTabChip({
    required this.path,
    required this.active,
    required this.unsaved,
    required this.agent,
    required this.onPressed,
    required this.onClose,
    super.key,
  });

  final String path;
  final bool active;
  final bool unsaved;
  final String? agent;
  final VoidCallback onPressed;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final agent = this.agent;
    return Pressable(
      onPressed: onPressed,
      semanticLabel: path,
      builder: (context, s) => Container(
        height: EgeonEditorSize.tabBar,
        padding: const EdgeInsets.only(left: EgeonSpace.s3, right: 6),
        decoration: BoxDecoration(
          color: active ? c.graphite : EgeonColors.clear,
          border: Border(
            right: BorderSide(color: c.lineSubtle),
            top: BorderSide(
              width: 2,
              color: active && agent != null
                  ? agentColor(c, agent)
                  : EgeonColors.clear,
            ),
          ),
        ),
        child: Row(
          spacing: EgeonSpace.s2,
          children: [
            switch (EditorTab.of(path)) {
              FileTab() => FileTypeIcon(path),
              PreviewTab() => EgIcon(
                EgIcons.eye,
                size: EgeonEditorSize.iconXs + 2,
                color: c.textSecondary,
              ),
              WebTab() => EgIcon(
                EgIcons.globe,
                size: EgeonEditorSize.iconXs + 2,
                color: c.textSecondary,
              ),
            },
            Text(
              EditorTab.of(path).title,
              style: EgeonType.small.copyWith(
                color: active || s.hovered ? c.textPrimary : c.textSecondary,
              ),
            ),
            SizedBox(
              width: EgeonEditorSize.tabClose,
              height: EgeonEditorSize.tabClose,
              child: unsaved && !s.hovered
                  ? Center(
                      child: Container(
                        key: const ValueKey('tab-unsaved'),
                        width: EgeonEditorSize.unsavedDot,
                        height: EgeonEditorSize.unsavedDot,
                        decoration: BoxDecoration(
                          color: c.textSecondary,
                          borderRadius: BorderRadius.circular(EgeonRadius.full),
                        ),
                      ),
                    )
                  : active || s.hovered
                  ? Pressable(
                      onPressed: onClose,
                      semanticLabel: 'Fechar',
                      builder: (context, x) => Container(
                        decoration: BoxDecoration(
                          color: x.hovered
                              ? EgeonColors.overlay8
                              : EgeonColors.clear,
                          borderRadius: BorderRadius.circular(EgeonRadius.xs),
                        ),
                        alignment: Alignment.center,
                        child: EgIcon(
                          EgIcons.x,
                          size: EgeonEditorSize.iconXs,
                          color: c.textSecondary,
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

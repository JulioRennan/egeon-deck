import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/files_board.dart';

/// A altura de toda linha da lateral dos arquivos.
const filesRowHeight = EgeonEditorSize.row;

/// ⌘-clique (Ctrl fora do macOS) abre no outro grupo.
bool get besidePressed => isPrimaryModifierPressed(HardwareKeyboard.instance);

/// ⌥ no clique de um `.md` ou `.html` abre o texto em vez da prévia
/// (decisão 98).
bool get textPressed => HardwareKeyboard.instance.isAltPressed;

/// A cor de um agente, a mesma do card e do chat.
Color agentColor(EgeonColors c, String node) => agentIdentity(node).color(c);

/// Uma linha clicável da lateral: 28 de altura, raio 6; marcada com o
/// `accentSoft`, hover com `overlay4`.
class FilesRow extends StatelessWidget {
  const FilesRow({
    required this.children,
    required this.onPressed,
    this.indent = EgeonSpace.s2,
    this.selected = false,
    this.semanticLabel,
    super.key,
  });

  final List<Widget> children;
  final VoidCallback? onPressed;
  final double indent;
  final bool selected;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      builder: (context, s) => Container(
        height: filesRowHeight,
        padding: EdgeInsets.only(left: indent, right: EgeonSpace.s2),
        decoration: BoxDecoration(
          color: selected
              ? c.accentSoft
              : s.hovered
              ? EgeonColors.overlay4
              : EgeonColors.clear,
          borderRadius: BorderRadius.circular(EgeonRadius.sm),
        ),
        child: Row(spacing: 6, children: children),
      ),
    );
  }
}

/// O nome que corta com reticências.
class RowName extends StatelessWidget {
  const RowName(this.text, {this.color, this.weight, super.key});

  final String text;
  final Color? color;
  final FontWeight? weight;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: EgeonType.small.copyWith(
        color: color ?? context.eg.textPrimary,
        fontWeight: weight,
      ),
    ),
  );
}

/// `+3 −1` em mono 11, verde e vermelho.
class AddedRemoved extends StatelessWidget {
  const AddedRemoved({required this.added, required this.removed, super.key});

  final int added;
  final int removed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        Text(
          '+$added',
          style: EgeonEditorType.tag.copyWith(color: c.diffAddFg),
        ),
        Text(
          '−$removed',
          style: EgeonEditorType.tag.copyWith(color: c.diffDelFg),
        ),
      ],
    );
  }
}

/// A letra do git à direita, numa coluna de 12.
class GitLetter extends StatelessWidget {
  const GitLetter(this.mark, {super.key});

  final GitMark? mark;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final mark = this.mark;
    return SizedBox(
      width: EgeonEditorSize.tag,
      child: mark == null
          ? null
          : Text(
              mark.letter,
              textAlign: TextAlign.right,
              style: EgeonEditorType.tag.copyWith(color: gitColor(c, mark)),
            ),
    );
  }
}

Color gitColor(EgeonColors c, GitMark mark) => switch (mark) {
  GitMark.modified => c.gitModified,
  GitMark.added => c.gitAdded,
  GitMark.deleted => c.gitDeleted,
  GitMark.renamed => c.gitRenamed,
  GitMark.conflict => c.gitConflict,
};

/// Os quadradinhos de 6 na cor de cada agente que mexeu no arquivo
/// (identidade é forma quadrada; ponto redondo é estado).
class AgentSquares extends StatelessWidget {
  const AgentSquares(this.nodes, {super.key});

  final List<String> nodes;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 3,
      children: [
        for (final n in nodes.take(4))
          Container(
            width: EgeonEditorSize.unsavedDot,
            height: EgeonEditorSize.unsavedDot,
            decoration: BoxDecoration(
              color: agentColor(c, n),
              borderRadius: BorderRadius.circular(EgeonSpace.s05),
            ),
          ),
      ],
    );
  }
}

/// O ícone de 14 de arquivo ou pasta, em `textSecondary`.
class RowIcon extends StatelessWidget {
  const RowIcon(this.icon, {this.color, super.key});

  final EgIconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => EgIcon(
    icon,
    size: EgeonSize.iconSm,
    color: color ?? context.eg.textSecondary,
  );
}

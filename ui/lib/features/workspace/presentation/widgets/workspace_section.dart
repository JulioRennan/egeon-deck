import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// Um bloco do formulário de workspace: o título com o apoio (ao lado ou
/// embaixo), a ação à direita e as linhas.
class WorkspaceSection extends StatelessWidget {
  const WorkspaceSection({
    required this.title,
    required this.children,
    this.count = '',
    this.hint,
    this.action,
    super.key,
  });

  final String title;

  /// O apoio ao lado do título.
  final String count;

  /// O apoio embaixo do título.
  final String? hint;
  final Widget? action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              EgeonSpace.s4,
              EgeonSpace.s3,
              EgeonSpace.s3,
              EgeonSpace.s2,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            title,
                            style: EgeonType.label.copyWith(
                              color: c.textPrimary,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.none,
                            ),
                          ),
                          const SizedBox(width: EgeonSpace.s2),
                          Text(count, style: workspaceHint(context)),
                        ],
                      ),
                      if (hint != null)
                        Text(hint!, style: workspaceHint(context)),
                    ],
                  ),
                ),
                ?action,
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

/// O texto de apoio do formulário.
TextStyle workspaceHint(BuildContext context) => EgeonType.caption.copyWith(
  letterSpacing: 0,
  color: context.eg.textMuted,
  decoration: TextDecoration.none,
);

/// Uma linha do bloco, com o fio em cima.
class WorkspaceRow extends StatelessWidget {
  const WorkspaceRow({required this.children, this.line = true, super.key});

  final List<Widget> children;
  final bool line;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 44),
    padding: const EdgeInsets.fromLTRB(
      EgeonSpace.s4,
      EgeonSpace.s2,
      EgeonSpace.s3,
      EgeonSpace.s2,
    ),
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(
          color: line ? context.eg.lineSubtle : EgeonColors.clear,
        ),
      ),
    ),
    child: Row(children: children),
  );
}

/// A pastilha em mono: a branch de uma pasta, o projeto de um multi-projeto.
/// Com [outlined], só o contorno ("sem git").
class WorkspaceChip extends StatelessWidget {
  const WorkspaceChip(this.text, {this.outlined = false, super.key});

  final String text;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      height: 20,
      constraints: const BoxConstraints(maxWidth: 180),
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: outlined ? null : c.steel,
        borderRadius: BorderRadius.circular(EgeonRadius.full),
        border: outlined ? Border.all(color: c.lineStrong) : null,
      ),
      child: Center(
        widthFactor: 1,
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: EgeonType.monoMeta.copyWith(
            fontSize: 11,
            color: outlined ? c.textMuted : c.textSecondary,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

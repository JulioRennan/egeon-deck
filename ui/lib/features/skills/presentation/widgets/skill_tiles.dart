import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/skill_entry.dart';

/// O rótulo de uma seção do painel, com a dica à direita.
class SkillSectionLabel extends StatelessWidget {
  const SkillSectionLabel(
    this.text, {
    this.trailing,
    this.trailingLead,
    this.lead,
    this.top = EgeonSpace.s3,
    super.key,
  });

  /// Um pedaço da dica em cor própria, depois do texto dela.
  final Widget? trailingLead;

  final String text;

  /// O respiro de cima: 8 na primeira seção da biblioteca, 14 nas da bancada.
  final double top;

  /// Um pedaço do rótulo em cor própria (o nome da bancada).
  final Widget? lead;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final hint = EgeonType.caption.copyWith(color: c.textSecondary);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        EgeonSpace.s3 - 2,
        top + EgeonSpace.s1,
        EgeonSpace.s3 - 2,
        EgeonSpace.s2,
      ),
      child: DefaultTextStyle(
        style: EgeonType.label.copyWith(
          color: c.textPrimary,
          fontWeight: FontWeight.w600,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(text),
            if (lead != null) ...[const SizedBox(width: EgeonSpace.s1), lead!],
            const SizedBox(width: EgeonSpace.s1 + 2),
            const Spacer(),
            if (trailing != null) Text(trailing!, style: hint),
            if (trailingLead != null) ...[
              const SizedBox(width: EgeonSpace.s1),
              DefaultTextStyle.merge(style: hint, child: trailingLead!),
            ],
          ],
        ),
      ),
    );
  }
}

/// O nome de uma skill: mono, 13.
class SkillName extends StatelessWidget {
  const SkillName(this.name, {this.dim = false, this.large = false, super.key});

  final String name;
  final bool dim;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: (large ? EgeonType.codeTitle : EgeonType.code).copyWith(
        color: dim ? c.textSecondary : c.textPrimary,
      ),
    );
  }
}

/// Uma linha do painel: nome em cima, o que mais disser embaixo, e o que vier
/// à direita. Com [onPressed], a mão e o realce de passar por cima.
class SkillTile extends StatelessWidget {
  const SkillTile({
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onPressed,
    this.selected = false,
    this.padding = defaultPadding,
    this.gap = EgeonSpace.s05,
    super.key,
  });

  /// 8 em cima e embaixo, 10 dos lados.
  static const defaultPadding = EdgeInsets.symmetric(
    horizontal: EgeonSpace.s3 - 2,
    vertical: EgeonSpace.s2,
  );

  /// A da biblioteca: 10 em volta, 6 à esquerda, antes do ⋮⋮.
  static const libraryPadding = EdgeInsets.fromLTRB(
    EgeonSpace.s1 + 2,
    EgeonSpace.s3 - 2,
    EgeonSpace.s3 - 2,
    EgeonSpace.s3 - 2,
  );

  final EdgeInsets padding;

  /// Entre o nome e a linha de baixo.
  final double gap;

  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    Widget body(PressState state) => DecoratedBox(
      decoration: BoxDecoration(
        color: selected || (state.hovered && onPressed != null)
            ? c.steel
            : EgeonColors.clear,
        borderRadius: BorderRadius.circular(EgeonRadius.sm),
      ),
      child: Padding(
        padding: padding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: EgeonSpace.s3 - 2),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  title,
                  if (subtitle != null) ...[
                    SizedBox(height: gap),
                    DefaultTextStyle(
                      style: EgeonType.caption.copyWith(
                        color: c.textSecondary,
                        fontWeight: FontWeight.w400,
                      ),
                      child: subtitle!,
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: EgeonSpace.s2),
              Align(child: trailing),
            ],
          ],
        ),
      ),
    );
    if (onPressed == null) return body(const PressState());
    return Pressable(
      onPressed: onPressed,
      builder: (context, state) => body(state),
    );
  }
}

/// O selo à direita do nome: global, nesta bancada, sem vínculo…
class SkillMark extends StatelessWidget {
  const SkillMark(
    this.text, {
    this.tone = SkillMarkTone.neutral,
    this.color,
    super.key,
  });

  final String text;

  /// A cor do tom aceso: a da bancada, quando ele fala dela.
  final Color? color;
  final SkillMarkTone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Text(
      text,
      style: EgeonType.caption.copyWith(
        fontWeight: FontWeight.w400,
        color: switch (tone) {
          SkillMarkTone.neutral => c.textSecondary,
          SkillMarkTone.accent => color ?? c.accent,
          SkillMarkTone.muted => c.textMuted,
        },
      ),
    );
  }
}

enum SkillMarkTone { neutral, accent, muted }

/// "Adicionar a …": um campo que abre a lista da biblioteca para escolher. Com
/// a cara de campo (fundo carbon, a borda do controle), não de botão.
class SkillAddField extends StatefulWidget {
  const SkillAddField({
    required this.label,
    required this.skills,
    required this.onPick,
    required this.emptyLabel,
    super.key,
  });

  final String label;
  final List<SkillEntry> skills;
  final ValueChanged<SkillEntry> onPick;

  /// A linha do menu quando não há o que adicionar.
  final String emptyLabel;

  @override
  State<SkillAddField> createState() => _SkillAddFieldState();
}

class _SkillAddFieldState extends State<SkillAddField> {
  void _open() {
    final box = context.findRenderObject();
    if (box is! RenderBox) return;
    showMenu(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      width: box.size.width,
      items: [
        if (widget.skills.isEmpty) MenuItem(widget.emptyLabel),
        for (final s in widget.skills)
          MenuItem(
            s.name,
            desc: s.description,
            onSelected: () => widget.onPick(s),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: _open,
      semanticLabel: widget.label,
      builder: (context, state) => Container(
        height: EgeonSize.row,
        padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s3 - 2),
        decoration: BoxDecoration(
          color: c.carbon,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
          border: Border.all(color: state.hovered ? c.lineHover : c.lineStrong),
        ),
        child: Row(
          spacing: EgeonSpace.s2,
          children: [
            EgIcon(EgIcons.plus, size: EgeonSize.iconSm, color: c.textMuted),
            Expanded(
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: EgeonType.small.copyWith(color: c.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Um link pequeno em acento ("Abrir biblioteca"): a mão e o sublinhado do
/// hover.
class SkillLink extends StatelessWidget {
  const SkillLink({required this.label, required this.onPressed, super.key});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: onPressed,
      builder: (context, press) => Text(
        label,
        style: EgeonType.caption.copyWith(
          color: c.accent,
          fontWeight: FontWeight.w400,
          decoration: press.hovered ? TextDecoration.underline : null,
          decorationColor: c.accent,
        ),
      ),
    );
  }
}

/// Os itens de uma lista de skills com um fio entre um e outro: sem ele, nome
/// e descrição de uma se confundem com os da seguinte.
List<Widget> skillsDivided(Iterable<Widget> tiles) => [
  for (final (i, tile) in tiles.indexed) ...[
    if (i > 0) const _SkillDivider(),
    tile,
  ],
];

class _SkillDivider extends StatelessWidget {
  const _SkillDivider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: EgeonSpace.s3 - 2,
      vertical: EgeonSpace.s05,
    ),
    child: SizedBox(height: 1, child: ColoredBox(color: context.eg.lineSubtle)),
  );
}

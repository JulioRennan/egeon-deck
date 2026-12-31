import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/dashed_ring.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/field.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_entry.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import 'bench_skills.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';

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

/// O título miúdo de um grupo de skills, em caixa alta.
class SkillGroupLabel extends StatelessWidget {
  const SkillGroupLabel(
    this.text, {
    this.padding = const EdgeInsets.fromLTRB(10, 8, 10, 2),
    super.key,
  });

  final String text;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Text(
      text.toUpperCase(),
      semanticsLabel: text,
      style: EgeonType.caption.copyWith(
        fontSize: 11,
        height: 16 / 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.66,
        color: EgeonColors.label,
        decoration: TextDecoration.none,
      ),
    ),
  );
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
    required this.board,
    required this.label,
    required this.skills,
    required this.onPick,
    required this.emptyLabel,
    super.key,
  });

  /// De onde sai o item de cada uma.
  final SkillsBoard board;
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
            tooltip: s.description,
            leading: SkillItemImage(
              skillFigure(widget.board, s.name).item,
              size: 24,
            ),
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
          letterSpacing: 0,
          decoration: press.hovered ? TextDecoration.underline : null,
          decorationColor: c.accent,
        ),
      ),
    );
  }
}

/// Os itens de uma lista de skills com um fio entre um e outro: sem ele, nome
/// e descrição de uma se confundem com os da seguinte.
List<Widget> skillsDivided(Iterable<Widget> tiles, {double? from}) => [
  for (final (i, tile) in tiles.indexed) ...[
    if (i > 0) _SkillDivider(from),
    tile,
  ],
];

class _SkillDivider extends StatelessWidget {
  const _SkillDivider(this.from);

  /// Onde o fio começa: com figura na linha, no começo do texto.
  final double? from;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      from ?? EgeonSpace.s3 - 2,
      3,
      EgeonSpace.s3 - 2,
      EgeonSpace.s1,
    ),
    child: const SizedBox(
      height: 1,
      child: ColoredBox(color: EgeonColors.overlay5),
    ),
  );
}

/// O ponto de uma mudança que o agente ainda não recebeu: azul, na próxima
/// mensagem; da cor de espera, quando o terminal reiniciar. Com [ring], o aro
/// que o descola do item.
class SkillWaitDot extends StatelessWidget {
  const SkillWaitDot(this.wait, {this.ring, super.key});

  final SkillWait wait;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final color = switch (wait) {
      SkillWait.message => context.eg.idSky,
      SkillWait.restart => EgeonColors.restart,
    };
    final ring = this.ring;
    return Container(
      width: ring == null ? EgeonSize.dot : 14,
      height: ring == null ? EgeonSize.dot : 14,
      padding: ring == null ? null : const EdgeInsets.all(2),
      decoration: BoxDecoration(shape: BoxShape.circle, color: ring ?? color),
      child: ring == null
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
    );
  }
}

/// O botão só de ícone das telas de skills: 28, raio 7, ícone de 15.
class SkillIconButton extends StatelessWidget {
  const SkillIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.removes = false,
    super.key,
  });

  final EgIconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// O × de tirar: ícone de 13, e o realce avisa.
  final bool removes;

  static const size = 28.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: tooltip,
        builder: (context, state) {
          final hot = state.hovered || state.pressed;
          return Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: !hot
                  ? null
                  : removes
                  ? EgeonColors.dangerText.withValues(alpha: 0.14)
                  : EgeonColors.overlay6,
              borderRadius: BorderRadius.circular(removes ? EgeonRadius.md : 7),
              border: state.focused
                  ? Border.all(color: c.accent, width: EgeonBorder.focus)
                  : null,
            ),
            child: EgIcon(
              icon,
              size: removes ? 13 : 15,
              color: !hot
                  ? c.textSecondary
                  : removes
                  ? EgeonColors.dangerText
                  : c.textPrimary,
            ),
          );
        },
      ),
    );
  }
}

/// O título de uma janela de skills: 20/28, sem o aperto do `title`.
TextStyle skillTitle(BuildContext context) => EgeonType.title.copyWith(
  letterSpacing: 0,
  color: context.eg.textPrimary,
  decoration: TextDecoration.none,
);

/// O diálogo de skills: `carbon`, raio 14, 24 de respiro e 20 entre as partes.
class SkillSheet extends StatelessWidget {
  const SkillSheet({
    required this.label,
    required this.width,
    required this.children,
    this.height,
    super.key,
  });

  final String label;
  final double width;
  final double? height;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: label,
      child: Container(
        width: width,
        height: height,
        padding: const EdgeInsets.all(EgeonSpace.s6),
        decoration: BoxDecoration(
          color: c.carbon,
          borderRadius: BorderRadius.circular(EgeonRadius.xl),
          border: Border.all(color: EgeonColors.overlay6),
          boxShadow: EgeonShadow.sheet,
        ),
        child: FieldSurface(
          color: c.graphite,
          flat: true,
          child: Column(
            mainAxisSize: height == null ? MainAxisSize.min : MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: EgeonSpace.s5,
            children: children,
          ),
        ),
      ),
    );
  }
}

/// O lugar vazio para mais uma skill: tracejado, com o +.
class SkillAddSlot extends StatelessWidget {
  const SkillAddSlot({required this.size, required this.hovered, super.key});

  final double size;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DashedRing(
            color: hovered
                ? c.accent.withValues(alpha: 0.5)
                : EgeonColors.overlay16,
            radius: SkillItem.radiusOf(size),
            width: EgeonBorder.state,
          ),
          Center(
            child: EgIcon(
              EgIcons.plus,
              size: EgeonSize.icon,
              color: hovered ? c.accent : EgeonColors.label,
            ),
          ),
        ],
      ),
    );
  }
}

/// Como as telas chamam as skills que não são da biblioteca do Egeon.
extension SkillSourceLabel on SkillSource {
  String get groupTitle => switch (this) {
    SkillSource.egeon => 'Suas',
    SkillSource.imported => 'Já instaladas no Claude',
    SkillSource.repo => 'Do projeto',
  };

  /// A de uma skill só.
  String get label => switch (this) {
    SkillSource.egeon => 'Do Egeon',
    SkillSource.imported => 'Instalada no Claude',
    SkillSource.repo => 'Do projeto',
  };

  /// De onde o agente as carrega.
  String groupHint(SkillsBoard board) {
    final from = switch (this) {
      SkillSource.egeon => const <String>{},
      SkillSource.repo => const {'.claude/skills'},
      SkillSource.imported => {
        for (final s in board.library)
          if (s.source == this && s.config != null) _tilde(s.config!),
      },
    };
    return from.isEmpty
        ? 'O agente carrega sozinho'
        : 'O agente carrega sozinho, de ${from.join(' e ')}';
  }
}

/// `/Users/x/.claude` vira `~/.claude`.
String _tilde(String path) =>
    path.replaceFirst(RegExp(r'^/(Users|home)/[^/]+(?=/)'), '~');

import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../touch_type.dart';

/// O menor alvo de toque.
const touchTarget = 44.0;

/// O chão de uma tela: o fundo, o texto padrão e as bordas seguras, com o
/// teclado empurrando o que está embaixo.
class Screen extends StatelessWidget {
  const Screen({
    required this.child,
    this.top = true,
    this.bottom = true,
    super.key,
  });

  final Widget child;

  /// Falso, o palco do topo passa por trás do relógio do sistema.
  final bool top;

  /// Falso, quem desenha embaixo cuida da borda segura.
  final bool bottom;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: c.obsidian,
        child: DefaultTextStyle(
          style: TouchType.body.copyWith(
            color: c.textPrimary,
            decoration: TextDecoration.none,
          ),
          child: Padding(
            padding: EdgeInsets.only(bottom: keyboard),
            child: SafeArea(
              top: top,
              bottom: bottom && keyboard == 0,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// O vão até a borda de baixo para um rodapé: a borda segura ou, com o teclado
/// aberto, só um respiro.
double footerInset(BuildContext context, {double less = 0}) {
  if (MediaQuery.viewInsetsOf(context).bottom > 0) return 8;
  final safe = MediaQuery.viewPaddingOf(context).bottom - less;
  return safe < 12 ? 12 : safe;
}

/// Um botão só de ícone, do tamanho do dedo.
class TouchIcon extends StatelessWidget {
  const TouchIcon(
    this.icon, {
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.color,
    this.size = 20,
    super.key,
  });

  final EgIconData icon;

  /// Para o leitor de tela.
  final String label;
  final VoidCallback? onPressed;
  final bool selected;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      semanticLabel: label,
      onPressed: onPressed,
      builder: (context, s) => Container(
        width: touchTarget,
        height: touchTarget,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(EgeonRadius.md),
          color: selected || s.pressed ? c.steelActive : EgeonColors.clear,
        ),
        child: EgIcon.scaled(
          icon,
          dimension: size,
          color:
              color ??
              (onPressed == null
                  ? c.textDisabled
                  : selected
                  ? c.textPrimary
                  : c.textSecondary),
        ),
      ),
    );
  }
}

/// O topo de uma aba: o título grande e as ações.
class TabHeader extends StatelessWidget {
  const TabHeader({
    required this.title,
    this.subtitle,
    this.actions = const [],
    super.key,
  });

  final String title;
  final Widget? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 7, 12, 12),
    child: Row(
      children: [
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: touchTarget),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TouchType.display,
                  ),
                ),
                ?subtitle,
              ],
            ),
          ),
        ),
        for (final (i, action) in actions.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          action,
        ],
      ],
    ),
  );
}

/// O topo de uma tela aberta por cima de outra: voltar, o título e as ações.
class ScreenBar extends StatelessWidget {
  const ScreenBar({
    this.title,
    this.name,
    this.subtitle,
    this.actions = const [],
    super.key,
  });

  final String? title;

  /// No lugar do título simples: com cor, com rosto.
  final Widget? name;
  final Widget? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 7, 8, 12),
    child: Row(
      children: [
        TouchIcon(
          EgIcons.chevronLeft,
          key: const ValueKey('back'),
          label: 'Voltar',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: DefaultTextStyle.merge(
                  style: TouchType.bar,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  child: name ?? Text(title ?? ''),
                ),
              ),
              if (subtitle case final subtitle?)
                DefaultTextStyle.merge(
                  style: TouchType.small.copyWith(
                    color: context.eg.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  child: subtitle,
                ),
            ],
          ),
        ),
        if (actions.isNotEmpty) const SizedBox(width: 4),
        ...actions,
      ],
    ),
  );
}

/// Um nome na cor de quem o tem, no meio de um texto.
TextSpan named(String name, Color color) => TextSpan(
  text: name,
  style: TextStyle(color: color, fontWeight: FontWeight.w600),
);

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../theme/egeon_colors.dart';
import '../../../theme/egeon_tokens.dart';
import '../../../theme/egeon_type.dart';
import 'eg_icon.dart';
import 'identity.dart';
import 'kbd.dart';
import 'layer.dart';
import '../path_text.dart';
import 'popover.dart';
import 'pressable.dart';
import 'tooltip.dart';

/// Uma linha do menu: [MenuItem], [MenuSeparator] ou [MenuHeader].
sealed class MenuElement {
  const MenuElement();
}

class MenuItem extends MenuElement {
  const MenuItem(
    this.label, {
    this.onSelected,
    this.icon,
    this.leading,
    this.shortcut,
    this.desc,
    this.checked,
    this.submenu = false,
    this.identity,
    this.danger = false,
    this.caption,
    this.trailing,
    this.tooltip,
    this.about,
    this.selected = false,
  });

  final String label;

  /// O que o item é, logo depois do nome (a função de um agente).
  final String? about;

  /// O escolhido, dito pelo fundo e não por um check.
  final bool selected;

  /// O que a linha faz, quando é longo demais para o [desc] da direita: vira a
  /// dica da linha.
  final String? tooltip;

  /// Nulo desabilita a linha.
  final VoidCallback? onSelected;
  final EgIconData? icon;

  /// Marca à esquerda no lugar do ícone (a bolinha de cor da bancada…).
  final Widget? leading;

  /// À direita, em chip (ex.: `⌘N`).
  final String? shortcut;

  /// Texto de apoio à direita do rótulo, em `textMuted`.
  final String? desc;

  /// Não nulo reserva a coluna de check (14) do menu inteiro; `true` marca.
  final bool? checked;

  /// Abre outro menu: chevron à direita.
  final bool submenu;

  /// Escreve o rótulo na cor da identidade (agente, bancada).
  final Identity? identity;

  /// Ação destrutiva: texto `danger`, hover `dangerSoft`.
  final bool danger;

  /// O que o rótulo é, em cima dele ("Endereço"). Com ela a linha tem duas
  /// alturas e o rótulo sai em mono: é um dado, não o nome de uma ação. Sem
  /// espaço, perde o começo, e não o fim: é um caminho.
  final String? caption;

  /// Ícone à direita que diz o que o clique faz com o dado (copiar).
  final EgIconData? trailing;
}

class MenuSeparator extends MenuElement {
  const MenuSeparator();
}

/// Título de grupo: `caption` em `textMuted`.
class MenuHeader extends MenuElement {
  const MenuHeader(this.title);

  final String title;
}

/// O menu sólido de um item das telas novas, no lugar do de vidro: abre
/// encostado na âncora.
enum MenuLook {
  /// Das linhas de um painel.
  row(10),

  /// Das janelas, um tom acima delas.
  raised(EgeonRadius.lg),

  /// Do chat: o cartão sólido, solto da âncora.
  card(EgeonRadius.lg, gap: 6);

  const MenuLook(this.radius, {this.gap = 0});

  final double radius;

  /// O vão até a âncora.
  final double gap;

  PopoverSurface surface(EgeonColors c) => switch (this) {
    row => PopoverSurface(
      color: c.carbon,
      border: EgeonColors.overlay10,
      shadow: EgeonShadow.menu,
    ),
    raised => PopoverSurface(
      color: c.steel,
      border: EgeonColors.overlay12,
      shadow: EgeonShadow.menu,
    ),
    card => PopoverSurface(
      color: c.carbon,
      border: c.lineStrong,
      shadow: EgeonShadow.menu,
    ),
  };

  Color hover(EgeonColors c) => switch (this) {
    row || card => c.steel,
    raised => EgeonColors.overlay6,
  };
}

/// Abre um menu ancorado em [anchor] (ver [showPopover]). Escolher uma linha
/// fecha o menu e chama `onSelected`; setas movem o foco entre as linhas.
Layer showMenu(
  BuildContext context, {
  required Rect anchor,
  required List<MenuElement> items,
  PopoverPlacement placement = PopoverPlacement.bottomStart,
  double width = 224,
  VoidCallback? onClosed,
  MenuLook? look,
}) {
  return showPopover(
    context,
    anchor: anchor,
    placement: placement,
    padding: const EdgeInsets.all(6),
    width: width,
    onClosed: onClosed,
    gap: look?.gap ?? 6,
    radius: look?.radius ?? EgeonRadius.lg,
    surface: look?.surface(context.eg),
    builder: (context, close) =>
        Menu(items: items, onSelected: close, look: look),
  );
}

/// A lista do menu: linhas de 32, separador de 1px, atalho à direita.
class Menu extends StatelessWidget {
  const Menu({required this.items, this.onSelected, this.look, super.key});

  final MenuLook? look;

  final List<MenuElement> items;

  /// Chamado ao escolher uma linha (o menu aberto por [showMenu] fecha aqui).
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) {
    final scope = FocusScope.of(context);
    final hasCheck = items.any((i) => i is MenuItem && i.checked != null);
    var first = true;
    final children = <Widget>[];
    for (final item in items) {
      switch (item) {
        case MenuSeparator():
          children.add(
            look == null
                ? const _Separator()
                : Container(
                    height: EgeonBorder.hairline,
                    margin: const EdgeInsets.symmetric(vertical: EgeonSpace.s1),
                    color: EgeonColors.overlay6,
                  ),
          );
        case MenuHeader(:final title):
          children.add(_Header(title));
        case MenuItem():
          children.add(
            _Row(
              item: item,
              hasCheck: hasCheck,
              autofocus: first && item.onSelected != null,
              onSelected: onSelected,
              look: look,
            ),
          );
          if (item.onSelected != null) first = false;
      }
    }
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
        SingleActivator(LogicalKeyboardKey.arrowUp): PreviousFocusIntent(),
      },
      child: Actions(
        actions: {
          NextFocusIntent: CallbackAction<NextFocusIntent>(
            onInvoke: (_) => scope.nextFocus(),
          ),
          PreviousFocusIntent: CallbackAction<PreviousFocusIntent>(
            onInvoke: (_) => scope.previousFocus(),
          ),
        },
        // Menu mais alto que a janela (o ☰ fora do macOS numa janela baixa)
        // rola em vez de cortar os últimos itens.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: look == MenuLook.row ? 1 : 0,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _Separator extends StatelessWidget {
  const _Separator();

  /// O fio vai de borda a borda do menu (margem de 6 em cima e embaixo, e -6
  /// dos lados, que anula o respiro do menu): é pintado para fora da caixa.
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 12 + EgeonBorder.hairline,
    width: double.infinity,
    child: CustomPaint(painter: _LinePainter(context.eg.line)),
  );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(-6, 6, size.width + 12, EgeonBorder.hairline),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.color != color;
}

class _Header extends StatelessWidget {
  const _Header(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      EgeonSpace.s2,
      6,
      EgeonSpace.s2,
      EgeonSpace.s1,
    ),
    child: Text(
      title,
      style: EgeonType.caption.copyWith(
        letterSpacing: 0,
        color: context.eg.textMuted,
        decoration: TextDecoration.none,
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.item,
    required this.hasCheck,
    required this.autofocus,
    required this.onSelected,
    this.look,
  });

  final MenuLook? look;
  final MenuItem item;
  final bool hasCheck;
  final bool autofocus;
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final action = item.onSelected;
    final row = Pressable(
      autofocus: autofocus,
      showsFocus: true,
      semanticLabel: item.label,
      onPressed: action == null
          ? null
          : () {
              onSelected?.call();
              action();
            },
      builder: (context, s) {
        final active = s.hovered || s.focused;
        final background = s.pressed || active
            ? look?.hover(c) ?? (item.danger ? c.dangerSoft : c.steelActive)
            : item.selected
            ? c.accentSoft
            : EgeonColors.clear;
        final foreground = !s.enabled
            ? c.textDisabled
            : item.danger
            ? (look == null ? c.danger : EgeonColors.dangerText)
            : c.textPrimary;
        final style = EgeonType.small.copyWith(
          color: foreground,
          decoration: TextDecoration.none,
        );
        return DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(
              look == null ? EgeonRadius.sm : 7,
            ),
          ),
          child: SizedBox(
            // No menu sólido o rótulo comprido quebra a linha.
            height: item.caption != null
                ? EgeonSize.rowTall
                : look == null
                ? EgeonSize.row
                : null,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 10,
                vertical: look == null ? 0 : 7,
              ),
              child: Row(
                children: [
                  if (hasCheck) ...[
                    SizedBox(
                      width: 16,
                      child: item.checked == true
                          ? EgIcon(
                              EgIcons.check,
                              size: EgeonSize.iconSm,
                              color: s.enabled ? c.accent : c.textDisabled,
                            )
                          : null,
                    ),
                    const SizedBox(width: 10),
                  ],
                  if (item.leading != null) ...[
                    item.leading!,
                    const SizedBox(width: 10),
                  ] else if (item.icon != null) ...[
                    EgIcon(
                      item.icon!,
                      color: !s.enabled
                          ? c.textDisabled
                          : item.danger
                          ? c.danger
                          : active
                          ? c.textSecondary
                          : c.textMuted,
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: switch (item.caption) {
                      final caption? => Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            caption,
                            style: EgeonType.caption.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w400,
                              letterSpacing: 0,
                              color: c.textMuted,
                              decoration: TextDecoration.none,
                            ),
                          ),
                          PathText(
                            item.label,
                            style: EgeonType.monoMeta.copyWith(
                              color: foreground,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                      null => _withAbout(
                        c,
                        Text(
                          item.label,
                          style: item.identity == null
                              ? style
                              : style.copyWith(
                                  color: s.enabled
                                      ? identityColor(c, item.identity)
                                      : c.textDisabled,
                                  fontWeight: FontWeight.w600,
                                ),
                          maxLines: look == null ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    },
                  ),
                  if (item.trailing != null) ...[
                    const SizedBox(width: 10),
                    EgIcon(
                      item.trailing!,
                      size: EgeonSize.iconSm,
                      color: active ? c.textSecondary : c.textMuted,
                    ),
                  ],
                  if (item.desc != null) ...[
                    const SizedBox(width: EgeonSpace.s3),
                    Text(
                      item.desc!,
                      style: EgeonType.caption.copyWith(
                        fontWeight: FontWeight.w400,
                        letterSpacing: 0,
                        color: c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                  if (item.shortcut != null) ...[
                    const SizedBox(width: EgeonSpace.s4),
                    Kbd(item.shortcut!),
                  ],
                  if (item.submenu) ...[
                    const SizedBox(width: EgeonSpace.s2),
                    EgIcon(
                      EgIcons.chevronRight,
                      size: EgeonSize.iconSm,
                      color: c.textSecondary,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
    final tip = item.tooltip;
    return tip == null ? row : Tooltip(message: tip, child: row);
  }

  Widget _withAbout(EgeonColors c, Widget label) => switch (item.about) {
    null || '' => label,
    final about => Row(
      spacing: EgeonSpace.s2,
      children: [
        // O nome inteiro primeiro; o que falta de espaço corta a função.
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 140),
          child: label,
        ),
        Expanded(
          child: Text(
            about,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.caption.copyWith(
              fontWeight: FontWeight.w400,
              letterSpacing: 0,
              color: c.textSecondary,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ],
    ),
  };
}

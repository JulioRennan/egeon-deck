import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../theme/egeon_colors.dart';
import '../../theme/egeon_tokens.dart';
import '../../theme/egeon_type.dart';
import 'eg/editable.dart';
import 'eg/eg_icon.dart';
import 'eg/motion.dart';
import 'eg/pressable.dart';
import 'eg/status.dart';
import 'eg/status_dot.dart';
import 'eg/tooltip.dart';

/// As peças do cabeçalho das barras ao lado do trilho (a de bancadas e a de
/// skills): a mesma linha, com as abas que deslizam, os botões de 30 e a
/// busca no lugar das abas.
class SideHeaderBar extends StatelessWidget {
  const SideHeaderBar({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: context.eg.lineSubtle)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        EgeonSpace.s2,
        EgeonSpace.s2,
        10,
        EgeonSpace.s2,
      ),
      child: Row(children: children),
    ),
  );
}

/// O ícone de recolher a barra, igual nas duas.
const sideCollapseIcon = EgIcons.sidebar;

/// Um botão do cabeçalho de uma barra lateral (`.sb-ib`): 30, raio 8, ícone de 16 em `textSecondary`;
/// no hover `overlay6` e `textPrimary`; ligado, `accentSoft` e `accent`.
class SideHeaderButton extends StatelessWidget {
  const SideHeaderButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    this.badge,
  });

  final EgIconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: tooltip,
        builder: (context, s) {
          final hot = s.hovered || s.pressed;
          final background = selected
              ? c.accentSoft
              : hot
              ? EgeonColors.overlay6
              : EgeonColors.clear;
          final foreground = selected
              ? c.accent
              : hot
              ? c.textPrimary
              : c.textSecondary;
          return SizedBox(
            width: 30,
            height: 30,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: BorderRadius.circular(EgeonRadius.md),
                      border: Border.all(
                        color: s.focused ? c.accent : EgeonColors.clear,
                        width: EgeonBorder.focus,
                      ),
                    ),
                    child: Center(
                      child: EgIcon(
                        icon,
                        size: EgIconSize.lg,
                        color: foreground,
                      ),
                    ),
                  ),
                ),
                if (badge != null)
                  Positioned(
                    right: 2,
                    top: 2,
                    child: IgnorePointer(child: badge!),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// As abas de uma barra lateral (`.tab`): [width] cada, texto 13 w500 em
/// `textSecondary` (hover `textPrimary`, ligada `accent`), a contagem em mono
/// 11, e embaixo o sublinhado de 64 × 2 que desliza de uma para a outra.
class SideTabs extends StatelessWidget {
  const SideTabs({
    required this.tabs,
    required this.selected,
    required this.onSelect,
    required this.semanticLabel,
    this.width = 92,
    super.key,
  });

  final List<SideTab> tabs;
  final int selected;
  final ValueChanged<int> onSelect;
  final String semanticLabel;
  final double width;

  /// A altura da linha das abas e dos botões.
  static const height = 36.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      container: true,
      label: semanticLabel,
      child: Align(
        alignment: Alignment.centerLeft,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: width * tabs.length,
            height: height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Sobre o fio de baixo do cabeçalho (8 de respiro + 1 de fio).
                AnimatedPositioned(
                  key: const ValueKey('tab-indicator'),
                  duration: egDuration(context, EgeonMotion.base),
                  curve: EgeonMotion.easeStandard,
                  left: (width - 64) / 2 + selected * width,
                  top: height + 7,
                  width: 64,
                  height: 2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final (i, t) in tabs.indexed)
                      _Tab(
                        key: t.key,
                        label: t.label,
                        count: t.count,
                        width: width,
                        selected: i == selected,
                        attention: t.attention,
                        onPressed: () => onSelect(i),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Uma aba: o rótulo, a contagem e, com [attention], o ponto laranja.
class SideTab {
  const SideTab({
    required this.label,
    required this.count,
    this.attention = false,
    this.key,
  });

  final String label;
  final int count;
  final bool attention;
  final Key? key;
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.count,
    required this.selected,
    required this.onPressed,
    required this.width,
    this.attention = false,
    super.key,
  });

  final String label;
  final int count;
  final bool selected;
  final bool attention;
  final VoidCallback onPressed;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      selected: selected,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: label,
        builder: (context, s) {
          final color = selected
              ? c.accent
              : s.hovered
              ? c.textPrimary
              : c.textSecondary;
          return SizedBox(
            width: width,
            height: SideTabs.height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: EgeonType.small.copyWith(
                            fontWeight: FontWeight.w500,
                            color: color,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '$count',
                          style: EgeonType.monoMeta.copyWith(
                            fontSize: 11,
                            color: c.textMuted,
                            fontWeight: FontWeight.w400,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (attention)
                  // O aviso é só para o leitor de tela: o `label` do
                  // StatusDot vira texto ao lado do ponto, por cima das abas.
                  Positioned(
                    top: 7,
                    right: 8,
                    child: Semantics(
                      label: 'Alguma precisa de você',
                      child: const StatusDot(
                        Status.attention,
                        size: StatusDotSize.sm,
                        animated: true,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// O campo de busca no lugar das abas de uma barra lateral (`.sq`): 32, raio
/// 8, fundo `overlay4`, lupa à esquerda e ✕ à direita; o foco ganha borda
/// `accent`.
class SideSearchField extends StatefulWidget {
  const SideSearchField({
    required this.query,
    required this.placeholder,
    required this.onQuery,
    required this.onClose,
    this.focus,
    super.key,
  });

  final TextEditingController query;

  /// O texto apagado do campo vazio, e o rótulo do leitor de tela.
  final String placeholder;
  final ValueChanged<String> onQuery;
  final VoidCallback onClose;
  final FocusNode? focus;

  @override
  State<SideSearchField> createState() => _SideSearchFieldState();
}

class _SideSearchFieldState extends State<SideSearchField> {
  FocusNode? _own;
  bool _hovered = false;

  FocusNode get _focus => widget.focus ?? (_own ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_refresh);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_refresh);
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.small.copyWith(
      color: c.textPrimary,
      decoration: TextDecoration.none,
    );
    return Semantics(
      label: widget.placeholder,
      textField: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.text,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: SizedBox(
          height: 32,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _hovered ? EgeonColors.overlay6 : EgeonColors.overlay4,
              borderRadius: BorderRadius.circular(EgeonRadius.md),
              border: Border.all(
                color: _focus.hasFocus ? c.accent : EgeonColors.clear,
              ),
            ),
            child: Row(
              children: [
                const SizedBox(width: 10),
                EgIcon(EgIcons.search, color: c.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  // Esc fecha só a busca: o evento não sobe até a gaveta.
                  child: Focus(
                    canRequestFocus: false,
                    onKeyEvent: (_, event) {
                      if (event is KeyDownEvent &&
                          event.logicalKey == LogicalKeyboardKey.escape) {
                        widget.onClose();
                        return KeyEventResult.handled;
                      }
                      return KeyEventResult.ignored;
                    },
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        ListenableBuilder(
                          listenable: widget.query,
                          builder: (context, _) => widget.query.text.isEmpty
                              ? IgnorePointer(
                                  child: Text(
                                    widget.placeholder,
                                    maxLines: 1,
                                    overflow: TextOverflow.clip,
                                    style: style.copyWith(color: c.textMuted),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        Editable(
                          controller: widget.query,
                          focusNode: _focus,
                          style: style,
                          cursorColor: c.accent,
                          selectionColor: c.accentSoft,
                          onChanged: widget.onQuery,
                        ),
                      ],
                    ),
                  ),
                ),
                Tooltip(
                  message: 'Fechar a busca',
                  shortcut: 'Esc',
                  child: Pressable(
                    onPressed: widget.onClose,
                    semanticLabel: 'Fechar a busca',
                    builder: (context, s) => SizedBox(
                      width: 28,
                      height: 28,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: s.hovered || s.pressed
                              ? EgeonColors.overlay6
                              : EgeonColors.clear,
                          borderRadius: BorderRadius.circular(EgeonRadius.sm),
                        ),
                        child: Center(
                          child: EgIcon(
                            EgIcons.x,
                            size: EgIconSize.sm,
                            color: s.hovered || s.pressed
                                ? c.textPrimary
                                : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

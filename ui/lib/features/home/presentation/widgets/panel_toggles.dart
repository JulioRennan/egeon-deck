import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/motion.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/eg/view_switch.dart' show viewCanvasIcon;
import '../../../../core/domain/entities/bench_panels.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// Os ícones dos painéis da bancada (decisão 102): o clique troca para o
/// painel (o fechado abre sozinho; o aberto fecha, sem fechar o último);
/// ⌥-clique deixa só ele. Pôr ao lado é arrastar o ícone para a bancada, que
/// abre o painel no lugar marcado. Com o chat
/// fechado e um agente esperando você, o ícone dele ganha o ponto laranja.
class PanelToggles extends StatelessWidget {
  const PanelToggles({
    required this.panels,
    required this.onToggle,
    this.attention = false,
    this.onDragStart,
    this.onDragEnd,
    this.size = 28,
    this.shortcuts = true,
    super.key,
  });

  final BenchPanels panels;

  /// O painel clicado; [solo] quando com ⌥.
  final void Function(PanelKind panel, {required bool solo}) onToggle;

  /// Um agente espera você: o ponto no chat fechado.
  final bool attention;

  /// O ícone começou a ser arrastado; nulo, não arrasta.
  final ValueChanged<PanelKind>? onDragStart;
  final VoidCallback? onDragEnd;

  /// 28 no cabeçalho, 24 na barra de uma divisão.
  final double size;

  /// Os atalhos ⌥⌘1/2/3 na dica valem só para a bancada em foco.
  final bool shortcuts;

  static EgIconData iconOf(PanelKind panel) => switch (panel) {
    PanelKind.canvas => viewCanvasIcon,
    PanelKind.chat => EgIcons.message,
    PanelKind.files => EgIcons.files,
  };

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 2,
    children: [
      for (final (i, panel) in PanelKind.values.indexed)
        _Toggle(
          key: ValueKey('panel-toggle-${panel.wire}'),
          panel: panel,
          on: panels.isOpen(panel),
          size: size,
          shortcut: shortcuts
              ? appShortcutLabel('${i + 1}', alt: true, macOnly: true)
              : null,
          dot: attention && panel == PanelKind.chat && !panels.isOpen(panel),
          onPressed: () =>
              onToggle(panel, solo: HardwareKeyboard.instance.isAltPressed),
          onDragStart: onDragStart == null ? null : () => onDragStart!(panel),
          onDragEnd: onDragEnd,
        ),
    ],
  );
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.panel,
    required this.on,
    required this.size,
    required this.shortcut,
    required this.dot,
    required this.onPressed,
    required this.onDragStart,
    required this.onDragEnd,
    super.key,
  });

  final PanelKind panel;
  final bool on;
  final double size;
  final String? shortcut;
  final bool dot;
  final VoidCallback onPressed;
  final VoidCallback? onDragStart;
  final VoidCallback? onDragEnd;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    Widget face({required bool hovered, bool source = false}) =>
        AnimatedContainer(
          duration: egDuration(context, EgeonMotion.fast),
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on || source
                ? c.accentSoft
                : hovered
                ? EgeonColors.overlay6
                : EgeonColors.clear,
            borderRadius: BorderRadius.circular(EgeonRadius.sm),
            border: source ? Border.all(color: c.accent) : null,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              EgIcon(
                PanelToggles.iconOf(panel),
                color: on || source
                    ? c.accent
                    : hovered
                    ? c.textPrimary
                    : c.textSecondary,
              ),
              if (dot)
                Positioned(
                  right: -5,
                  top: -5,
                  child: Container(
                    key: const ValueKey('panel-attention'),
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: c.attention,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.obsidian, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        );
    final button = Tooltip(
      message: on ? 'Fechar ${panel.label.toLowerCase()}' : panel.label,
      shortcut: shortcut,
      child: Semantics(
        toggled: on,
        child: Pressable(
          onPressed: onPressed,
          semanticLabel: panel.label,
          builder: (context, s) => face(hovered: s.hovered || s.pressed),
        ),
      ),
    );
    if (onDragStart == null) return button;
    return Draggable<PanelKind>(
      data: panel,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      onDragStarted: onDragStart,
      onDragEnd: (_) => onDragEnd?.call(),
      feedback: _DragCard(panel),
      childWhenDragging: face(hovered: false, source: true),
      child: button,
    );
  }
}

/// O cartão com o nome do painel que segue o cursor no arrasto.
class _DragCard extends StatelessWidget {
  const _DragCard(this.panel);

  final PanelKind panel;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Transform.translate(
      offset: const Offset(10, 10),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: EgeonSpace.s3,
          vertical: EgeonSpace.s2,
        ),
        decoration: BoxDecoration(
          color: c.carbon,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
          border: Border.all(color: c.lineStrong),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: EgeonSpace.s2,
          children: [
            EgIcon(PanelToggles.iconOf(panel), color: c.textPrimary),
            Text(
              panel.label,
              style: EgeonType.label.copyWith(color: c.textPrimary),
            ),
          ],
        ),
      ),
    );
  }
}

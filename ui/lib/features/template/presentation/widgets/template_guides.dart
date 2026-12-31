import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/dashed_border.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

TextStyle _small(Color color) =>
    EgeonType.small.copyWith(color: color, decoration: TextDecoration.none);

/// O que é este modo, sob a faixa de cima.
class TemplateHint extends StatelessWidget {
  const TemplateHint({required this.saved, super.key});

  /// Edita um template que já existe.
  final bool saved;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return IgnorePointer(
      child: Align(
        alignment: Alignment.topLeft,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.carbon.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(EgeonRadius.md),
            border: Border.all(color: c.line),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                EgIcon(EgIcons.info, size: EgIconSize.sm, color: c.textMuted),
                const SizedBox(width: EgeonSpace.s2),
                Flexible(
                  child: Text(
                    saved
                        ? 'Modo template: nada roda, e as bancadas já criadas '
                              'com ele não mudam. Agente ligado a terminal lê '
                              'e manda comando nele.'
                        : 'Modo template: nada aqui roda, é só a configuração '
                              'da bancada',
                    style: _small(c.textMuted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// O template sem nó nenhum.
class TemplateEmpty extends StatelessWidget {
  const TemplateEmpty({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return IgnorePointer(
      child: Center(
        child: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DashedBorder(
                color: c.lineHover,
                radius: EgeonRadius.xl,
                child: SizedBox.square(
                  dimension: 56,
                  child: Center(
                    child: EgIcon(
                      EgIcons.plus,
                      size: EgIconSize.lg,
                      color: c.textMuted,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: EgeonSpace.s3),
              Text(
                'Template vazio',
                style: EgeonType.label.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: EgeonSpace.s1),
              Text(
                'Arraste componentes da barra para trazer agentes, ou use a '
                'barra de baixo para pôr um terminal (servidor de dev, '
                'shell). Para ligar dois cards, puxe a bolinha de um até o '
                'outro.',
                textAlign: TextAlign.center,
                style: _small(c.textSecondary).copyWith(height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A barra de baixo: o que se põe no template sem componente.
class TemplateTools extends StatelessWidget {
  const TemplateTools({required this.onShell, this.active = false, super.key});

  final VoidCallback onShell;

  /// Os campos de um terminal estão abertos.
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return GlassSurface(
      padding: const EdgeInsets.all(6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Pressable(
            key: const ValueKey('template-add-shell'),
            onPressed: onShell,
            semanticLabel: 'Pôr um terminal comum',
            builder: (context, state) => Container(
              height: EgeonSize.controlMd,
              padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s3),
              decoration: BoxDecoration(
                color: active
                    ? c.accentSoft
                    : state.hovered
                    ? EgeonColors.overlay6
                    : null,
                borderRadius: BorderRadius.circular(EgeonRadius.md),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: EgeonSpace.s2,
                children: [
                  EgIcon(
                    EgIcons.terminal,
                    size: EgIconSize.sm,
                    color: active ? c.accent : c.textPrimary,
                  ),
                  Text(
                    'Terminal',
                    style: _small(active ? c.accent : c.textPrimary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: EgeonSpace.s1),
          const SizedBox(
            width: 1,
            height: 20,
            child: ColoredBox(color: EgeonColors.overlay8),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              'ou arraste um componente da barra',
              style: _small(c.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// O que soltar a ligação faz, junto do ponteiro. A ligação nasce nos dois
/// sentidos, como no canvas da bancada.
class LinkDropTag extends StatelessWidget {
  const LinkDropTag({
    required this.from,
    required this.to,
    required this.at,
    super.key,
  });

  final String from;
  final String to;
  final Offset at;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Positioned(
      left: at.dx + EgeonSpace.s4,
      top: at.dy + EgeonSpace.s4,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.steel,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
            border: Border.all(color: c.accent.withValues(alpha: 0.4)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text.rich(
              TextSpan(
                text: 'Soltar liga ',
                children: [
                  TextSpan(
                    text: '$from ↔ $to',
                    style: const TextStyle(fontFamily: EgeonType.mono),
                  ),
                ],
              ),
              maxLines: 1,
              style: _small(c.accent),
            ),
          ),
        ),
      ),
    );
  }
}

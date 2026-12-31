import 'package:flutter/widgets.dart';

import '../../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../../commons/widgets/eg/layer.dart';
import '../../../../../commons/widgets/eg/menu.dart';
import '../../../../../commons/widgets/eg/pressable.dart';
import '../../../../../commons/widgets/eg/status.dart';
import '../../../../../commons/widgets/eg/status_dot.dart';
import '../../../../../commons/widgets/eg/tooltip.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';
import '../../domain/entities/card_activity.dart';

/// O estado do DS para o que o core diz que o terminal está fazendo. Nome de
/// estado que este app não conhece vale pela regra de atenção, que é do core.
Status cardStatus(CardActivity activity) => switch (activity.state) {
  'starting' || 'working' => Status.running,
  'waiting' => Status.success,
  'asking' => Status.attention,
  'background' => Status.background,
  'awaiting' => Status.waiting,
  'retrying' => Status.retrying,
  'failed' => Status.danger,
  'dead' => Status.dead,
  _ => activity.needsAttention ? Status.attention : Status.idle,
};

/// A cor do estado na etiqueta e na bolinha do avatar.
Color cardStatusColor(EgeonColors c, Status status) => switch (status) {
  Status.attention => c.attention,
  Status.running || Status.retrying => c.running,
  Status.success => c.success,
  Status.background || Status.waiting => c.waiting,
  Status.danger => c.danger,
  Status.ready => c.textSecondary,
  Status.idle => c.textDisabled,
  Status.dead => c.lineStrong,
};

/// Só o ponto de estado, para mostrar o terminal fora do card (os cabeçalhos
/// dos painéis). A dica diz o texto que o core mandou; sem ele, o nome do
/// estado.
class CardStateDot extends StatelessWidget {
  const CardStateDot({required this.activity, super.key});

  final CardActivity activity;

  @override
  Widget build(BuildContext context) {
    final status = cardStatus(activity);
    return Tooltip(
      message: [
        activity.label ?? status.label,
        if (activity.pending > 0) '${activity.pending} na fila',
      ].join('  ·  '),
      child: StatusDot(status, animated: true),
    );
  }
}

/// A etiqueta de estado do cabeçalho: o glifo do DS e o nome do estado sobre a
/// cor dele. Com tentativa agendada vira botão: "Tentar agora" ou "Cancelar
/// tentativa" (ADR-072).
class CardStatusPill extends StatelessWidget {
  const CardStatusPill({required this.activity, this.onRetry, super.key});

  final CardActivity activity;

  /// Só agente tem tentativa agendada; nulo, a etiqueta só mostra.
  final void Function({required bool now})? onRetry;

  @override
  Widget build(BuildContext context) {
    final retry = onRetry;
    if (retry == null || activity.state != 'retrying') {
      // O arrasto do card passa por ela, como pelo resto do cabeçalho.
      return IgnorePointer(child: _pill(context));
    }
    return Tooltip(
      message: 'Clique para tentar agora ou cancelar',
      child: Pressable(
        key: const ValueKey('card-retry'),
        semanticLabel: 'Tentativa agendada',
        onPressed: () => showMenu(
          context,
          anchor: globalRectOf(context),
          items: [
            MenuItem('Tentar agora', onSelected: () => retry(now: true)),
            MenuItem('Cancelar tentativa', onSelected: () => retry(now: false)),
          ],
        ),
        builder: (context, s) => _pill(context),
      ),
    );
  }

  Widget _pill(BuildContext context) {
    final c = context.eg;
    final status = cardStatus(activity);
    final color = cardStatusColor(c, status);
    final quiet = status == Status.idle || status == Status.dead;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(EgeonRadius.full),
      ),
      child: SizedBox(
        height: 20,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (status == Status.retrying)
                EgIcon(EgIcons.refresh, size: EgIconSize.xs, color: color)
              else
                StatusDot(status, size: StatusDotSize.sm, animated: true),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  status.label,
                  key: const ValueKey('card-status'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.caption.copyWith(
                    letterSpacing: 0,
                    color: quiet ? c.textSecondary : color,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_ds/commons/widgets/eg/dashed_border.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/people.dart';

/// A largura de um personagem na fila e o vão até o próximo.
const _face = 60.0;
const _gap = 2.0;

/// Os personagens da bancada, em fila: tocar num deles passa a escrever a ele;
/// em quem já está escolhido, abre a ficha.
class CastStrip extends StatelessWidget {
  const CastStrip({
    required this.agents,
    required this.to,
    required this.onEveryone,
    required this.onAgent,
    required this.onSheet,
    required this.onTeam,
    super.key,
  });

  final List<ChatParticipantInfo> agents;

  /// O escolhido; nulo é todos.
  final String? to;
  final VoidCallback onEveryone;
  final ValueChanged<ChatParticipantInfo> onAgent;
  final ValueChanged<ChatParticipantInfo> onSheet;

  /// Pôr e tirar gente da bancada.
  final VoidCallback onTeam;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 60,
    // O + fica logo depois do último e, com gente demais, preso na borda.
    child: Row(
      children: [
        Flexible(
          child: _Beyond(
            asks: [for (final agent in agents) agent.activity == 'asking'],
            child: ClipRect(clipper: const _Side(), child: _people()),
          ),
        ),
        _plus(context),
        const SizedBox(width: 4),
      ],
    ),
  );

  Widget _plus(BuildContext context) => Pressable(
    key: const ValueKey('team'),
    semanticLabel: 'Montar o time',
    onPressed: onTeam,
    builder: (context, s) {
      final c = context.eg;
      return SizedBox.square(
        dimension: 60,
        child: Center(
          child: DashedBorder(
            color: c.textDisabled,
            radius: EgeonRadius.full,
            width: 1.5,
            child: Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: s.pressed ? c.steel : EgeonColors.clear,
              ),
              child: EgIcon(
                EgIcons.plus,
                size: EgIconSize.lg,
                color: c.textPrimary,
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _people() => ListView.separated(
    scrollDirection: Axis.horizontal,
    shrinkWrap: true,
    clipBehavior: Clip.none,
    padding: const EdgeInsets.only(left: 10, right: 2),
    itemCount: agents.length + (agents.length > 1 ? 1 : 0),
    separatorBuilder: (_, _) => const SizedBox(width: _gap),
    itemBuilder: (context, i) {
      final c = context.eg;
      if (agents.length > 1 && i == 0) {
        return _slot(
          context,
          key: 'everyone',
          label: 'Todos',
          selected: to == null,
          onPressed: onEveryone,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'Todos',
              style: TouchType.label.copyWith(
                color: to == null ? c.textPrimary : c.textSecondary,
              ),
            ),
          ),
        );
      }
      final agent = agents[agents.length > 1 ? i - 1 : i];
      final on = agent.id == to;
      return _slot(
        context,
        key: agent.id,
        label: '${agent.title}. ${agent.status}',
        selected: on,
        onPressed: () => on ? onSheet(agent) : onAgent(agent),
        child: SizedBox(
          width: _face,
          child: Center(
            child: RoundFace(
              Persona.of(agent),
              size: 46,
              activity: agent.activity,
              crown: agent.maestro,
            ),
          ),
        ),
      );
    },
  );

  Widget _slot(
    BuildContext context, {
    required String key,
    required String label,
    required bool selected,
    required VoidCallback onPressed,
    required Widget child,
  }) {
    final c = context.eg;
    return Semantics(
      selected: selected,
      child: Pressable(
        key: ValueKey('to-$key'),
        semanticLabel: label,
        onPressed: onPressed,
        builder: (context, s) => Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? c.accentSoft
                : s.pressed
                ? c.steel
                : EgeonColors.clear,
            borderRadius: BorderRadius.circular(EgeonRadius.lg),
          ),
          // Por cima: na decoração de baixo a borda alargaria o botão.
          foregroundDecoration: selected
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(EgeonRadius.lg),
                  border: Border.all(color: c.accent.withValues(alpha: 0.35)),
                )
              : null,
          child: child,
        ),
      ),
    );
  }
}

/// Corta só dos lados: a coroa e o halo passam em cima e embaixo.
class _Side extends CustomClipper<Rect> {
  const _Side();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -size.height, size.width, size.height * 2);

  @override
  bool shouldReclip(_Side old) => false;
}

/// Avisa que a fila continua para os lados: a borda some aos poucos e, à
/// direita, um selo diz quantos faltam ver. Tocar nele anda a fila.
class _Beyond extends StatefulWidget {
  const _Beyond({required this.asks, required this.child});

  /// Um por personagem, na ordem: se espera uma resposta sua.
  final List<bool> asks;
  final Widget child;

  @override
  State<_Beyond> createState() => _BeyondState();
}

class _BeyondState extends State<_Beyond> {
  ScrollMetrics? _now;
  BuildContext? _list;

  bool _moved(ScrollMetrics metrics, BuildContext? list) {
    setState(() {
      _now = metrics;
      _list = list;
    });
    return false;
  }

  Future<void> _on() async {
    final (now, list) = (_now, _list);
    if (now == null || list == null || !list.mounted) return;
    await Scrollable.of(list).position.animateTo(
      (now.pixels + now.viewportDimension - _face).clamp(
        now.minScrollExtent,
        now.maxScrollExtent,
      ),
      duration: EgeonMotion.base,
      curve: EgeonMotion.easeStandard,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final now = _now;
    final before = now?.extentBefore ?? 0;
    final after = now?.extentAfter ?? 0;
    // Um rosto só encostado na borda ainda se vê.
    final hidden = after < _face / 4
        ? 0
        : (after / (_face + _gap)).round().clamp(1, widget.asks.length);
    final asks = widget.asks
        .skip(widget.asks.length - hidden)
        .any((asks) => asks);
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _moved(n.metrics, n.context),
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) => _moved(n.metrics, n.context),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            widget.child,
            if (before > _face / 4)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: _fade(c, width: 28, right: false),
              ),
            if (hidden > 0) ...[
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: _fade(c, width: 76, right: true),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: _more(c, hidden, asks: asks),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _fade(EgeonColors c, {required double width, required bool right}) =>
      IgnorePointer(
        child: Container(
          width: width,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: right ? Alignment.centerRight : Alignment.centerLeft,
              end: right ? Alignment.centerLeft : Alignment.centerRight,
              stops: [right ? 0.5 : 0, 1],
              colors: [c.obsidian, c.obsidian.withValues(alpha: 0)],
            ),
          ),
        ),
      );

  Widget _more(EgeonColors c, int hidden, {required bool asks}) => Pressable(
    key: const ValueKey('more-people'),
    semanticLabel: asks
        ? 'Mais $hidden para o lado, e alguém precisa de você'
        : 'Mais $hidden para o lado',
    onPressed: () => unawaited(_on()),
    builder: (context, s) {
      final ink = asks ? c.attention : c.textPrimary;
      return Container(
        constraints: const BoxConstraints(minWidth: 44),
        alignment: Alignment.center,
        child: Container(
          height: 28,
          padding: const EdgeInsets.only(left: 9, right: 5),
          decoration: BoxDecoration(
            color: s.pressed ? c.steelActive : c.steel,
            borderRadius: BorderRadius.circular(EgeonRadius.full),
            border: Border.all(
              color: asks ? c.attention.withValues(alpha: 0.55) : c.lineStrong,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$hidden', style: TouchType.mono(13).copyWith(color: ink)),
              const SizedBox(width: 2),
              EgIcon(EgIcons.chevronRight, size: EgIconSize.sm, color: ink),
            ],
          ),
        ),
      );
    },
  );
}

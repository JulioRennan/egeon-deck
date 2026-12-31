import 'dart:async';

import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_tool.dart';
import 'package:egeon_client/features/canvas/domain/repository/canvas_repository.dart';
import 'package:egeon_client/features/library/domain/entities/library.dart';
import 'package:egeon_client/features/library/domain/repository/library_repository.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/feed.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/bleed.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';
import '../../../library/domain/bench_place.dart';
import '../../../library/presentation/page/library_page.dart';

/// Quem recebe um componente que a pessoa arrasta da gaveta. As posições são da
/// tela inteira.
abstract interface class ComponentCarrier {
  /// Com um componente no dedo a gaveta sai da frente.
  ValueNotifier<bool> get carrying;

  void carry(ComponentInfo item, Offset at);

  /// Falso, foi solto fora do canvas, e a gaveta volta.
  bool drop(ComponentInfo item, Offset at);

  void cancel();
}

/// O time da bancada numa gaveta: tirar quem está, trazer quem falta, sem sair
/// da conversa nem do canvas.
Future<void> showTeam(
  BuildContext context, {
  required String benchId,
  OrgBench? bench,
  VoidCallback? onBrought,
  ComponentCarrier? carrier,
}) => showSheet<void>(
  context,
  aside: carrier?.carrying,
  (context) => Feed<CanvasSnapshot>(
    open: () => inject<CanvasRepository>().watch(benchId),
    builder: (context, team) => Feed<Library>(
      open: () => inject<LibraryRepository>().watch(),
      builder: (context, library) => _Team(
        benchId: benchId,
        bench: bench,
        cards: team?.cards,
        components: library?.components,
        onBrought: onBrought,
        carrier: carrier,
      ),
    ),
  ),
);

class _Team extends StatefulWidget {
  const _Team({
    required this.benchId,
    required this.bench,
    required this.cards,
    required this.components,
    required this.onBrought,
    required this.carrier,
  });

  final String benchId;
  final OrgBench? bench;

  /// Nulos até o computador contar.
  final List<CanvasCard>? cards;
  final List<ComponentInfo>? components;
  final VoidCallback? onBrought;
  final ComponentCarrier? carrier;

  @override
  State<_Team> createState() => _TeamState();
}

class _TeamState extends State<_Team> {
  /// O card que espera a confirmação para sair.
  String? _leaving;
  var _removing = false;

  /// O componente a caminho.
  String? _coming;

  /// O lugar do próximo, enquanto o computador não conta o que acabou de vir.
  ({List<CanvasCard> cards, Offset at})? _next;

  Future<void> _bring(ComponentInfo item) async {
    final cards = widget.cards;
    if (cards == null || _coming != null) return;
    setState(() => _coming = item.name);
    const tool = CanvasTool.agent;
    final size = tool.defaultNodeSize;
    final at = switch (_next) {
      (cards: final seen, :final at) when identical(seen, cards) => at,
      _ => freeCorner(cards),
    };
    final done = await attempt(
      context,
      () => inject<CanvasRepository>().placeNode(
        widget.benchId,
        tool,
        at & size,
        component: item.name,
      ),
    );
    if (done) widget.onBrought?.call();
    if (!mounted) return;
    setState(() {
      _coming = null;
      if (done) _next = (cards: cards, at: at + Offset(size.width + 60, 0));
    });
  }

  Future<void> _remove(CanvasCard card) async {
    setState(() => _removing = true);
    await attempt(
      context,
      () => inject<CanvasRepository>().removeNode(widget.benchId, card.id),
    );
    if (!mounted) return;
    setState(() {
      _removing = false;
      _leaving = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final cards = widget.cards;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: 'Time da ',
                  children: [
                    if (widget.bench case final bench?)
                      benchSpan(c, bench)
                    else
                      const TextSpan(text: 'bancada'),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TouchType.sheet,
              ),
            ),
            Transform.translate(
              offset: const Offset(12, 0),
              child: TouchIcon(
                EgIcons.x,
                key: const ValueKey('close-team'),
                label: 'Fechar',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
        if (cards == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Spinner(size: 24)),
          )
        else if (cards.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Ninguém na bancada ainda.',
              style: TouchType.body.copyWith(color: c.textSecondary),
            ),
          )
        else
          for (final card in cards)
            if (card.id == _leaving) _leave(c, card) else _member(c, card),
        const SizedBox(height: 12),
        Container(height: 1, color: c.line),
        const SizedBox(height: 14),
        Text(
          'Trazer da biblioteca',
          style: TouchType.section.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: 10),
        _library(),
      ],
    );
  }

  Widget _library() {
    final all = widget.components;
    if (all == null) return const Center(child: Spinner(size: 24));
    if (all.isEmpty) {
      return const EmptyNote(title: 'A biblioteca está vazia');
    }
    return SizedBox(
      height: 88 + MediaQuery.textScalerOf(context).scale(20),
      child: Bleed(
        // A fila corre até as bordas da gaveta.
        by: 16,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: all.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, i) => _Candidate(
            all[i],
            busy: _coming == all[i].name,
            onPressed: () => unawaited(_bring(all[i])),
            carrier: widget.carrier,
          ),
        ),
      ),
    );
  }

  static String _title(CanvasCard card) =>
      card.kind == NodeKind.web ? card.subtitle : card.title;

  Widget _face(EgeonColors c, CanvasCard card) => card.kind == NodeKind.agent
      ? RoundFace(
          Persona(card.id, avatar: card.avatar, color: card.color),
          size: 44,
          surface: c.carbon,
        )
      : SizedBox.square(
          dimension: 44,
          child: Center(
            child: EgIcon(
              switch (card.kind) {
                NodeKind.web => EgIcons.globe,
                NodeKind.queue => EgIcons.queue,
                _ => EgIcons.terminal,
              },
              size: EgIconSize.lg,
              color: c.textSecondary,
            ),
          ),
        );

  TextSpan _name(EgeonColors c, CanvasCard card) => TextSpan(
    text: _title(card),
    style: TextStyle(
      fontWeight: FontWeight.w600,
      color: card.kind == NodeKind.agent
          ? Persona(card.id, avatar: card.avatar, color: card.color).tint(c)
          : c.textPrimary,
    ),
  );

  Widget _member(EgeonColors c, CanvasCard card) => ListRow(
    key: ValueKey('member-${card.id}'),
    minHeight: 56,
    leading: _face(c, card),
    name: _name(c, card),
    detail: card.description.isNotEmpty
        ? card.description
        : card.kind == NodeKind.web
        ? 'Página'
        : card.subtitle,
    trailing: Pressable(
      key: ValueKey('remove-${card.id}'),
      semanticLabel: 'Tirar ${_title(card)}',
      onPressed: _removing ? null : () => setState(() => _leaving = card.id),
      builder: (context, s) => SizedBox.square(
        dimension: touchTarget,
        child: Center(
          child: Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: s.pressed ? c.steelActive : EgeonColors.clear,
              border: Border.all(color: c.lineStrong),
            ),
            child: EgIcon(EgIcons.minus, color: c.textPrimary),
          ),
        ),
      ),
    ),
  );

  Widget _leave(EgeonColors c, CanvasCard card) => Bleed(
    by: 8,
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
      decoration: BoxDecoration(
        color: c.steel,
        borderRadius: BorderRadius.circular(EgeonRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _face(c, card),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: 'Tirar ',
                        children: [
                          _name(c, card),
                          const TextSpan(text: ' da bancada?'),
                        ],
                      ),
                    ),
                    if (leavingWords(card) case final words?)
                      Text(
                        words,
                        style: TouchType.small.copyWith(color: c.textSecondary),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ButtonRow([
            TouchButton(
              label: 'Cancelar',
              onPressed: _removing
                  ? null
                  : () => setState(() => _leaving = null),
            ),
            TouchButton(
              key: const ValueKey('confirm-remove'),
              label: 'Tirar',
              kind: TouchKind.destroy,
              loading: _removing,
              onPressed: () => unawaited(_remove(card)),
            ),
          ]),
        ],
      ),
    ),
  );
}

/// O que se perde ao tirar um card; nulo se nada fecha.
String? leavingWords(CanvasCard card) => switch (card.kind) {
  NodeKind.agent || NodeKind.shell => 'O terminal dele fecha no computador.',
  NodeKind.web || NodeKind.queue => null,
};

/// Um componente da biblioteca: tocar traz, segurar leva no dedo.
class _Candidate extends StatelessWidget {
  const _Candidate(
    this.item, {
    required this.busy,
    required this.onPressed,
    required this.carrier,
  });

  final ComponentInfo item;
  final bool busy;
  final VoidCallback onPressed;
  final ComponentCarrier? carrier;

  @override
  Widget build(BuildContext context) {
    final card = Pressable(
      key: ValueKey('bring-${item.name}'),
      semanticLabel: 'Trazer ${item.name}',
      onPressed: onPressed,
      builder: (context, s) =>
          ComponentFigure(item, pressed: s.pressed, busy: busy),
    );
    final carrier = this.carrier;
    if (carrier == null) return card;
    return Listener(
      // O sistema pode tomar o dedo no meio, e o gesto não conta isso.
      onPointerCancel: (_) => carrier.cancel(),
      child: GestureDetector(
        onLongPressStart: (d) {
          unawaited(HapticFeedback.mediumImpact());
          carrier.carry(item, d.globalPosition);
        },
        onLongPressMoveUpdate: (d) => carrier.carry(item, d.globalPosition),
        onLongPressEnd: (d) {
          if (carrier.drop(item, d.globalPosition)) {
            Navigator.of(context).pop();
          }
        },
        child: card,
      ),
    );
  }
}

/// O personagem de um componente num cartão estreito.
class ComponentFigure extends StatelessWidget {
  const ComponentFigure(
    this.item, {
    this.pressed = false,
    this.busy = false,
    this.plus = true,
    super.key,
  });

  final ComponentInfo item;
  final bool pressed;
  final bool busy;
  final bool plus;

  static const width = 104.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final who = componentPersona(item);
    final tint = who.tint(c);
    return Container(
      width: width,
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(EgeonRadius.lg),
        border: Border.all(color: c.lineStrong),
      ),
      decoration: BoxDecoration(
        color: pressed ? c.steel : c.graphite,
        borderRadius: BorderRadius.circular(EgeonRadius.lg),
        gradient: RadialGradient(
          center: const Alignment(0, 0.4),
          radius: 0.7,
          colors: [
            Color.alphaBlend(tint.withValues(alpha: 0.25), c.graphite),
            pressed ? c.steel : c.graphite,
          ],
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Figure(who, size: 64),
                const SizedBox(height: 4),
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.section.copyWith(color: tint),
                ),
              ],
            ),
          ),
          if (plus)
            Positioned(
              right: 6,
              top: 6,
              child: Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.primary,
                ),
                child: busy
                    ? Spinner(size: 12, color: c.onPrimary)
                    : EgIcon(
                        EgIcons.plus,
                        size: EgIconSize.sm,
                        color: c.onPrimary,
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

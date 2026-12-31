import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_avatar.dart';
import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/agent_portrait.dart';
import '../../../../commons/widgets/cli_logo.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../core/domain/entities/workbench_node.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../node/agent/presentation/widgets/rules_field.dart'
    show ruleCount;
import '../../domain/entities/template_board.dart';

/// O que se faz com um card do template. Os pontos vêm em coordenadas globais.
class TemplateCardGestures {
  const TemplateCardGestures({
    required this.onGrab,
    required this.onDrag,
    required this.onDrop,
    required this.onRemove,
    required this.onPortDrag,
    required this.onPortRelease,
    required this.onPortCancel,
    this.onPressed,
  });

  final ValueChanged<Offset> onGrab;
  final ValueChanged<Offset> onDrag;
  final VoidCallback onDrop;
  final VoidCallback onRemove;
  final ValueChanged<Offset> onPortDrag;
  final ValueChanged<Offset> onPortRelease;
  final VoidCallback onPortCancel;

  /// O clique sem arrastar; nulo, o card não se clica.
  final VoidCallback? onPressed;
}

/// Um nó do template como card compacto: o agente com o retrato, o papel e o
/// modelo; o resto numa linha. Arrasta-se inteiro, e das bolinhas dos lados se
/// puxa uma ligação. Ocupa [margin] a mais em volta do card, onde ficam as
/// bolinhas e o X.
class TemplateCardView extends StatefulWidget {
  const TemplateCardView(
    this.node, {
    this.gestures,
    this.hot = false,
    this.linking = false,
    super.key,
  });

  final TemplateNode node;

  /// Nulo, o template está só à vista.
  final TemplateCardGestures? gestures;

  /// Em destaque: o alvo da ligação no ar, ou o terminal que se edita.
  final bool hot;

  /// Uma ligação sai dele ou chega nele agora.
  final bool linking;

  static const margin = 12.0;

  @override
  State<TemplateCardView> createState() => _TemplateCardViewState();
}

class _TemplateCardViewState extends State<TemplateCardView> {
  Offset? _down;
  var _dragging = false;
  var _hovered = false;

  /// Menos que isto entre apertar e soltar é clique.
  static const _slop = 4.0;

  void _press(PointerDownEvent e) {
    // Com ⌥ o arrasto é da vista.
    if (e.buttons != kPrimaryButton || HardwareKeyboard.instance.isAltPressed) {
      return;
    }
    _down = e.position;
  }

  void _move(PointerMoveEvent e) {
    final down = _down;
    if (down == null) return;
    if (!_dragging) {
      if ((e.position - down).distance < _slop) return;
      _dragging = true;
      widget.gestures?.onGrab(down);
    }
    widget.gestures?.onDrag(e.position);
  }

  void _release({required bool cancelled}) {
    if (_down == null) return;
    _down = null;
    if (_dragging) {
      _dragging = false;
      widget.gestures?.onDrop();
    } else if (!cancelled) {
      widget.gestures?.onPressed?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final gestures = widget.gestures;
    final card = FittedBox(
      child: SizedBox.fromSize(
        size: TemplateScale.card(widget.node.kind),
        child: _Face(widget.node, hot: widget.hot),
      ),
    );
    if (gestures == null) {
      return Padding(
        padding: const EdgeInsets.all(TemplateCardView.margin),
        child: card,
      );
    }
    return MouseRegion(
      // A margem em volta do card continua sendo fundo, que se arrasta.
      hitTestBehavior: HitTestBehavior.deferToChild,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(TemplateCardView.margin),
              child: MouseRegion(
                cursor: gestures.onPressed == null
                    ? SystemMouseCursors.grab
                    : SystemMouseCursors.click,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _press,
                  onPointerMove: _move,
                  onPointerUp: (_) => _release(cancelled: false),
                  onPointerCancel: (_) => _release(cancelled: true),
                  child: card,
                ),
              ),
            ),
          ),
          if (widget.node.port)
            for (final side in const [
              Alignment.centerLeft,
              Alignment.centerRight,
            ])
              Align(
                alignment: side,
                child: _Port(
                  key: ValueKey(
                    'template-port-${widget.node.id}-'
                    '${side == Alignment.centerLeft ? 'left' : 'right'}',
                  ),
                  gestures: gestures,
                  lit: widget.linking,
                ),
              ),
          if (_hovered && !widget.linking)
            Align(
              alignment: Alignment.topRight,
              child: _Remove(widget.node.id, onPressed: gestures.onRemove),
            ),
        ],
      ),
    );
  }
}

/// A bolinha de ligar. O alvo é o dobro dela.
class _Port extends StatefulWidget {
  const _Port({required this.gestures, required this.lit, super.key});

  final TemplateCardGestures gestures;
  final bool lit;

  static const _target = TemplateCardView.margin * 2;

  @override
  State<_Port> createState() => _PortState();
}

class _PortState extends State<_Port> {
  var _hovered = false;
  var _pulling = false;

  void _end(void Function() tell) {
    if (!_pulling) return;
    setState(() => _pulling = false);
    tell();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final on = widget.lit || _hovered || _pulling;
    return Tooltip(
      message: 'Puxe até outro card para ligar',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (e.buttons == kPrimaryButton) setState(() => _pulling = true);
          },
          onPointerMove: (e) {
            if (_pulling) widget.gestures.onPortDrag(e.position);
          },
          onPointerUp: (e) =>
              _end(() => widget.gestures.onPortRelease(e.position)),
          onPointerCancel: (_) => _end(widget.gestures.onPortCancel),
          child: SizedBox.square(
            dimension: _Port._target,
            child: Center(
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? c.accent : c.obsidian,
                  border: Border.all(
                    color: on ? c.accent : c.lineHover,
                    width: EgeonBorder.focus,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Remove extends StatelessWidget {
  const _Remove(this.id, {required this.onPressed});

  final String id;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Tooltip(
      message: 'Tirar do template',
      child: Pressable(
        key: ValueKey('template-remove-$id'),
        onPressed: onPressed,
        semanticLabel: 'Tirar $id do template',
        builder: (context, state) => Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: state.hovered ? c.steelActive : c.steel,
            border: Border.all(color: c.lineStrong),
          ),
          child: EgIcon(EgIcons.x, size: EgIconSize.xs, color: c.textPrimary),
        ),
      ),
    );
  }
}

/// O card em si, no tamanho do [TemplateScale.card].
class _Face extends StatelessWidget {
  const _Face(this.node, {required this.hot});

  final TemplateNode node;
  final bool hot;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.obsidian,
        borderRadius: BorderRadius.circular(EgeonRadius.lg),
        border: Border.all(color: hot ? c.accent : c.line),
        boxShadow: hot
            ? [BoxShadow(color: c.accentSoft, spreadRadius: 3)]
            : EgeonShadow.raised,
      ),
      child: node.kind == NodeKind.agent ? _agent(context) : _line(context),
    );
  }

  TextStyle _name(BuildContext context) => EgeonType.label.copyWith(
    fontWeight: FontWeight.w600,
    color: context.eg.textPrimary,
    decoration: TextDecoration.none,
  );

  TextStyle _text(BuildContext context) => EgeonType.caption.copyWith(
    fontWeight: FontWeight.w400,
    color: context.eg.textSecondary,
    decoration: TextDecoration.none,
  );

  Widget _agent(BuildContext context) {
    final c = context.eg;
    final rules = ruleCount(node.rules);
    final meta = _text(context).copyWith(fontSize: 11, color: c.textMuted);
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AgentPortrait(
                agentAvatar(node.id, chosen: node.avatar),
                size: 50,
                color: agentIdentity(node.id, chosen: node.color).color(c),
              ),
              const SizedBox(width: EgeonSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      node.id,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _name(context),
                    ),
                    Text(
                      node.description ?? node.cliName ?? node.cli ?? 'Agente',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _text(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Text(
              switch (node.role?.trim()) {
                final role? when role.isNotEmpty => role,
                _ => 'Sem papel escrito.',
              },
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: _text(context).copyWith(height: 18 / 12),
            ),
          ),
          Container(
            padding: const EdgeInsets.only(top: EgeonSpace.s2),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.lineSubtle)),
            ),
            child: Row(
              children: [
                if (cliHasLogo(node.cli)) ...[
                  CliLogo(node.cli!),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    node.model ?? node.cliName ?? node.cli ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: meta.copyWith(
                      fontFamily: node.model == null ? null : EgeonType.mono,
                      color: c.textSecondary,
                    ),
                  ),
                ),
                if (rules > 0)
                  Text(
                    ' · ${rules == 1 ? '1 regra' : '$rules regras'}',
                    style: meta,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _line(BuildContext context) {
    final c = context.eg;
    final runs = node.kind == NodeKind.shell && node.command != null;
    return Padding(
      padding: const EdgeInsets.only(left: EgeonSpace.s3, right: 14),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.steel,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.line),
                ),
                child: EgIcon(
                  switch (node.kind) {
                    NodeKind.web => EgIcons.globe,
                    NodeKind.queue => EgIcons.queue,
                    NodeKind.shell || NodeKind.agent => EgIcons.terminal,
                  },
                  size: EgIconSize.md,
                  color: c.textSecondary,
                ),
              ),
              if (runs)
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Tooltip(
                    message: 'Roda quando a bancada abre',
                    child: Container(
                      width: 16,
                      height: 16,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.idJade,
                        boxShadow: [
                          BoxShadow(color: c.obsidian, spreadRadius: 2),
                        ],
                      ),
                      child: EgIcon.scaled(
                        EgIcons.play,
                        dimension: 8,
                        color: c.obsidian,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: EgeonSpace.s3),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  node.id,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _name(context),
                ),
                Text(
                  switch (node.kind) {
                    NodeKind.web => node.url ?? 'Navegador',
                    NodeKind.queue => 'Fila de prompts',
                    NodeKind.shell ||
                    NodeKind.agent => node.command ?? 'só o shell',
                  },
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.monoMeta.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    color: c.textSecondary,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

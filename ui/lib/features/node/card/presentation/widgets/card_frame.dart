import 'package:flutter/gestures.dart' show kPrimaryButton, kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../../commons/utils/app_shortcut.dart';
import '../../../../../commons/widgets/eg/typed_text.dart';
import '../../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../../commons/widgets/eg/identity.dart';
import '../../../../../commons/widgets/eg/layer.dart';
import '../../../../../commons/widgets/eg/menu.dart';
import '../../../../../commons/widgets/eg/popover.dart';
import '../../../../../commons/widgets/eg/pressable.dart';
import '../../../../../commons/widgets/eg/status.dart';
import '../../../../../commons/widgets/eg/status_dot.dart';
import '../../../../../commons/widgets/eg/tooltip.dart';
import '../../../../../core/domain/entities/workbench_node.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';
import '../../domain/entities/card_activity.dart';
import 'card_avatar.dart';
import 'card_border.dart';
import 'card_state.dart';
import 'card_subtitle.dart';

/// A moldura de todo nó do canvas: cabeçalho (área de arrasto), corpo, alça de
/// resize e, nos terminais, o `+` de onde sai a ligação.
///
/// O terminal (comum ou de agente) leva o cabeçalho da decisão 111: avatar com a
/// bolinha de estado, nome e o que ele é, a etiqueta de estado e um ⋯ com as
/// ações. Web e fila seguem com ícone, subtítulo e o ✕.
///
/// A borda só acende por três motivos: laranja no agente que **precisa de
/// você** (vermelha se ele falhou), `accent` no card em que se digita e, com um
/// anel por fora, no que acabou de chegar ([arrival]). A cor
/// do agente fica no cabeçalho e no anel do avatar; a do **maestro** é `sand`.
///
/// Todos os pontos que sobem são GLOBAIS (pixels de tela): o card vive num
/// documento magnificado, e quem divide pelo zoom é o canvas.
class CardFrame extends StatefulWidget {
  const CardFrame({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.height,
    required this.linkable,
    required this.child,
    required this.onDragStart,
    required this.onDrag,
    required this.onDragEnd,
    required this.onResize,
    required this.onResizeEnd,
    required this.onClose,
    required this.onPortDrag,
    required this.onPortRelease,
    required this.onPortCancel,
    this.titleTooltip,
    this.description = '',
    this.avatar,
    this.onCopyPath,
    this.onOpenFolder,
    this.onOpenInEditor,
    this.activity = CardActivity.none,
    this.arrival,
    this.onRetry,
    this.identity,
    this.maestro = false,
    this.accessory,
    this.onConfigure,
    this.onWorktree,
    this.autoName = false,
    this.onAutoName,
    super.key,
  });

  final String id;
  final NodeKind kind;
  final String title;

  /// A dica do título: o endereço e, no agente, o nome do CLI.
  final String? titleTooltip;

  /// O que o terminal é, em cinza ao lado do nome. Vazio, só o nome.
  final String description;

  /// O retrato do agente, um id de `agentAvatars`; nulo no que não é agente.
  final String? avatar;

  /// Copia o caminho da pasta do terminal; nulo onde não há pasta.
  final VoidCallback? onCopyPath;

  /// Abre a pasta do terminal; nulo onde não há pasta.
  final VoidCallback? onOpenFolder;

  /// A pasta do terminal no VS Code (decisão 89); nulo onde não há pasta.
  final VoidCallback? onOpenInEditor;

  /// A pasta do terminal (no ⋯), a página do web ou o resumo da fila.
  final String subtitle;

  /// Altura do card no documento: a porta fica no meio dela.
  final double height;

  /// Tem o `+` de onde sai a ligação: só terminal liga.
  final bool linkable;
  final Widget child;

  /// O que o agente está fazendo, como o core diz: a etiqueta, a bolinha do
  /// avatar e a borda. Só agente tem tentativa agendada ([onRetry]).
  final CardActivity activity;
  final void Function({required bool now})? onRetry;

  /// Acabou de entrar na bancada: borda e anel em `accent`. O valor é quanto um
  /// pixel de tela mede no documento: na espessura do documento, o realce
  /// sumiria com o canvas afastado. Nulo, o card já estava aqui.
  final double? arrival;

  /// A cor de identidade do agente (`agentIdentity`, a mesma do chat): o fundo
  /// do cabeçalho e o anel do avatar. O maestro não usa a dele: fica em `sand`.
  final Identity? identity;

  /// O maestro leva a coroa no avatar e a etiqueta (ADR-066), em `sand`.
  final bool maestro;

  /// A linha de controles embaixo do cabeçalho do agente (modelo, esforço,
  /// contexto…). Sem ela, o cabeçalho fica como é.
  final Widget? accessory;

  final ValueChanged<Offset> onDragStart;
  final ValueChanged<Offset> onDrag;
  final VoidCallback onDragEnd;

  /// Delta do mouse, em pixels de tela.
  final ValueChanged<Offset> onResize;
  final VoidCallback onResizeEnd;
  final VoidCallback onClose;

  /// "Editar…": o formulário deste terminal.
  final VoidCallback? onConfigure;

  /// "Branch e worktree…": só quem abre pasta (shell e agente).
  final VoidCallback? onWorktree;

  /// O agente se nomeia sozinho; o menu liga e desliga. Nulo fora de agente.
  final bool autoName;
  final VoidCallback? onAutoName;
  final ValueChanged<Offset> onPortDrag;
  final ValueChanged<Offset> onPortRelease;
  final VoidCallback onPortCancel;

  /// O cabeçalho do terminal, com o avatar, é maior que o dos outros nós.
  static double headerHeightOf(NodeKind kind) => switch (kind) {
    NodeKind.shell || NodeKind.agent => 63,
    NodeKind.web || NodeKind.queue => 50,
  };

  /// A linha de controles do agente: a pastilha de 24 e o respiro embaixo.
  static const accessoryHeight = 32.0;
  static const radius = EgeonRadius.lg;

  /// O poço do terminal: recuado do card, com o respiro do texto dentro.
  static const wellInset = 6.0;
  static const gripSize = 16.0;
  static const portSize = 18.0;

  @override
  State<CardFrame> createState() => _CardFrameState();
}

class _CardFrameState extends State<CardFrame> {
  var _dragging = false;

  /// O foco do teclado está em algo dentro do card (o terminal, um campo).
  var _focused = false;

  bool get _isAgent => widget.kind == NodeKind.agent;

  bool get _isTerminal => _isAgent || widget.kind == NodeKind.shell;

  bool get _isMaestro => _isAgent && widget.maestro;

  double get _headerHeight => CardFrame.headerHeightOf(widget.kind);

  /// Onde o cabeçalho acaba: a linha do nome mais a faixa, quando há.
  double get _headerExtent =>
      _headerHeight +
      (widget.accessory == null ? 0 : CardFrame.accessoryHeight);

  /// A cor do agente: a do maestro é sempre `sand`, e não a que o id dele daria.
  Color _agentColor(EgeonColors c) =>
      (_isMaestro ? Identity.sand : widget.identity ?? Identity.slate).color(c);

  Color _border(EgeonColors c) {
    if (widget.activity.needsAttention) {
      final failed = cardStatus(widget.activity) == Status.danger;
      return (failed ? c.danger : c.attention).withValues(alpha: 0.5);
    }
    if (widget.arrival != null) return c.accent.withValues(alpha: 0.7);
    return _focused ? c.accent.withValues(alpha: 0.5) : EgeonColors.overlay12;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (inside) => setState(() => _focused = inside),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.graphite,
          borderRadius: BorderRadius.circular(CardFrame.radius),
          boxShadow: _dragging
              ? EgeonShadow.drag
              : [
                  // Contorno escuro por fora da borda: dois cards encostados
                  // ficam com um vão visível entre as bordas, e não uma só.
                  if (widget.arrival case final pixel?)
                    BoxShadow(
                      color: c.accent.withValues(alpha: 0.15),
                      spreadRadius: 3 * pixel,
                    )
                  else
                    BoxShadow(color: c.obsidian, spreadRadius: 1.5),
                  const BoxShadow(
                    color: Color(0x40000000),
                    blurRadius: 24,
                    offset: Offset(0, 8),
                  ),
                ],
        ),
        child: CustomPaint(
          foregroundPainter: CardBorder(
            _border(c),
            radius: CardFrame.radius,
            width: widget.arrival ?? 1,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(CardFrame.radius - 1),
            child: Stack(
              children: [
                if (_isTerminal)
                  Positioned.fill(
                    top: _headerExtent + CardFrame.wellInset,
                    left: CardFrame.wellInset,
                    right: CardFrame.wellInset,
                    bottom: CardFrame.wellInset,
                    child: _well(widget.child),
                  )
                else
                  Positioned.fill(top: _headerExtent, child: widget.child),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: _headerExtent,
                  child: _header(c),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  width: CardFrame.gripSize,
                  height: CardFrame.gripSize,
                  child: _grip(c),
                ),
                if (widget.linkable)
                  Positioned(
                    right: 1,
                    top: widget.height / 2 - CardFrame.portSize / 2,
                    width: CardFrame.portSize,
                    height: CardFrame.portSize,
                    child: _Port(
                      key: ValueKey('port-${widget.id}'),
                      onDrag: widget.onPortDrag,
                      onRelease: widget.onPortRelease,
                      onCancel: widget.onPortCancel,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// O corpo do terminal num poço escuro, como no desenho: o fundo é o do
  /// próprio terminal, então o respiro não se distingue do texto.
  Widget _well(Widget child) => ClipRRect(
    borderRadius: BorderRadius.circular(EgeonRadius.md),
    child: ColoredBox(
      color: context.eg.termBg,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: child,
      ),
    ),
  );

  /// As ações do terminal: as do ⋯ e, iguais, as do botão direito no cabeçalho.
  List<MenuElement> _actions() => [
    if (widget.onCopyPath case final copy?) ...[
      MenuItem(
        widget.subtitle,
        caption: 'Endereço',
        icon: EgIcons.folder,
        trailing: EgIcons.copy,
        onSelected: copy,
      ),
      const MenuSeparator(),
    ],
    if (widget.onOpenFolder case final open?)
      MenuItem(
        usesCommandKey ? 'Abrir no Finder' : 'Abrir a pasta',
        icon: EgIcons.folder,
        onSelected: open,
      ),
    if (widget.onOpenInEditor case final open?)
      MenuItem('Abrir no VS Code', icon: EgIcons.code, onSelected: open),
    if (widget.onWorktree case final worktree?)
      MenuItem(
        'Branch e worktree…',
        icon: EgIcons.worktree,
        onSelected: worktree,
      ),
    if (widget.onConfigure case final configure?)
      MenuItem('Editar…', icon: EgIcons.edit, onSelected: configure),
    if (widget.onAutoName case final toggle?)
      MenuItem(
        'Nomear automaticamente',
        icon: EgIcons.edit,
        checked: widget.autoName,
        onSelected: toggle,
      ),
    const MenuSeparator(),
    MenuItem(
      'Fechar terminal',
      icon: EgIcons.x,
      danger: true,
      onSelected: widget.onClose,
    ),
  ];

  /// O botão direito no cabeçalho, e só nele: o corpo é do terminal e da
  /// página, cada um com o menu dele.
  void _headerMenu(Offset position) {
    if (!_isTerminal) return;
    showMenu(
      context,
      anchor: position & Size.zero,
      width: _MoreButton.menuWidth,
      items: _actions(),
    );
  }

  /// Arrastar pelo cabeçalho move o nó no espaço do canvas. Listener cru, e não
  /// `GestureDetector`: o ⌥ panorâmica por cima do nó, e quem decide isso lê o
  /// modificador do próprio evento — não há "tecla pressionada" para grudar.
  ///
  /// A camada de arrasto fica ATRÁS do conteúdo, e não em volta: o Listener de um
  /// ancestral veria também o gesto dos controles da faixa (o slider arrastaria o
  /// card junto). Atrás, só o que nenhum controle pegou chega nela.
  Widget _header(EgeonColors c) {
    return MouseRegion(
      // Seta onde se arrasta (ADR-048): a mão é de quem responde a clique.
      cursor: SystemMouseCursors.basic,
      child: Stack(
        children: [
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                if (e.buttons == kSecondaryButton) {
                  _headerMenu(e.position);
                  return;
                }
                if (e.buttons != kPrimaryButton ||
                    HardwareKeyboard.instance.isAltPressed) {
                  return;
                }
                setState(() => _dragging = true);
                widget.onDragStart(e.position);
              },
              onPointerMove: (e) {
                if (_dragging) widget.onDrag(e.position);
              },
              onPointerUp: (_) => _endDrag(),
              onPointerCancel: (_) => _endDrag(),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _isAgent
                      ? _agentColor(c).withValues(alpha: 0.1)
                      : null,
                  border: _isTerminal
                      ? null
                      : Border(bottom: BorderSide(color: c.lineSubtle)),
                ),
              ),
            ),
          ),
          if (_isTerminal)
            Positioned(
              left: 14,
              right: 10,
              top: 12,
              height: 41,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _terminalTitles(c)),
                  const SizedBox(width: 12),
                  _MoreButton(items: _actions),
                ],
              ),
            )
          else
            Positioned(
              left: 14,
              right: 8,
              top: 0,
              height: _headerHeight,
              child: Row(
                children: [
                  Expanded(child: _titles(c)),
                  _HeaderButton(
                    key: const ValueKey('card-close'),
                    icon: EgIcons.x,
                    tooltip: 'Remover nó',
                    onTap: widget.onClose,
                  ),
                ],
              ),
            ),
          if (widget.accessory != null)
            Positioned(
              left: 8,
              right: 10,
              top: _headerHeight,
              height: 24,
              child: widget.accessory!,
            ),
        ],
      ),
    );
  }

  Widget _title(EgeonColors c, double size, double height) => _passive(
    widget.titleTooltip,
    TypedText(
      widget.title,
      key: const ValueKey('card-title'),
      typing: widget.autoName,
      style: EgeonType.label.copyWith(
        fontSize: size,
        height: height / size,
        fontWeight: FontWeight.w600,
        color: c.textPrimary,
        decoration: TextDecoration.none,
      ),
    ),
  );

  /// O cabeçalho do terminal: quem é, o que é e o que está fazendo.
  Widget _terminalTitles(EgeonColors c) {
    final color = _agentColor(c);
    final detail = widget.activity.detail;
    final grey = EgeonType.caption.copyWith(
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      color: c.textMuted,
      decoration: TextDecoration.none,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IgnorePointer(
          child: CardAvatar(
            sprite: _isAgent ? widget.avatar : null,
            status: cardStatus(widget.activity),
            color: color,
            maestro: _isMaestro,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 19,
                  child: Row(
                    children: [
                      Flexible(child: _nameAndDescription(c, grey)),
                      if (_isMaestro)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: _maestroTag(color),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                SizedBox(
                  height: 20,
                  child: Row(
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: box.maxWidth),
                        child: CardStatusPill(
                          activity: widget.activity,
                          onRetry: _isAgent ? widget.onRetry : null,
                        ),
                      ),
                      if (detail.isNotEmpty)
                        Flexible(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: _passive(
                              detail,
                              Text(
                                detail,
                                key: const ValueKey('card-detail'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: grey.copyWith(color: c.textSecondary),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// O nome não cede lugar à descrição: ela é que encolhe, até sumir.
  Widget _nameAndDescription(EgeonColors c, TextStyle style) => LayoutBuilder(
    builder: (context, box) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: box.maxWidth),
          child: _title(c, 14, 19),
        ),
        if (widget.description.isNotEmpty)
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: _passive(
                widget.description,
                Text(
                  widget.description,
                  key: const ValueKey('card-description'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _maestroTag(Color color) => Tooltip(
    message:
        'Maestro: monta o time, define quem fala com quem e aprova as '
        'permissões',
    child: IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(EgeonRadius.full),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          child: Text(
            'maestro',
            style: EgeonType.caption.copyWith(
              color: color,
              fontSize: 11,
              height: 18 / 11,
              letterSpacing: 0,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    ),
  );

  /// O cabeçalho de web e fila: ícone, nome e subtítulo.
  Widget _titles(EgeonColors c) {
    final lead = widget.kind == NodeKind.queue
        // A fila não tem estado de terminal: só o ícone da lista (14).
        ? EgIcon(
            _kindIcon(widget.kind),
            size: EgIconSize.sm,
            color: c.textSecondary,
          )
        : Stack(
            clipBehavior: Clip.none,
            children: [
              EgIcon(_kindIcon(widget.kind), color: c.textSecondary),
              Positioned(
                right: -3,
                bottom: -3,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: c.graphite, spreadRadius: 2)],
                  ),
                  child: StatusDot(
                    cardStatus(widget.activity),
                    size: StatusDotSize.sm,
                    animated: true,
                  ),
                ),
              ),
            ],
          );
    return Row(
      children: [
        lead,
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [_title(c, 13, 18), CardSubtitle(widget.subtitle)],
          ),
        ),
      ],
    );
  }

  static EgIconData _kindIcon(NodeKind kind) => switch (kind) {
    NodeKind.shell => EgIcons.terminal,
    NodeKind.agent => EgIcons.agent,
    NodeKind.web => EgIcons.globe,
    NodeKind.queue => EgIcons.queue,
  };

  /// Texto do cabeçalho: não pega gesto (o arrasto do card passa por ele), mas
  /// mostra a dica se houver.
  Widget _passive(String? tooltip, Widget text) => switch (tooltip) {
    final message? when message.isNotEmpty => Tooltip(
      message: message,
      child: IgnorePointer(child: text),
    ),
    _ => IgnorePointer(child: text),
  };

  void _endDrag() {
    if (!_dragging) return;
    setState(() => _dragging = false);
    widget.onDragEnd();
  }

  Widget _grip(EgeonColors c) => MouseRegion(
    cursor: SystemMouseCursors.precise,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerMove: (e) {
        if (e.buttons == kPrimaryButton) widget.onResize(e.delta);
      },
      onPointerUp: (_) => widget.onResizeEnd(),
      onPointerCancel: (_) => widget.onResizeEnd(),
      child: CustomPaint(painter: _GripPainter(c.textDisabled)),
    ),
  );
}

class _GripPainter extends CustomPainter {
  _GripPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var offset = 4.0; offset <= 12; offset += 4) {
      canvas.drawLine(
        Offset(size.width - offset, size.height - 2),
        Offset(size.width - 2, size.height - offset),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_GripPainter old) => old.color != color;
}

/// O ⋯ do terminal: abre as ações dele e fica aceso enquanto o menu está
/// aberto.
class _MoreButton extends StatefulWidget {
  const _MoreButton({required this.items});

  final List<MenuElement> Function() items;

  static const menuWidth = 260.0;

  @override
  State<_MoreButton> createState() => _MoreButtonState();
}

class _MoreButtonState extends State<_MoreButton> {
  var _open = false;

  void _show() {
    setState(() => _open = true);
    showMenu(
      context,
      anchor: globalRectOf(context),
      placement: PopoverPlacement.bottomEnd,
      width: _MoreButton.menuWidth,
      items: widget.items(),
      onClosed: () {
        if (mounted) setState(() => _open = false);
      },
    );
  }

  @override
  Widget build(BuildContext context) => _HeaderButton(
    key: const ValueKey('card-more'),
    icon: EgIcons.more,
    tooltip: 'Mais ações',
    active: _open,
    onTap: _show,
  );
}

/// Um botão do cabeçalho (`.nb` do DS): 26, raio 6, ícone de 14 em `textMuted`
/// que acende no hover.
class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    super.key,
  });

  /// O menu dele está aberto.
  final bool active;

  final EgIconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onPressed: onTap,
        semanticLabel: tooltip,
        builder: (context, s) {
          final lit = s.hovered || active;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: s.pressed
                  ? c.steelActive
                  : lit
                  ? c.steel
                  : null,
              borderRadius: BorderRadius.circular(6),
            ),
            child: SizedBox(
              width: 26,
              height: 26,
              child: Center(
                child: EgIcon(
                  icon,
                  size: EgIconSize.sm,
                  color: lit || s.pressed ? c.textPrimary : c.textMuted,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// O `+` na borda direita do terminal, como no n8n: diz que dali sai conexão, e
/// é de onde você arrasta para criar uma.
class _Port extends StatefulWidget {
  const _Port({
    required this.onDrag,
    required this.onRelease,
    required this.onCancel,
    super.key,
  });

  final VoidCallback onCancel;
  final ValueChanged<Offset> onDrag;
  final ValueChanged<Offset> onRelease;

  @override
  State<_Port> createState() => _PortState();
}

class _PortState extends State<_Port> {
  var _hovering = false;
  var _dragging = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovering || _dragging;
    final c = context.eg;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: Listener(
        key: const ValueKey('card-port'),
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (e.buttons == kPrimaryButton) setState(() => _dragging = true);
        },
        onPointerMove: (e) {
          if (_dragging) widget.onDrag(e.position);
        },
        onPointerUp: (e) {
          if (!_dragging) return;
          setState(() => _dragging = false);
          widget.onRelease(e.position);
        },
        onPointerCancel: (e) {
          if (!_dragging) return;
          setState(() => _dragging = false);
          // Avisa quem desenha a linha tracejada: sem isto ela fica presa.
          widget.onCancel();
        },
        child: CustomPaint(
          painter: _PortPainter(
            active: active,
            fill: active ? c.accent : c.steelActive,
            plus: active ? c.onAccent : c.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _PortPainter extends CustomPainter {
  _PortPainter({required this.active, required this.fill, required this.plus});

  final bool active;
  final Color fill;
  final Color plus;

  @override
  void paint(Canvas canvas, Size size) {
    final circle = (Offset.zero & size).deflate(2);
    canvas.drawOval(circle, Paint()..color = fill);
    final inset = circle.deflate(4);
    canvas.drawPath(
      Path()
        ..moveTo(inset.left, inset.center.dy)
        ..lineTo(inset.right, inset.center.dy)
        ..moveTo(inset.center.dx, inset.top)
        ..lineTo(inset.center.dx, inset.bottom),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = plus,
    );
  }

  @override
  bool shouldRepaint(_PortPainter old) =>
      old.active != active || old.fill != fill || old.plus != plus;
}

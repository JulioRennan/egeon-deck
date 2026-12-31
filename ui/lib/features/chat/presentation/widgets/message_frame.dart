import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';
import 'chat_face.dart';

/// O vão e a coluna de uma linha da conversa: a coluna de 760 centrada com 32 de
/// respiro, 18 entre mensagens e 4 entre as peças de uma mesma mensagem. A
/// primeira linha de uma mensagem abre o vão; as outras só encostam.
///
/// Dentro de um [BubbleSlice], a linha é uma fatia do balão do agente: o fundo
/// `carbon` corre de uma linha à outra (o vão entre as peças vira respiro
/// DENTRO do balão), a primeira leva o avatar e o bico em cima, a última fecha
/// embaixo — como num grupo de mensageiro.
class MessageFrame extends StatelessWidget {
  const MessageFrame({
    required this.child,
    required this.first,
    this.top,
    super.key,
  });

  final Widget child;
  final bool first;

  /// Sobrepõe o vão de cima (o cabeçalho cola nas peças de baixo com 8).
  final double? top;

  static const maxWidth = 760.0;
  static const side = 32.0;
  static const messageGap = 18.0;
  static const pieceGap = 4.0;

  /// O respiro do balão em cima e embaixo, e o a mais em volta de um código ou
  /// diff, que é uma caixa dentro dele.
  static const bubbleEdge = 10.0;
  static const boxGap = 6.0;

  static const corner = 14.0;

  /// Entre dois balões do mesmo turno.
  static const continuedGap = 4.0;

  /// O avatar e o vão até o balão.
  static const avatar = 40.0;
  static const avatarGap = 14.0;

  /// O balão: o mais largo, o mais estreito e o respiro dos lados.
  static const maxBubble = 600.0;
  static const minBubble = 180.0;
  static const bubbleSide = 14.0;

  @override
  Widget build(BuildContext context) {
    final slice = BubbleSlice.maybeOf(context);
    final gap = top ?? (first ? messageGap : pieceGap);
    Widget column(double top, Widget child) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: EdgeInsets.fromLTRB(side, top, side, 0),
          child: child,
        ),
      ),
    );
    if (slice == null) return column(gap, child);
    const corner = Radius.circular(MessageFrame.corner);
    final fill = context.eg.carbon;
    final opens = slice.first && !slice.continued;
    final box = BubbleCorner.wrap(
      context,
      fill,
      slice.first,
      DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.only(
            topLeft: slice.first && slice.continued ? corner : Radius.zero,
            topRight: slice.first ? corner : Radius.zero,
            bottomLeft: slice.last ? corner : Radius.zero,
            bottomRight: slice.last ? corner : Radius.zero,
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            14,
            slice.first ? bubbleEdge : gap,
            14,
            slice.last ? bubbleEdge : 0,
          ),
          child: child,
        ),
      ),
    );
    return column(
      slice.first ? (slice.continued ? continuedGap : messageGap) : 0,
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: avatar,
            // Mais alto que a primeira faixa do balão, o retrato passa por
            // fora dela: contando na altura, abriria um vão até a segunda.
            height: 0,
            child: opens && slice.who != null
                ? OverflowBox(
                    alignment: Alignment.topLeft,
                    minHeight: avatar,
                    maxHeight: avatar,
                    child: ChatFace(slice.who!, size: avatar),
                  )
                : null,
          ),
          const SizedBox(width: avatarGap),
          Expanded(
            child: _BubbleBox(
              width: slice.width ?? maxBubble,
              child: BubbleTail(
                show: opens,
                color: fill,
                child: slice.first
                    ? box
                    // Cada linha da lista é uma faixa do balão; em posição
                    // fracionária, duas faixas vizinhas deixavam uma costura
                    // fina entre elas. A de baixo sobe 1 px sobre a de cima.
                    : Stack(
                        clipBehavior: Clip.none,
                        children: [
                          box,
                          Positioned(
                            top: -1,
                            left: 0,
                            right: 0,
                            height: 1.5,
                            child: ColoredBox(color: fill),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A largura do balão, à esquerda do vão que sobra; sem espaço, encolhe.
class _BubbleBox extends StatelessWidget {
  const _BubbleBox({required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    heightFactor: 1,
    child: SizedBox(width: width, child: child),
  );
}

/// O bico do balão, como no mensageiro: o canto de cima reto e uma pontinha que
/// sai em curva para o lado de quem fala — à esquerda no agente, à direita em
/// você ([right]).
class BubbleTail extends StatelessWidget {
  const BubbleTail({
    required this.show,
    required this.color,
    required this.child,
    this.right = false,
    super.key,
  });

  final bool show;
  final Color color;
  final bool right;
  final Widget child;

  static const width = 8.0;
  static const height = 12.0;

  @override
  Widget build(BuildContext context) {
    if (!show) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: 0,
          left: right ? null : -width,
          right: right ? -width : null,
          child: CustomPaint(
            key: const ValueKey('bubble-tail'),
            size: const Size(width, height),
            painter: _TailPainter(color: color, right: right),
          ),
        ),
      ],
    );
  }
}

class _TailPainter extends CustomPainter {
  const _TailPainter({required this.color, required this.right});

  final Color color;
  final bool right;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // Desenhado para a esquerda; à direita, espelhado.
    if (right) {
      canvas
        ..translate(w, 0)
        ..scale(-1, 1);
    }
    final path = Path()
      ..moveTo(w + 0.5, 0)
      ..lineTo(1.6, 0)
      // A ponta arredondada, e a curva côncava que volta ao lado do balão.
      ..quadraticBezierTo(0, 0, 0.9, 1.5)
      ..quadraticBezierTo(w * 0.55, h * 0.5, w + 0.5, h)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TailPainter old) =>
      old.color != color || old.right != right;
}

/// Esta linha é uma fatia do balão de um agente. [first] e [last] são os da
/// bolha (mesma `messageKey`); [who] e [color] dão o avatar da primeira.
class BubbleSlice extends InheritedWidget {
  const BubbleSlice({
    required this.first,
    required this.last,
    required this.color,
    required super.child,
    this.who,
    this.width,
    this.continued = false,
    super.key,
  });

  final bool first;
  final bool last;

  /// Mais um balão do mesmo turno: encosta no anterior, sem avatar nem bico.
  final bool continued;
  final String? who;
  final Color color;

  /// A largura do balão ([bubbleWidth]); nula, a maior.
  final double? width;

  static BubbleSlice? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BubbleSlice>();

  @override
  bool updateShouldNotify(BubbleSlice old) =>
      first != old.first ||
      last != old.last ||
      continued != old.continued ||
      who != old.who ||
      width != old.width ||
      color != old.color;
}

/// A inicial do agente num círculo de 28, na cor da identidade dele sobre o
/// tom suave da mesma cor — a cor diz quem é, como no nome.
class ChatAvatar extends StatelessWidget {
  const ChatAvatar({
    required this.name,
    required this.color,
    this.size = MessageFrame.avatar,
    this.label,
    super.key,
  });

  final String name;
  final Color color;
  final double size;

  /// No lugar da inicial ("+3" no avatar da conversa da bancada).
  final String? label;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('chat-avatar'),
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color.withValues(alpha: 0.16),
    ),
    child: Text(
      label ?? (name.isEmpty ? '?' : name.characters.first.toUpperCase()),
      style: EgeonType.label.copyWith(
        fontSize: size * 0.46,
        fontWeight: FontWeight.w600,
        color: color,
        decoration: TextDecoration.none,
      ),
    ),
  );
}

/// O que vai no canto de cima, à direita, DENTRO do balão — a setinha ⌄ do
/// menu da mensagem, no hover, como no mensageiro. Só a primeira faixa do balão
/// desenha; [builder] recebe a cor do balão para o fundo da setinha cobrir o
/// texto embaixo.
class BubbleCorner extends InheritedWidget {
  const BubbleCorner({required this.builder, required super.child, super.key});

  final Widget Function(Color fill)? builder;

  static Widget wrap(BuildContext context, Color fill, bool first, Widget box) {
    final corner = first
        ? context.dependOnInheritedWidgetOfExactType<BubbleCorner>()
        : null;
    if (corner == null) return box;
    // A pilha fica mesmo sem a setinha: pô-la só no hover remontaria o texto
    // do balão, e a seleção dele se perderia.
    return Stack(
      fit: StackFit.passthrough,
      children: [
        box,
        if (corner.builder case final builder?)
          Positioned(top: 4, right: 4, child: builder(fill)),
      ],
    );
  }

  @override
  bool updateShouldNotify(BubbleCorner old) => builder != old.builder;
}

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/motion.dart';
import '../../../../theme/egeon_tokens.dart';
import 'drawer_hover.dart';

/// A gaveta de bancadas: a barra lateral aberta a partir do trilho, num painel
/// de vidro que flutua sobre o canvas, em 200 ms (sem animação com movimento
/// reduzido). Aberta pelo clique, fica até você fechar: no botão do trilho, no
/// de recolher do cabeçalho, com ⌘/ ou com Esc (com o foco nela). Clicar fora
/// não fecha, para dar para mexer no canvas com ela à vista.
class BenchDrawer extends StatefulWidget {
  const BenchDrawer({
    required this.open,
    required this.onClose,
    required this.child,
    this.hover,
    super.key,
  });

  final bool open;
  final VoidCallback onClose;

  /// O que a gaveta guarda: a barra lateral.
  final Widget child;

  /// O mouse dentro da gaveta a mantém aberta quando foi ele quem a abriu.
  final DrawerHover? hover;

  static const width = 340.0;

  @override
  State<BenchDrawer> createState() => _BenchDrawerState();
}

class _BenchDrawerState extends State<BenchDrawer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: EgeonMotion.base,
    value: widget.open ? 1 : 0,
  );

  /// O foco da gaveta: entra nela ao abrir, e é por ele que o Esc chega.
  final _focus = FocusNode(debugLabel: 'gaveta de bancadas');

  @override
  void didUpdateWidget(BenchDrawer old) {
    super.didUpdateWidget(old);
    if (widget.open == old.open) return;
    // Movimento reduzido: troca direta.
    _controller.duration = egDuration(context, EgeonMotion.base);
    if (widget.open) {
      _controller.forward();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.open) _focus.requestFocus();
      });
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Um só corpo, do começo ao fim da animação: a barra lateral dentro dele
    // tem chaves globais e não pode existir duas vezes.
    return AnimatedBuilder(
      animation: _controller,
      child: _Body(onClose: widget.onClose, focus: _focus, child: widget.child),
      builder: (context, body) {
        if (_controller.isDismissed) return const SizedBox.shrink();
        final t =
            (widget.open ? EgeonMotion.easeStandard : EgeonMotion.easeExit)
                .transform(_controller.value);
        // Só desliza, sem esmaecer: o vidro (BackdropFilter) dentro de um
        // Opacity é refeito a cada quadro e pisca. A gaveta sai de trás do
        // trilho, recortada na sua faixa.
        return IgnorePointer(
          ignoring: !widget.open,
          child: ClipRect(
            clipper: const _LeftEdge(),
            child: FractionalTranslation(
              translation: Offset(-(1 - t), 0),
              child: DrawerHoverRegion(hover: widget.hover, child: body!),
            ),
          ),
        );
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.onClose,
    required this.focus,
    required this.child,
  });

  final FocusNode focus;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Sem título nem fechar: o cabeçalho é o da barra lateral, numa linha só
    // (abas, buscar, filtrar, novo e recolher).
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
      child: Focus(
        focusNode: focus,
        child: GlassSurface(child: child),
      ),
    );
  }
}

/// Recorta só a borda esquerda, de onde a gaveta sai: a sombra do vidro passa
/// do lado e embaixo, e a gaveta parece solta sobre o canvas, não colada nele.
class _LeftEdge extends CustomClipper<Rect> {
  const _LeftEdge();

  /// Mais que o desfoque e o deslocamento da sombra do vidro.
  static const _room = 64.0;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -_room, size.width + _room, size.height + _room);

  @override
  bool shouldReclip(_LeftEdge oldClipper) => false;
}

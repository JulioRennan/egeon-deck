part of 'markdown_reader.dart';

/// Um bloco que o agente acabou de escrever (decisão 100): entra com fade e
/// uma leve subida, sobre um fundo de destaque que some aos poucos. Cada
/// [stamp] novo recomeça a chegada; nulo, o bloco fica parado como está.
///
/// A árvore é a mesma com ou sem chegada: trocar a forma recriaria o bloco
/// e perderia a seleção dele.
class _Arrival extends StatefulWidget {
  const _Arrival({
    required this.stamp,
    required this.onSettled,
    required this.child,
  });

  final int? stamp;

  /// A chegada [stamp] acabou, ou o bloco saiu da tela antes: ao voltar, ele
  /// não entra de novo.
  final ValueChanged<int> onSettled;
  final Widget child;

  @override
  State<_Arrival> createState() => _ArrivalState();
}

class _ArrivalState extends State<_Arrival>
    with SingleTickerProviderStateMixin {
  /// Só o bloco que chega tem relógio: a leitura parada não tem nenhum.
  AnimationController? _clock;
  int? _running;

  @override
  void initState() {
    super.initState();
    _start(widget.stamp);
  }

  @override
  void didUpdateWidget(_Arrival old) {
    super.didUpdateWidget(old);
    if (widget.stamp != old.stamp) _start(widget.stamp);
  }

  void _start(int? stamp) {
    if (stamp == null || stamp == _running) return;
    _running = stamp;
    final clock = _clock ??= AnimationController(
      vsync: this,
      duration: EgeonMotion.arrivalGlow,
      // Com menos movimento, a entrada some, mas o destaque dura o mesmo.
      animationBehavior: AnimationBehavior.preserve,
    )..addStatusListener(_ended);
    clock.forward(from: 0);
  }

  void _ended(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _settle();
  }

  void _settle() {
    final stamp = _running;
    if (stamp == null) return;
    _running = null;
    widget.onSettled(stamp);
  }

  @override
  void dispose() {
    _settle();
    _clock?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glow = context.eg.previewArrival;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final clock = _clock ?? kAlwaysCompleteAnimation;
    final enterShare =
        EgeonMotion.arrive.inMicroseconds /
        EgeonMotion.arrivalGlow.inMicroseconds;
    return AnimatedBuilder(
      animation: clock,
      builder: (context, child) {
        final t = clock.value;
        final enter = still
            ? 1.0
            : EgeonMotion.arriveCurve.transform((t / enterShare).clamp(0, 1));
        final fading = 1 - EgeonMotion.arrivalGlowCurve.transform(t);
        final bleed = EgeonPreviewSize.arrivalBleed;
        return Opacity(
          opacity: enter,
          child: Transform.translate(
            offset: Offset(0, EgeonPreviewSize.arrivalRise * (1 - enter)),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: -bleed.left,
                  top: -bleed.top,
                  right: -bleed.right,
                  bottom: -bleed.bottom,
                  child: DecoratedBox(
                    key: const ValueKey('preview-arrival'),
                    decoration: BoxDecoration(
                      color: glow.withValues(alpha: glow.a * fading),
                      borderRadius: BorderRadius.circular(EgeonRadius.sm),
                    ),
                  ),
                ),
                child!,
              ],
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/identity.dart';
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/eg/workbench_clock.dart' as eg;
import '../../../../core/domain/entities/workbench_clock.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/usage_view.dart';
import '../cubit/usage_cubit.dart';
import 'rolling_text.dart';
import 'usage_panel.dart';

/// O consumo no canto (U1): numa peça de vidro, o cronômetro da bancada
/// (martelo e mão) e o custo; o clique abre o painel embaixo, e o chip fica
/// marcado enquanto ele está aberto. Sem painel do core, não abre.
class UsageChip extends StatefulWidget {
  const UsageChip({
    this.clock,
    this.onReset,
    this.identity,
    this.flat = false,
    super.key,
  });

  /// Na faixa de cima (modo chat): sem o vidro em volta, só os valores e as
  /// divisórias entre eles.
  final bool flat;

  /// A identidade (cor) da bancada, no nome do painel.
  final Identity? identity;

  /// Os tempos da bancada; ausente até ela ter rodado.
  final WorkbenchClock? clock;
  final VoidCallback? onReset;

  /// 46 de altura: 36 do botão e 5 de respiro de cada lado.
  static const height = 46.0;

  @override
  State<UsageChip> createState() => _UsageChipState();
}

class _UsageChipState extends State<UsageChip> {
  final _box = GlobalKey();
  final _glass = GlobalKey();
  Layer? _layer;

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _layer?.close();
    super.dispose();
  }

  void _toggle(UsageView view) {
    if (_layer?.isOpen ?? false) {
      _layer!.close();
      return;
    }
    final panel = view.panel;
    if (panel == null) return;
    // O painel nasce 8 abaixo do chip inteiro, não só do botão de dentro.
    final box = _glass.currentContext!.findRenderObject()! as RenderBox;
    setState(() {});
    _layer = showPopover(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      placement: PopoverPlacement.bottomEnd,
      width: UsagePanel.width,
      padding: EdgeInsets.zero,
      radius: 16,
      gap: 8,
      onClosed: () {
        if (mounted && !_disposed) setState(() {});
      },
      builder: (context, close) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: (MediaQuery.sizeOf(context).height - 120).clamp(
            240.0,
            640.0,
          ),
        ),
        child: UsagePanel(
          panel: panel,
          clock: widget.clock,
          onReset: widget.onReset == null
              ? null
              : () {
                  close();
                  widget.onReset!();
                },
          onClose: close,
          headingColor: widget.identity?.color(context.eg),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<UsageCubit, UsageState>(
    builder: (context, state) {
      final view = switch (state) {
        UsageWaiting() => const UsageView(),
        UsageShown(:final view) => view,
      };
      final c = context.eg;
      final open = _layer?.isOpen ?? false;
      final clock = widget.clock;
      final Widget content = Tooltip(
        message: view.pill.tooltip ?? 'Consumo da bancada',
        child: Pressable(
          key: _box,
          onPressed: view.panel == null ? null : () => _toggle(view),
          semanticLabel: 'Consumo da bancada',
          builder: (context, s) => DecoratedBox(
            decoration: BoxDecoration(
              color: open
                  ? c.accentSoft
                  : s.hovered
                  ? EgeonColors.overlay4
                  : null,
              borderRadius: BorderRadius.circular(EgeonRadius.md),
            ),
            child: SizedBox(
              height: 36,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (clock != null) ...[
                      _LiveClock(clock),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 1,
                        height: 14,
                        child: ColoredBox(color: EgeonColors.overlay10),
                      ),
                      const SizedBox(width: 10),
                    ],
                    RollingText(
                      view.pill.text,
                      key: const ValueKey('usage-pill-text'),
                      style: EgeonType.monoMeta.copyWith(
                        color: c.textPrimary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(width: 10),
                    EgIcon(
                      EgIcons.chevronDown,
                      size: 12,
                      color: c.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      if (widget.flat) {
        return KeyedSubtree(key: _glass, child: content);
      }
      return GlassSurface(
        key: _glass,
        radius: EgeonRadius.xl,
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
        child: content,
      );
    },
  );
}

/// Os dois tempos do chip, contando sozinhos. O core manda o total só quando
/// a fase muda, dizendo quais estão correndo ([WorkbenchClock.ticking]); daí
/// em diante a conta do segundo a segundo é daqui, até o próximo total.
class _LiveClock extends StatefulWidget {
  const _LiveClock(this.clock);

  final WorkbenchClock clock;

  @override
  State<_LiveClock> createState() => _LiveClockState();
}

class _LiveClockState extends State<_LiveClock> {
  // Somado pelos tiques, e não por um Stopwatch: é o tempo que os timers
  // marcam, e o teste avança o mesmo relógio.
  var _extra = Duration.zero;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(_LiveClock old) {
    super.didUpdateWidget(old);
    // O `==` do relógio arredonda ao segundo: aqui vale qualquer entrega nova.
    if (!identical(old.clock, widget.clock)) {
      _extra = Duration.zero;
      _arm();
    }
  }

  /// Agenda a virada do próximo segundo inteiro da fase que corre: com o
  /// total em 10,6 s, o primeiro tique vem em 0,4 s, e não em 1 s.
  void _arm() {
    _timer?.cancel();
    _timer = null;
    final ticking = widget.clock.ticking;
    if (ticking.isEmpty) return;
    final ms = (_now(ticking.first) * 1000).round();
    final step = Duration(milliseconds: 1000 - ms % 1000);
    _timer = Timer(step, () {
      if (!mounted) return;
      setState(() => _extra += step);
      _arm();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  double _now(ClockPhase phase) {
    final base = widget.clock.of(phase);
    return widget.clock.ticking.contains(phase)
        ? base + _extra.inMilliseconds / 1000
        : base;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Phase(
          icon: EgIcons.hammer,
          tint: c.running,
          seconds: _now(ClockPhase.running),
        ),
        const SizedBox(width: 10),
        _Phase(
          icon: EgIcons.hand,
          tint: c.attention,
          seconds: _now(ClockPhase.waiting),
        ),
      ],
    );
  }
}

/// Um tempo do chip: ícone na cor da fase e o `mm:ss` em mono, com os
/// dígitos rolando. Só há dois (trabalhando e parado); o erro aparece no
/// painel, não aqui.
class _Phase extends StatelessWidget {
  const _Phase({required this.icon, required this.tint, required this.seconds});

  final EgIconData icon;
  final Color tint;
  final double seconds;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      EgIcon(icon, size: 13, color: tint),
      const SizedBox(width: 4),
      RollingText(
        eg.WorkbenchClock.format(Duration(seconds: seconds.floor())),
        style: EgeonType.monoMeta.copyWith(
          color: context.eg.textPrimary,
          decoration: TextDecoration.none,
        ),
      ),
    ],
  );
}

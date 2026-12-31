import 'dart:async';

import 'package:flutter/widgets.dart';

import '../cubit/access_cubit.dart';
import '../page/lock_page.dart';

/// O bloqueio por cima do app, e a passagem se abrindo quando ele libera.
class LockGate extends StatefulWidget {
  const LockGate({required this.state, required this.hidden, super.key});

  final AccessState state;

  /// O app não está na frente. O pedido de biometria também o tira de lá, então
  /// a passagem espera ele voltar para se abrir.
  final bool hidden;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate>
    with SingleTickerProviderStateMixin {
  late final _leaving =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2000),
        value: widget.state is AccessGranted ? 1 : 0,
      )..addStatusListener((status) {
        if (status.isCompleted) setState(() {});
      });

  /// O último estado trancado: é ele que se vê enquanto a passagem se abre.
  late AccessState _locked = widget.state;

  @override
  void didUpdateWidget(LockGate old) {
    super.didUpdateWidget(old);
    if (widget.state is! AccessGranted) {
      _locked = widget.state;
      _leaving.value = 0;
    } else if (_leaving.isAnimating && widget.hidden) {
      _leaving.value = 1;
    } else if (_leaving.isDismissed && !widget.hidden) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _leaving.value = 1;
      } else {
        unawaited(_leaving.forward());
      }
    }
  }

  @override
  void dispose() {
    _leaving.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _leaving.isCompleted
      ? const SizedBox.shrink()
      : GestureDetector(
          // Segura o toque: o app embaixo ainda não se vê. E quem tem pressa
          // toca e entra.
          behavior: HitTestBehavior.opaque,
          onTap: widget.state is AccessGranted
              ? () => _leaving.value = 1
              : null,
          child: AbsorbPointer(
            absorbing: widget.state is AccessGranted,
            child: LockPage(state: _locked, leaving: _leaving),
          ),
        );
}

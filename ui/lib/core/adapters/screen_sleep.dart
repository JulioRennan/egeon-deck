import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../commons/utils/wheel_smoother.dart';

/// O binding do app, com a roda do mouse em deslize ([WheelSmoother]) e a
/// trava da tela dormindo: enquanto a tela está
/// apagada, o app fica `hidden` e não pede quadro; ao acordar, espera
/// [wakeDelay] antes de voltar a desenhar.
///
/// No macOS, o Impeller derrubava o app no primeiro quadro depois de o Mac
/// acordar do sono profundo: a superfície da janela ainda não existia
/// (SIGSEGV em `impeller::Canvas::SetupRenderPass`). Pulso, giro e terminal
/// pedem quadro a noite toda; com a trava, nenhum sai até a tela estar pronta.
class EgeonBinding extends WidgetsFlutterBinding {
  EgeonBinding._();

  static EgeonBinding? _binding;

  static EgeonBinding ensureInitialized() => _binding ??= EgeonBinding._();

  late final gate = SleepGate(
    current: () => lifecycleState,
    apply: super.handleAppLifecycleStateChanged,
  );

  @override
  void handleAppLifecycleStateChanged(AppLifecycleState state) {
    if (gate.pass(state)) super.handleAppLifecycleStateChanged(state);
  }

  /// A roda do mouse desliza no app todo; o resto segue direto.
  late final _wheel = WheelSmoother(dispatch: super.handlePointerEvent);

  @override
  void handlePointerEvent(PointerEvent event) {
    if (!_wheel.handle(event)) super.handlePointerEvent(event);
  }
}

/// A trava em si, sem o binding: [pass] filtra o que o motor manda, [slept]
/// e [woke] vêm do runner.
class SleepGate {
  SleepGate({required this.current, required this.apply});

  static const wakeDelay = Duration(seconds: 2);

  final AppLifecycleState? Function() current;
  final void Function(AppLifecycleState) apply;

  bool _asleep = false;
  AppLifecycleState? _wanted;
  Timer? _waking;

  bool get asleep => _asleep;

  /// O motor manda `resumed` assim que a janela volta a aparecer: com a tela
  /// recém-ligada, é justo o quadro que caía. Fica guardado para depois.
  bool pass(AppLifecycleState state) {
    _wanted = state;
    return !_asleep;
  }

  void slept() {
    _waking?.cancel();
    if (_asleep) return;
    _wanted ??= current();
    _asleep = true;
    _walk(AppLifecycleState.hidden);
  }

  void woke() {
    _waking?.cancel();
    if (!_asleep) return;
    _waking = Timer(wakeDelay, () {
      _asleep = false;
      _walk(_wanted ?? AppLifecycleState.resumed);
    });
  }

  /// Passa pelos estados do meio: o `AppLifecycleListener` só aceita um passo
  /// de cada vez (resumed ↔ inactive ↔ hidden).
  void _walk(AppLifecycleState to) {
    const order = [
      AppLifecycleState.resumed,
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ];
    final now = current();
    final from = order.indexOf(now ?? AppLifecycleState.resumed);
    final target = order.indexOf(to);
    if (from < 0 || target < 0) {
      if (now != to) apply(to);
      return;
    }
    final step = target > from ? 1 : -1;
    for (var i = from + step; i != target + step; i += step) {
      apply(order[i]);
    }
  }
}

/// Os avisos de tela dormindo e acordando que o runner manda pelo canal
/// `egeon/screen` (`sleep`, `wake`).
abstract final class ScreenSleep {
  static const _channel = MethodChannel('egeon/screen');

  static void listen(EgeonBinding binding) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'sleep':
          binding.gate.slept();
        case 'wake':
          binding.gate.woke();
      }
    });
  }
}

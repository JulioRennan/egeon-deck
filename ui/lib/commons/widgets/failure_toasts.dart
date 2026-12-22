import 'dart:async';

import 'package:flutter/widgets.dart';

import 'eg/toast.dart';

/// Avisa cada comando que não deu certo, com o texto que o core mandou.
class FailureToasts<E> extends StatefulWidget {
  const FailureToasts({
    required this.failures,
    required this.refusal,
    required this.child,
    super.key,
  });

  final Stream<E> failures;

  /// O que o core disse; nulo, foi a conexão que caiu.
  final String? Function(E error) refusal;
  final Widget child;

  @override
  State<FailureToasts<E>> createState() => _FailureToastsState<E>();
}

class _FailureToastsState<E> extends State<FailureToasts<E>> {
  StreamSubscription<E>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = widget.failures.listen((error) {
      if (!mounted) return;
      showToast(
        context,
        tone: ToastTone.danger,
        title: 'Não deu certo',
        description:
            widget.refusal(error) ?? 'O app perdeu a conexão com o core.',
      );
    });
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

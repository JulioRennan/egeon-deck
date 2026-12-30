import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// O último valor de um tópico do computador; nulo até o primeiro chegar.
class FeedCubit<T extends Object> extends Cubit<T?> {
  FeedCubit(Stream<T> source) : super(null) {
    _subscription = source.listen(emit);
  }

  late final StreamSubscription<T> _subscription;

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}

/// Assina um tópico enquanto está na tela. Outro tópico pede outra `key`.
class Feed<T extends Object> extends StatelessWidget {
  const Feed({required this.open, required this.builder, super.key});

  final Stream<T> Function() open;
  final Widget Function(BuildContext context, T? value) builder;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => FeedCubit<T>(open()),
    child: BlocBuilder<FeedCubit<T>, T?>(builder: builder),
  );
}

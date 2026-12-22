import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

part 'canvas_arrivals_state.dart';

/// O realce dos cards que um template acabou de somar à bancada: some sozinho
/// ou no primeiro clique no canvas.
class CanvasArrivalsCubit extends Cubit<CanvasArrivalsState> {
  CanvasArrivalsCubit({this.shownFor = const Duration(seconds: 6)})
    : super(const NoArrivals());

  final Duration shownFor;
  Timer? _timer;

  void show(Iterable<String> nodes) {
    _timer?.cancel();
    emit(ArrivalsShown(nodes.toSet()));
    _timer = Timer(shownFor, clear);
  }

  void clear() {
    _timer?.cancel();
    if (state is ArrivalsShown) emit(const NoArrivals());
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}

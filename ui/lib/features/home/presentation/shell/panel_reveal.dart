import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/panel_reveal_cubit.dart';

/// A barra que, com o ponteiro em cima, mostra os cabeçalhos dos painéis da
/// bancada [benchId]; nula, não mostra nada.
class PanelReveal extends StatelessWidget {
  const PanelReveal({required this.benchId, required this.child, super.key});

  final String? benchId;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bench = benchId;
    if (bench == null) return child;
    final reveal = context.read<PanelRevealCubit>();
    return MouseRegion(
      opaque: false,
      onEnter: (_) => reveal.enterBar(bench),
      onExit: (_) => reveal.leaveBar(),
      child: child,
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/duos_cubit.dart';

/// Conta ao core que a conversa de [duo] está à vista: montada e com o app na
/// frente. Quem está lendo não recebe notificação (decisão 151). Precisa de uma
/// chave por Duo.
class DuoInView extends StatefulWidget {
  const DuoInView({required this.duo, required this.child, super.key});

  final String duo;
  final Widget child;

  @override
  State<DuoInView> createState() => _DuoInViewState();
}

class _DuoInViewState extends State<DuoInView> {
  late final DuosCubit _duos = context.read<DuosCubit>();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _tell(WidgetsBinding.instance.lifecycleState);
    _lifecycle = AppLifecycleListener(onStateChange: _tell);
  }

  /// Nulo é o app que acabou de abrir e ainda não ouviu do sistema: na frente.
  void _tell(AppLifecycleState? state) {
    if (state == null || state == AppLifecycleState.resumed) {
      _duos.see(widget.duo);
    } else {
      _duos.unsee(widget.duo);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    if (!_duos.isClosed) _duos.unsee(widget.duo);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

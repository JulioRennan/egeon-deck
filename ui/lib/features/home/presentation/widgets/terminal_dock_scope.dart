import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/failure_toasts.dart';
import '../../../../core/adapters/injector.dart';

import 'package:egeon_client/features/canvas/domain/errors/canvas_error.dart';

import '../cubit/terminal_dock_cubit.dart';

/// O painel do terminal da bancada (decisão 94), acima da casca: o atalho e
/// a faixa no rodapé do chat ou dos arquivos mexem no mesmo. Só no chat e nos arquivos ([enabled]); o canvas já mostra os
/// terminais nos cards, e o mesmo pty com duas vistas teria dois donos de
/// tamanho.
class TerminalDockScope extends StatelessWidget {
  const TerminalDockScope({
    required this.workbenchId,
    required this.enabled,
    required this.child,
    super.key,
  });

  final String workbenchId;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey('terminal-dock-$workbenchId'),
    create: (_) => inject<TerminalDockCubit>(workbenchId),
    child: Builder(
      builder: (context) => CallbackShortcuts(
        bindings: {
          if (enabled)
            terminalPanelActivator: () =>
                context.read<TerminalDockCubit>().toggle(),
        },
        child: FailureToasts<CanvasError>(
          failures: context.read<TerminalDockCubit>().failures,
          refusal: (error) => switch (error) {
            CanvasRefused(:final message) => message,
            CanvasOffline() => null,
          },
          child: child,
        ),
      ),
    ),
  );
}

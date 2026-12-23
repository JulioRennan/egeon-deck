import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/failure_toasts.dart';
import '../../../../core/adapters/injector.dart';
import '../../../canvas/domain/errors/canvas_error.dart';
import '../cubit/terminal_dock_cubit.dart';

/// O painel do terminal da bancada (decisão 94), acima da casca: o atalho, o
/// botão da faixa de cima e o painel embaixo do chat ou dos arquivos são o
/// mesmo. Só no chat e nos arquivos ([enabled]); o canvas já mostra os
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

/// O botão que abre e fecha o painel do terminal: no topo da conversa ou, só
/// com os arquivos abertos, na faixa de cima.
class TerminalDockButton extends StatelessWidget {
  const TerminalDockButton({super.key});

  @override
  Widget build(BuildContext context) {
    final open = context.select(
      (TerminalDockCubit dock) => dock.state is! TerminalDockClosed,
    );
    return IconButton(
      key: const ValueKey('terminal-dock-button'),
      icon: EgIcons.terminal,
      tooltip: open ? 'Fechar o terminal' : 'Abrir o terminal',
      shortcut: terminalPanelShortcutLabel,
      compact: true,
      onPressed: context.read<TerminalDockCubit>().toggle,
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/dialog.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../domain/entities/remote_access.dart';
import '../cubit/remote_cubit.dart';

/// O celular no cabeçalho, só enquanto há um conectado: o nome na dica e, no
/// clique, desconectar.
class RemotePresence extends StatelessWidget {
  const RemotePresence({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<RemoteCubit, RemoteState>(
    builder: (context, state) {
      final connected = switch (state) {
        RemoteShown(:final access) => access.connected,
        RemoteWaiting() => const [],
      };
      if (connected.isEmpty) return const SizedBox.shrink();
      final cubit = context.read<RemoteCubit>();
      return Builder(
        builder: (context) => IconButton(
          key: const ValueKey('remote-presence'),
          icon: EgIcons.phone,
          tooltip: 'Conectado: ${connected.map((d) => d.name).join(', ')}',
          onPressed: () => showMenu(
            context,
            anchor: globalRectOf(context),
            placement: PopoverPlacement.bottomEnd,
            items: [
              for (final device in connected)
                MenuItem(
                  'Desconectar ${device.name}',
                  icon: EgIcons.x,
                  onSelected: () => cubit.disconnect(device.id),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// Pergunta na tela, onde quer que ela esteja, se o celular que leu o código
/// pode entrar. Se o pedido some antes da resposta, a pergunta some junto.
class RemoteDoor extends StatefulWidget {
  const RemoteDoor({required this.child, super.key});

  final Widget child;

  @override
  State<RemoteDoor> createState() => _RemoteDoorState();
}

class _RemoteDoorState extends State<RemoteDoor> {
  void Function([bool? accept])? _close;

  static String? _asking(RemoteState state) => switch (state) {
    RemoteShown(:final access) => access.pairing?.asking,
    RemoteWaiting() => null,
  };

  Future<void> _ask(BuildContext context, String name, String? replaces) async {
    final cubit = context.read<RemoteCubit>();
    final accept = await showEgDialog<bool>(
      context,
      // Sair clicando fora deixaria o celular esperando sem resposta.
      barrierDismissible: false,
      builder: (context, close) {
        _close = close;
        return Dialog(
          title: 'Parear com $name?',
          actions: [
            Button(
              key: const ValueKey('remote-refuse'),
              label: 'Recusar',
              onPressed: () => close(false),
            ),
            Button(
              key: const ValueKey('remote-accept'),
              label: 'Parear',
              kind: ButtonKind.primary,
              onPressed: () => close(true),
            ),
          ],
          child: Text(
            '${replaces == null ? '' : 'Ele já está pareado como “$replaces”: '
                      'a conexão nova substitui a antiga.\n\n'}'
            'Este celular vai ler as conversas, mandar mensagens aos agentes, '
            'responder pedidos de permissão e usar os terminais. Aceite só se é '
            'o seu e você acabou de ler o código.',
          ),
        );
      },
    );
    _close = null;
    if (accept != null) await cubit.confirm(accept: accept);
  }

  @override
  Widget build(BuildContext context) => BlocListener<RemoteCubit, RemoteState>(
    listenWhen: (a, b) => _asking(a) != _asking(b),
    listener: (context, state) {
      _close?.call();
      if (state case RemoteShown(
        access: RemoteAccess(
          pairing: RemotePairing(asking: final name?, :final replaces),
        ),
      )) {
        _ask(context, name, replaces);
      }
    },
    child: widget.child,
  );
}

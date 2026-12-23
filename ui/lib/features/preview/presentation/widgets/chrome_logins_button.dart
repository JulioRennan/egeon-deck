import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/time_ago.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/toast.dart';
import '../../../../commons/widgets/eg/tool_button.dart';
import '../../../../core/adapters/chrome_logins.dart';
import '../cubit/chrome_logins_cubit.dart';

/// O botão da prévia web que traz os logins de um perfil do Chrome e os mantém
/// em dia (decisão 121).
class ChromeLoginsButton extends StatelessWidget {
  const ChromeLoginsButton({required this.onImported, super.key});

  /// Os logins mudaram a pedido: a página aberta precisa recarregar.
  final VoidCallback onImported;

  static String _failure(ChromeFailure failure) => switch (failure) {
    ChromeFailure.keychain =>
      'O macOS não liberou a senha do Chrome. Tente de novo e clique em '
          '"Sempre permitir".',
    ChromeFailure.missing => 'O perfil do Chrome não foi encontrado neste Mac.',
    ChromeFailure.unreadable => 'Não deu para ler os cookies do Chrome.',
  };

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action, {
    required String done,
  }) async {
    final cubit = context.read<ChromeLoginsCubit>();
    await action();
    if (!context.mounted) return;
    final failure = cubit.state.failure;
    if (failure == null) onImported();
    showToast(
      context,
      tone: failure == null ? ToastTone.success : ToastTone.danger,
      title: failure == null ? done : 'Os logins não vieram',
      description: failure == null ? null : _failure(failure),
    );
  }

  Future<void> _open(BuildContext context) async {
    final cubit = context.read<ChromeLoginsCubit>();
    final profiles = await cubit.profiles();
    if (!context.mounted) return;
    final state = cubit.state;
    final current = switch (state) {
      ChromeLinked(:final directory) ||
      ChromePaused(:final directory) => directory,
      _ => null,
    };
    final box = context.findRenderObject()! as RenderBox;
    showMenu(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      placement: PopoverPlacement.bottomEnd,
      width: 320,
      items: [
        MenuHeader(switch (state) {
          ChromeLinked(failure: _?) => 'A sincronização com o Chrome parou',
          ChromeLinked(:final syncedAt) => [
            'Logins do Chrome',
            if (syncedAt != null) 'em dia ${timeAgo(syncedAt)}',
          ].join(' · '),
          ChromePaused() => 'Logins do Chrome · sem sincronizar',
          _ => 'Importar os logins do Chrome',
        }),
        if (profiles.isEmpty)
          const MenuItem('Nenhum perfil do Chrome neste Mac'),
        for (final p in profiles)
          MenuItem(
            p.name,
            desc: p.email.isEmpty ? null : p.email,
            checked: current == null ? null : p.directory == current,
            onSelected: () {
              // O macOS pode abrir a janela dele por cima: o aviso diz o que
              // escolher nela.
              showToast(
                context,
                tone: ToastTone.running,
                title: 'Trazendo os logins de ${p.name}',
                description:
                    'Se o macOS perguntar, clique em "Sempre permitir" para '
                    'sincronizar sozinho.',
                duration: const Duration(minutes: 1),
              );
              unawaited(
                _run(
                  context,
                  () => cubit.link(p),
                  done: 'Logins de ${p.name} na prévia',
                ),
              );
            },
          ),
        if (current != null) ...[
          const MenuSeparator(),
          if (state is ChromeLinked) ...[
            MenuItem(
              'Sincronizar agora',
              icon: EgIcons.refresh,
              onSelected: () => unawaited(
                _run(context, cubit.sync, done: 'Logins do Chrome em dia'),
              ),
            ),
            MenuItem(
              'Parar de sincronizar',
              icon: EgIcons.pause,
              onSelected: () => unawaited(cubit.unlink()),
            ),
          ],
          MenuItem(
            'Limpar logins importados',
            icon: EgIcons.broom,
            danger: true,
            onSelected: () => unawaited(
              _run(context, cubit.clear, done: 'Logins do Chrome removidos'),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ChromeLoginsCubit, ChromeLoginsState>(
        builder: (context, state) => ToolButton(
          key: const ValueKey('web-chrome'),
          icon: EgIcons.importLogins,
          tooltip: switch (state) {
            ChromeSyncing() => 'Trazendo os logins do Chrome…',
            ChromeLinked(failure: _?) => 'A sincronização com o Chrome parou',
            ChromeLinked(:final name) => 'Logins do Chrome: $name',
            _ => 'Importar logins do Chrome',
          },
          selected: state is ChromeLinked && state.failure == null,
          onPressed: state is ChromeSyncing
              ? null
              : () => unawaited(_open(context)),
        ),
      );
}

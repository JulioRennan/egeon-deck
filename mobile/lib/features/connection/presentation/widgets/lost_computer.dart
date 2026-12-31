import 'dart:async';

import 'package:egeon_ds/commons/utils/card_status.dart';
import 'package:egeon_ds/commons/widgets/eg/status.dart';
import 'package:egeon_ds/commons/widgets/moving_avatar.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/clock_text.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/panel.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/cubits/session_cubit.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../../core/domain/errors/remote_trouble.dart';

/// O computador saiu do ar: o que houve e as saídas. No ar, ou ainda na
/// primeira tentativa, mostra [orElse].
class LostComputer extends StatelessWidget {
  const LostComputer({this.orElse = const SizedBox.shrink(), super.key});

  final Widget orElse;

  @override
  Widget build(BuildContext context) => BlocBuilder<SessionCubit, SessionState>(
    builder: (context, state) => switch (state) {
      SessionPaired(online: false, :final computer, :final trouble?) => Padding(
        padding: EdgeInsets.fromLTRB(
          orElse is SizedBox ? 0 : 16,
          0,
          orElse is SizedBox ? 0 : 16,
          14,
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: _Lost(computer.name, trouble),
        ),
      ),
      _ => orElse,
    },
  );
}

/// Desfaz o pareamento, com confirmação, e volta à tela de conectar.
Future<void> changeComputer(BuildContext context, String name) async {
  final session = context.read<SessionCubit>();
  final navigator = Navigator.of(context);
  final sure = await confirm(
    context,
    title: 'Desconectar de $name?',
    text:
        'Para voltar, será preciso ler outro código. No computador, este '
        'celular continua na lista até você revogar.',
    action: 'Desconectar',
  );
  if (!sure) return;
  navigator.popUntil((route) => route.isFirst);
  await session.forget();
}

class _Lost extends StatelessWidget {
  const _Lost(this.name, this.trouble);

  final String name;
  final RemoteTrouble trouble;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final away = trouble == RemoteTrouble.away;
    final seen = context.select<TeamCubit, DateTime?>((team) => team.state.at);
    return Semantics(
      liveRegion: true,
      child: Panel(
        key: const ValueKey('lost-computer'),
        edge: c.lineStrong,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stage(
              glow: c.textSecondary,
              at: const Offset(0.5, 0.9),
              strength: 0.14,
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Center(
                  child: ExcludeSemantics(
                    child: MovingAvatar(
                      'slime',
                      status: Status.idle,
                      tint: cardStatusColor(c, Status.idle),
                      size: 96,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    away ? 'Sem conexão com o $name' : trouble.title,
                    style: TouchType.bar,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      away
                          ? 'Veja se ele está ligado e com o Egeon aberto.'
                          : trouble.hint,
                      if (seen != null)
                        'O que aparece abaixo é das ${clockText(seen)}.',
                    ].join(' '),
                    style: TouchType.hint.copyWith(color: c.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (trouble != RemoteTrouble.revoked) ...[
                        Expanded(
                          flex: 1604,
                          child: TouchButton(
                            key: const ValueKey('retry'),
                            label: 'Tentar agora',
                            kind: TouchKind.primary,
                            padding: 8,
                            onPressed: context.read<SessionCubit>().retry,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        flex: 1556,
                        child: TouchButton(
                          key: const ValueKey('change-computer'),
                          label: 'Trocar computador',
                          padding: 4,
                          onPressed: () =>
                              unawaited(changeComputer(context, name)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

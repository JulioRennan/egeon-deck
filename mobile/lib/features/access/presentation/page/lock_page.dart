import 'package:egeon_ds/commons/widgets/eg/button.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_type.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/stage.dart';
import '../cubit/access_cubit.dart';
import '../widgets/gatekeeper.dart';

/// Por cima de tudo até o dono do celular se mostrar.
class LockPage extends StatelessWidget {
  const LockPage({
    required this.state,
    this.leaving = kAlwaysDismissedAnimation,
    super.key,
  });

  final AccessState state;

  /// De 0 a 1, a passagem se abrindo para o app que está embaixo.
  final Animation<double> leaving;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final noPassword = switch (state) {
      AccessLocked(:final noPassword) ||
      AccessAsking(:final noPassword) => noPassword,
      _ => false,
    };
    return FadeTransition(
      opacity: leaving.drive(
        Tween(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: const Interval(0.86, 1))),
      ),
      child: Screen(
        top: false,
        bottom: false,
        child: Stage(
          glow: c.accent,
          at: const Offset(0.5, 0.4),
          child: SafeArea(
            minimum: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: Gatekeeper(
                    asking: state is AccessAsking,
                    noPassword: noPassword,
                    leaving: leaving,
                  ),
                ),
                const SizedBox(height: 32),
                FadeTransition(
                  opacity: leaving.drive(
                    Tween(
                      begin: 1.0,
                      end: 0.0,
                    ).chain(CurveTween(curve: const Interval(0, 0.15))),
                  ),
                  child: _Words(state: state, noPassword: noPassword),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Words extends StatelessWidget {
  const _Words({required this.state, required this.noPassword});

  final AccessState state;
  final bool noPassword;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          noPassword ? 'Seu celular está sem senha' : 'Egeon bloqueado',
          textAlign: TextAlign.center,
          style: EgeonType.title.copyWith(color: c.textPrimary),
        ),
        const SizedBox(height: 8),
        Text(
          noPassword
              ? 'Daqui se manda no seu computador. Crie uma senha nos '
                    'Ajustes do celular e volte.'
              : 'Só você abre os seus terminais.',
          textAlign: TextAlign.center,
          style: EgeonType.body.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: 24),
        Button(
          key: const ValueKey('unlock'),
          label: noPassword ? 'Conferir de novo' : 'Desbloquear',
          icon: EgIcons.lock,
          kind: ButtonKind.primary,
          size: ButtonSize.lg,
          loading: state is AccessAsking,
          onPressed: context.read<AccessCubit>().unlock,
        ),
      ],
    );
  }
}

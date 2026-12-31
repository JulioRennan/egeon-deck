import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../core/cubits/session_cubit.dart';
import '../../../connection/presentation/widgets/lost_computer.dart';

/// Com que computador este celular fala, e por onde passa.
class ComputerPage extends StatelessWidget {
  const ComputerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Screen(
      child: BlocBuilder<SessionCubit, SessionState>(
        builder: (context, state) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state case SessionPaired(:final computer, :final online)) ...[
              ScreenBar(title: computer.name),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    const LostComputer(),
                    ...ruled(context, [
                      ListRow(
                        title: 'Estado',
                        trailing: Text(online ? 'Conectado' : 'Fora do ar'),
                      ),
                      ListRow(
                        title: 'Relay',
                        trailing: Text(
                          Uri.parse(computer.relay).authority,
                          style: TouchType.mono(13),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    Text(
                      'O que você escreve e lê aqui vai cifrado entre o celular '
                      'e o computador. O relay não lê, mas vê o seu endereço de '
                      'internet, quando você usa e quanto trafega.',
                      style: TouchType.small.copyWith(color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ] else
              const ScreenBar(title: 'Computador'),
          ],
        ),
      ),
    );
  }
}

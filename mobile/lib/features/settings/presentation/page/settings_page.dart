import 'dart:async';

import 'package:egeon_client/features/processes/domain/entities/processes_view.dart';
import 'package:egeon_client/features/processes/domain/errors/processes_error.dart';
import 'package:egeon_client/features/processes/domain/repository/processes_repository.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/navigation.dart';
import '../../../../commons/touch_icons.dart';
import '../../../../commons/widgets/controls.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/session_cubit.dart';
import '../../../../core/cubits/tab_cubit.dart';
import '../../../access/presentation/cubit/guard_cubit.dart';
import '../../../connection/presentation/widgets/lost_computer.dart';
import '../../../processes/presentation/page/processes_page.dart';
import 'computer_page.dart';

/// O computador, o que roda nele e o que este celular pede antes de permitir.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  ProcessesView? _processes;

  @override
  void initState() {
    super.initState();
    if (context.read<TabCubit>().state == AppTab.settings) unawaited(_count());
  }

  Future<void> _count() async {
    try {
      final view = await inject<ProcessesRepository>().list();
      if (mounted) setState(() => _processes = view);
    } on ProcessesError {
      // A linha fica sem o número; a tela de processos conta o porquê.
    }
  }

  String get _running => switch (_processes) {
    null => 'O que o Egeon tem aberto',
    final view => [
      '${view.rows.length} rodando',
      if (view.orphans == 1) '1 órfão',
      if (view.orphans > 1) '${view.orphans} órfãos',
    ].join(', '),
  };

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return BlocListener<TabCubit, AppTab>(
      listenWhen: (_, tab) => tab == AppTab.settings,
      listener: (_, _) => unawaited(_count()),
      child: BlocBuilder<SessionCubit, SessionState>(
        builder: (context, state) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TabHeader(title: 'Ajustes'),
            if (state case SessionPaired(:final computer, :final online))
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    const LostComputer(),
                    Section(
                      title: 'Computador',
                      children: ruled(context, [
                        ListRow(
                          key: const ValueKey('computer'),
                          semanticLabel: computer.name,
                          leading: EgIcon(
                            TouchIcons.laptop,
                            size: 20,
                            color: c.textSecondary,
                          ),
                          title: computer.name,
                          detail: online ? 'Conectado' : 'Fora do ar',
                          opens: true,
                          onPressed: () =>
                              unawaited(push(context, const ComputerPage())),
                        ),
                        ListRow(
                          key: const ValueKey('processes'),
                          semanticLabel: 'Processos',
                          leading: EgIcon(
                            EgIcons.cpu,
                            size: 20,
                            color: c.textSecondary,
                          ),
                          title: 'Processos',
                          detail: _running,
                          opens: true,
                          onPressed: () => unawaited(
                            push(
                              context,
                              ProcessesPage(computer: computer.name),
                            ),
                          ),
                        ),
                      ]).toList(),
                    ),
                    const SizedBox(height: 24),
                    Section(
                      title: 'Segurança',
                      children: [
                        BlocBuilder<GuardCubit, bool>(
                          builder: (context, on) => ToggleRow(
                            key: const ValueKey('guard'),
                            title: 'Pedir biometria para permitir',
                            detail: 'Antes de Permitir e Sempre',
                            on: on,
                            onChanged: (on) => unawaited(
                              context.read<GuardCubit>().set(on: on),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    TouchButton(
                      key: const ValueKey('forget'),
                      label: 'Desconectar este celular',
                      kind: TouchKind.danger,
                      onPressed: () =>
                          unawaited(changeComputer(context, computer.name)),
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

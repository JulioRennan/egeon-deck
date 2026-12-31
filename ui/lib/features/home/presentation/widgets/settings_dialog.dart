import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/dialog.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/toggle.dart';
import '../../../../commons/widgets/settings_row.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../assistant/domain/errors/assistant_error.dart';
import '../../../assistant/presentation/cubit/assistant_cubit.dart';
import '../../../assistant/presentation/widgets/assistant_fields.dart';
import '../../../remote/presentation/cubit/remote_cubit.dart';
import '../../../remote/presentation/widgets/remote_settings.dart';
import '../../../update/domain/entities/app_snapshot.dart';
import '../../../update/presentation/cubit/update_cubit.dart';
import '../../../usage/presentation/cubit/limits_cubit.dart';
import '../../../usage/presentation/widgets/account_panel.dart';
import '../../../voice/presentation/cubit/voice_words_cubit.dart';
import '../../../voice/presentation/widgets/voice_words_panel.dart';

enum SettingsSection {
  accounts('Provedores', EgIcons.dial, title: 'Provedores cadastrados'),
  assistant('IA do Egeon', EgIcons.star),
  remote('Acesso remoto', EgIcons.phone),
  voice('Voz', EgIcons.wave, title: 'Pronúncia da voz'),
  system('Sistema', EgIcons.sliders);

  const SettingsSection(this.label, this.icon, {String? title})
    : title = title ?? label;

  /// O nome na lateral, que é estreita.
  final String label;
  final String title;
  final EgIconData icon;
}

/// O menu da conversa por voz pede o dicionário de pronúncia. Sobe até a casca,
/// que é quem abre as Configurações, uma por vez.
class VoiceWordsRequested extends Notification {
  const VoiceWordsRequested();
}

/// As configurações do app (decisão 135). Cada troca vale na hora: não há
/// "Salvar".
Future<void> showSettings(
  BuildContext context,
  UpdateCubit updates,
  RemoteCubit remote, {
  SettingsSection section = SettingsSection.accounts,
}) => showEgDialog<void>(
  context,
  barrierColor: EgeonColors.settingsVeil,
  // Só o X fecha: um clique fora levaria o código de pareamento ou o que se
  // está digitando.
  barrierDismissible: false,
  builder: (_, close) => MultiBlocProvider(
    providers: [
      BlocProvider.value(value: updates),
      BlocProvider.value(value: remote),
      BlocProvider(create: (_) => inject<LimitsCubit>()),
      BlocProvider(create: (_) => inject<VoiceWordsCubit>()),
    ],
    child: SettingsPanel(section: section, onClose: close),
  ),
);

class SettingsPanel extends StatefulWidget {
  const SettingsPanel({
    required this.onClose,
    this.section = SettingsSection.accounts,
    super.key,
  });

  /// A que abre na frente.
  final SettingsSection section;

  final VoidCallback onClose;

  static const size = Size(920, 580);

  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  late var _section = widget.section;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final window = MediaQuery.sizeOf(context);
    final voice = context.watch<VoiceWordsCubit>().state is VoiceWordsShown;
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: 'Configurações',
      child: Container(
        width: math.min(
          SettingsPanel.size.width,
          window.width - 2 * EgeonSpace.s6,
        ),
        height: math.min(
          SettingsPanel.size.height,
          window.height - 2 * EgeonSpace.s6,
        ),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: c.graphite,
          borderRadius: BorderRadius.circular(EgeonRadius.window),
          boxShadow: EgeonShadow.settings,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 200,
              color: c.obsidian,
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: EgeonSpace.s4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: EgeonSpace.s05,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 2, 10, 12),
                    child: _Text('Configurações', color: c.textSecondary),
                  ),
                  for (final section in SettingsSection.values)
                    if (section != SettingsSection.voice || voice)
                      _NavRow(
                        section,
                        on: section == _section,
                        onTap: () => setState(() => _section = section),
                      ),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            EgeonSpace.s6,
                            EgeonSpace.s6,
                            EgeonSpace.s6,
                            0,
                          ),
                          child: Text(
                            _section.title,
                            style: EgeonType.title.copyWith(
                              fontSize: 18,
                              height: 24 / 18,
                              letterSpacing: 0,
                              color: c.textPrimary,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                        Expanded(
                          child: switch (_section) {
                            // Rola só a lista, por dentro.
                            SettingsSection.voice => const VoiceWordsPanel(),
                            SettingsSection.accounts => const _Scrolled(
                              _Accounts(),
                            ),
                            SettingsSection.assistant => _Scrolled(
                              BlocProvider(
                                create: (_) => inject<AssistantCubit>(),
                                child: const _Assistant(),
                              ),
                            ),
                            SettingsSection.remote => const _Scrolled(
                              RemoteSettings(),
                            ),
                            SettingsSection.system => const _Scrolled(
                              _System(),
                            ),
                          },
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    right: 18,
                    top: 18,
                    child: _Close(onPressed: widget.onClose),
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

class _Close extends StatelessWidget {
  const _Close({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Pressable(
    onPressed: onPressed,
    semanticLabel: 'Fechar',
    builder: (context, s) => Container(
      width: _NavRow.height,
      height: _NavRow.height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: s.hovered ? context.eg.carbon : null,
        borderRadius: BorderRadius.circular(EgeonRadius.md),
      ),
      child: const EgIcon(EgIcons.x, color: EgeonColors.option),
    ),
  );
}

/// O respiro fica dentro da rolagem: o recorte dela cortaria o contorno e a
/// sombra dos cartões.
class _Scrolled extends StatelessWidget {
  const _Scrolled(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(EgeonSpace.s6),
    child: child,
  );
}

class _NavRow extends StatelessWidget {
  const _NavRow(this.section, {required this.on, required this.onTap});

  final SettingsSection section;
  final bool on;
  final VoidCallback onTap;

  static const height = 34.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final color = on ? c.accent : EgeonColors.option;
    return Pressable(
      onPressed: onTap,
      showsFocus: true,
      semanticLabel: section.label,
      builder: (context, s) => Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: on
              ? c.accentSoft
              : s.hovered || s.focused
              ? c.carbon
              : null,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
        ),
        child: Row(
          spacing: 10,
          children: [
            EgIcon(section.icon, color: color),
            Expanded(
              child: Text(
                section.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: EgeonType.label.copyWith(
                  fontWeight: FontWeight.w400,
                  color: color,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Text extends StatelessWidget {
  const _Text(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: EgeonType.small.copyWith(
      color: color,
      decoration: TextDecoration.none,
    ),
  );
}

/// Uma opção de ligar e desligar.
class _Option extends StatelessWidget {
  const _Option(
    this.title,
    this.about, {
    required this.on,
    required this.onChanged,
  });

  final String title;
  final String about;
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SettingsRow(
    title,
    about: about,
    control: Semantics(
      label: title,
      child: Toggle(on: on, onChanged: onChanged, large: true),
    ),
  );
}

class _Accounts extends StatelessWidget {
  const _Accounts();

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final cubit = context.watch<LimitsCubit>();
    final now = DateTime.now();
    return switch (cubit.state) {
      LimitsUnknown() => _Text(
        'O uso de cada conta aparece aqui depois da primeira resposta de um '
        'agente do Claude.',
        color: c.textSecondary,
      ),
      LimitsShown(:final accounts, :final weekAlerts) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: EgeonSpace.s6,
        children: [
          Wrap(
            spacing: EgeonSpace.s4,
            runSpacing: EgeonSpace.s4,
            children: [
              for (final account in accounts) AccountPanel(account, now),
            ],
          ),
          _Option(
            'Avisar quando a semana passar de 80%',
            'Uma vez por semana, para cada conta.',
            on: weekAlerts,
            onChanged: (on) => cubit.setWeekAlerts(on: on),
          ),
        ],
      ),
    };
  }
}

class _Assistant extends StatelessWidget {
  const _Assistant();

  static String _message(AssistantError error) => switch (error) {
    AssistantRefused(:final message) => message,
    AssistantOffline() => 'Sem conexão com o core. Tente de novo.',
  };

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final cubit = context.watch<AssistantCubit>();
    final state = cubit.state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: EgeonSpace.s5,
      children: [
        ...switch (state) {
          AssistantLoading() => const <Widget>[],
          AssistantUnavailable(:final error) => [
            _Text(_message(error), color: c.danger),
          ],
          AssistantReady(:final settings) => [
            AssistantFields(settings: settings, onChanged: cubit.choose),
            if (state case AssistantNotSaved(:final error))
              _Text(_message(error), color: c.danger),
          ],
        },
      ],
    );
  }
}

class _System extends StatelessWidget {
  const _System();

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<UpdateCubit>();
    final app = switch (cubit.state) {
      UpdateWaiting() => const AppSnapshot(),
      UpdateShown(:final app) => app,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Option(
          'Atualizar automaticamente',
          'Baixa e instala quando sair versão nova.',
          on: app.update.auto,
          onChanged: (on) => cubit.setUpdateAuto(on: on),
        ),
        _Option(
          'Limpar processos órfãos',
          'Encerra o que sobrou de terminais já fechados.',
          on: app.reaperEnabled,
          onChanged: (on) => cubit.setReaperEnabled(on: on),
        ),
      ],
    );
  }
}

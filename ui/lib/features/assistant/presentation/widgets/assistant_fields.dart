import 'package:flutter/widgets.dart';

import 'package:egeon_client/commons/utils/account_name.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/settings_row.dart';
import '../../domain/entities/assistant_settings.dart';

/// Que CLI, conta e modelo o app usa por conta própria.
class AssistantFields extends StatelessWidget {
  const AssistantFields({
    required this.settings,
    required this.onChanged,
    super.key,
  });

  final AssistantSettings settings;
  final ValueChanged<AssistantChoice> onChanged;

  void _set(String agent, {String? config, String? model}) =>
      onChanged(AssistantChoice(agent: agent, config: config, model: model));

  /// `haiku` é um apelido e vira "Haiku"; `gpt-5-mini` é o nome de verdade.
  static String _model(String id) => RegExp(r'^[a-z]+$').hasMatch(id)
      ? id[0].toUpperCase() + id.substring(1)
      : id;

  @override
  Widget build(BuildContext context) {
    final choice = settings.choice;
    final clis = settings.clis;
    final cli = clis.where((c) => c.agent == choice?.agent).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsRow(
          'CLI',
          about: 'Escreve nomes e resumos das bancadas.',
          control: SettingsChoice<String?>(
            label: 'CLI',
            placeholder: clis.isEmpty ? 'Nenhum disponível' : 'Escolher',
            value: choice?.agent,
            options: [for (final c in clis) SettingsOption(c.agent, c.name)],
            // A conta e o modelo são de cada CLI: trocar volta ao padrão dele.
            onChanged: (agent) => _set(
              agent!,
              model: clis.firstWhere((c) => c.agent == agent).lightModel,
            ),
          ),
        ),
        if (choice != null && cli != null) ...[
          if (cli.configs.isNotEmpty)
            SettingsRow(
              'Conta',
              control: Tooltip(
                message:
                    'Trechos dos pedidos e da trilha das bancadas vão para '
                    'esta conta, e o consumo sai dela.',
                child: SettingsChoice<String?>(
                  label: 'Conta',
                  value: choice.config,
                  options: [
                    const SettingsOption(null, 'Padrão do CLI'),
                    for (final c in cli.configs)
                      SettingsOption(
                        c.path,
                        accountName(c.path),
                        desc: c.label,
                      ),
                  ],
                  onChanged: (config) =>
                      _set(choice.agent, config: config, model: choice.model),
                ),
              ),
            ),
          if (cli.models.isNotEmpty)
            SettingsRow(
              'Modelo',
              control: SettingsChoice<String?>(
                label: 'Modelo',
                value: choice.model,
                options: [
                  const SettingsOption(null, 'Padrão da conta'),
                  for (final m in cli.models)
                    SettingsOption(
                      m,
                      _model(m),
                      desc: m == cli.lightModel ? 'Leve, gasta pouco' : null,
                    ),
                ],
                onChanged: (model) =>
                    _set(choice.agent, config: choice.config, model: model),
              ),
            ),
        ],
      ],
    );
  }
}

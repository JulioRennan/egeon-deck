import 'package:egeon_client/commons/utils/effort_names.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/banner.dart';
import '../../../../commons/widgets/eg/select.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../node/agent/presentation/widgets/cli_cards.dart';
import '../../domain/entities/duo_agent.dart';
import 'duo_parts.dart';

/// O agente do Duo, ao criar e na configuração: o CLI, o modelo, o esforço e a
/// conta, como na tela de componente.
class DuoAgentFields extends StatelessWidget {
  const DuoAgentFields({
    required this.agent,
    required this.model,
    required this.effort,
    required this.config,
    required this.onModel,
    required this.onEffort,
    required this.onConfig,
    super.key,
  });

  final DuoAgentChoices agent;
  final String? model;
  final String? effort;
  final String? config;
  final ValueChanged<String?> onModel;
  final ValueChanged<String?> onEffort;
  final ValueChanged<String?> onConfig;

  @override
  Widget build(BuildContext context) {
    final screen = agent.screen;
    final fallback = screen.models.firstOrNull?.label ?? 'padrão do CLI';
    final mine = [
      for (final cli in agent.clis)
        if (cli.key == DuoAgentChoices.cli)
          CliChoice(key: cli.key, name: cli.name),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (mine.isEmpty)
          const NoticeBanner(
            tone: BannerTone.attention,
            child: Text(
              'O Duo usa o Claude Code, e ele não foi encontrado nesta '
              'máquina.',
            ),
          )
        else
          CliCards(
            clis: mine,
            selected: DuoAgentChoices.cli,
            onSelected: (_) {},
          ),
        const SizedBox(height: EgeonSpace.s2),
        Text(
          'Por enquanto ele trabalha só com o Claude Code, e abre as bancadas '
          'com ele também.',
          style: duoSmall(context),
        ),
        const SizedBox(height: EgeonSpace.s4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: EgeonSpace.s3,
          children: [
            Expanded(
              child: Select<String?>(
                key: const ValueKey('duo-form-model'),
                label: 'Modelo',
                placeholder: fallback,
                options: [
                  for (final m in screen.models) SelectOption(m.id, m.label),
                ],
                value: model,
                onChanged: screen.offersModel ? onModel : null,
              ),
            ),
            Expanded(
              child: Select<String?>(
                key: const ValueKey('duo-form-effort'),
                label: 'Esforço',
                placeholder: fallback,
                options: [
                  SelectOption(null, fallback),
                  for (final e in screen.efforts)
                    SelectOption(e, effortName(e)),
                ],
                value: effort,
                onChanged: screen.offersEffort ? onEffort : null,
              ),
            ),
          ],
        ),
        if (screen.offersConfig) ...[
          const SizedBox(height: EgeonSpace.s4),
          Select<String?>(
            key: const ValueKey('duo-form-config'),
            label: 'Conta',
            placeholder: 'usa a do sistema',
            mono: true,
            options: [
              for (final c in screen.configItems)
                SelectOption(c.value, c.title),
            ],
            value: config,
            onChanged: onConfig,
          ),
        ],
      ],
    );
  }
}

/// Um modelo só para um tipo de trabalho; sem escolha, o da conversa.
class DuoModelField extends StatelessWidget {
  const DuoModelField({
    required this.label,
    required this.agent,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;
  final DuoAgentChoices agent;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => Select<String?>(
    label: label,
    options: [
      const SelectOption(null, 'O mesmo da conversa'),
      for (final m in agent.screen.models)
        if (m.id != null) SelectOption(m.id, m.label),
    ],
    value: value,
    onChanged: agent.screen.offersModel ? onChanged : null,
  );
}

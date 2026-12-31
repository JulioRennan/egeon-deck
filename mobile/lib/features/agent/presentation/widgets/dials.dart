import 'package:egeon_client/commons/utils/effort_names.dart';
import 'package:egeon_client/features/node/agent/domain/entities/agent_status.dart';
import 'package:egeon_client/features/node/agent/domain/repository/agent_repository.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/controls.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';

/// O que se escolheu num dos dois; o valor nulo é o padrão do CLI.
typedef Dial = ({String? value});

/// O esforço em vigor, em palavras.
String effortText(AgentStatus status) {
  final dial = status.dial;
  final level = dial.levels.elementAtOrNull(dial.markIndex);
  if (level == null) return '—';
  return dial.auto ? '${effortName(level)}, auto' : effortName(level);
}

/// O modelo e o esforço de um agente, lado a lado.
class Dials extends StatelessWidget {
  const Dials({
    required this.status,
    required this.onModel,
    required this.onEffort,
    this.model,
    this.effort,
    super.key,
  });

  /// Nulo até o computador responder.
  final AgentStatus? status;

  /// O escolhido e ainda não aplicado; nulo, o que está em vigor.
  final Dial? model;
  final Dial? effort;
  final ValueChanged<String?> onModel;
  final ValueChanged<String?> onEffort;

  @override
  Widget build(BuildContext context) {
    final status = this.status;
    return ButtonRow([
      PickButton(
        key: const ValueKey('pick-model'),
        label: 'Modelo',
        value: switch (model) {
          null => status?.modelTitle ?? '…',
          (:final value) =>
            status?.models.where((m) => m.value == value).firstOrNull?.label ??
                value ??
                'padrão',
        },
        onPressed: status == null || !status.offersModel
            ? null
            : () => _pickModel(context, status),
      ),
      PickButton(
        key: const ValueKey('pick-effort'),
        label: 'Esforço',
        value: switch (effort) {
          null => status == null ? '…' : effortText(status),
          (value: null) => 'auto',
          (:final value?) => effortName(value),
        },
        onPressed: status == null || !status.dial.usable
            ? null
            : () => _pickEffort(context, status),
      ),
    ]);
  }

  // Na gaveta, "sem valor" é uma escolha, e fechar sem escolher é nulo.
  Future<void> _pickModel(BuildContext context, AgentStatus status) async {
    final now = status.models.where((m) => m.selected).firstOrNull;
    final picked = await pickOne<String>(
      context,
      title: 'Modelo',
      options: [
        for (final m in status.models)
          (value: m.value ?? '', label: m.label, detail: null),
      ],
      selected: model == null ? now?.value ?? '' : model!.value ?? '',
    );
    if (picked != null) onModel(picked.isEmpty ? null : picked);
  }

  Future<void> _pickEffort(BuildContext context, AgentStatus status) async {
    final dial = status.dial;
    final picked = await pickOne<String>(
      context,
      title: 'Esforço',
      options: [
        (value: '', label: 'auto', detail: 'O modelo decide'),
        for (final level in dial.levels)
          (value: level, label: effortName(level), detail: null),
      ],
      selected: effort == null
          ? dial.auto
                ? ''
                : dial.levels.elementAtOrNull(dial.markIndex)
          : effort!.value ?? '',
    );
    if (picked != null) onEffort(picked.isEmpty ? null : picked);
  }
}

/// Quanto do contexto está em uso e o limpar.
class ContextRow extends StatelessWidget {
  const ContextRow({
    required this.benchId,
    required this.agentId,
    required this.name,
    required this.status,
    super.key,
  });

  final String benchId;
  final String agentId;
  final String name;
  final AgentStatus? status;

  Future<void> _clear(BuildContext context) async {
    final sure = await confirm(
      context,
      title: 'Limpar o contexto de $name?',
      text: 'Ele esquece a conversa até aqui e começa do zero.',
      action: 'Limpar',
    );
    if (!sure || !context.mounted) return;
    await attempt(
      context,
      () => inject<AgentRepository>(benchId).clear(agentId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bars = ContextBars(percent: status?.context?.usedPercent);
    final clear = TouchButton(
      key: const ValueKey('clear-context'),
      label: 'Limpar contexto…',
      kind: TouchKind.ghost,
      padding: 0,
      style: TouchType.label,
      onPressed: status?.clearable ?? false ? () => _clear(context) : null,
    );
    return LayoutBuilder(
      builder: (context, box) =>
          // Lado a lado não cabem num celular estreito com letra grande.
          box.maxWidth < MediaQuery.textScalerOf(context).scale(280)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                bars,
                Align(alignment: Alignment.centerRight, child: clear),
              ],
            )
          : Row(
              children: [
                Expanded(child: bars),
                const SizedBox(width: 20),
                clear,
              ],
            ),
    );
  }
}

import 'dart:async';

import 'package:egeon_client/features/canvas/domain/repository/canvas_repository.dart';
import 'package:egeon_client/features/node/agent/domain/entities/agent_status.dart';
import 'package:egeon_client/features/node/agent/domain/repository/agent_repository.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import 'package:egeon_client/features/skills/domain/repository/skills_repository.dart';
import 'package:egeon_client/features/usage/domain/entities/usage_view.dart';
import 'package:egeon_client/features/usage/domain/repository/usage_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// O que a ficha de um agente mostra além de quem ele é. Nulo, ainda não veio.
class AgentSheet {
  const AgentSheet({this.status, this.skills, this.usage, this.cli});

  final AgentStatus? status;
  final SkillsBoard? skills;
  final List<UsageRow>? usage;

  /// A chave do CLI, para o logo.
  final String? cli;
}

/// Junta o modelo, o equipamento e o gasto de um agente enquanto a ficha está
/// na tela.
class AgentCubit extends Cubit<AgentSheet> {
  AgentCubit({
    required String bench,
    required String agent,
    required AgentRepository agents,
    required SkillsRepository skills,
    required UsageRepository usage,
    required CanvasRepository canvas,
  }) : super(const AgentSheet()) {
    _subscriptions = [
      agents.watch(agent).listen((status) => _tell(status: status)),
      skills.watch(bench).listen((board) => _tell(skills: board)),
      usage
          .watch(bench)
          .listen((view) => _tell(usage: view.panel?.agents ?? const [])),
      canvas.watch(bench).listen((snapshot) {
        for (final card in snapshot.cards) {
          if (card.id == agent) _tell(cli: card.cli);
        }
      }),
    ];
  }

  late final List<StreamSubscription<Object?>> _subscriptions;

  void _tell({
    AgentStatus? status,
    SkillsBoard? skills,
    List<UsageRow>? usage,
    String? cli,
  }) => emit(
    AgentSheet(
      status: status ?? state.status,
      skills: skills ?? state.skills,
      usage: usage ?? state.usage,
      cli: cli ?? state.cli,
    ),
  );

  @override
  Future<void> close() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}

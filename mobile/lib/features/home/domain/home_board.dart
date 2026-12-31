import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_thread.dart';
import 'package:egeon_client/features/chat/domain/entities/permission_request.dart';

import '../../../core/cubits/team_cubit.dart';

/// Um agente numa bancada, com o que ele quer ou desde quando trabalha.
class HomeAgent {
  const HomeAgent({
    required this.bench,
    required this.agent,
    this.request,
    this.since,
  });

  final OrgBench bench;
  final ChatParticipantInfo agent;

  /// O pedido em aberto; nulo em quem chama sem pedido (falhou, parou).
  final PermissionRequest? request;

  /// Desde quando espera ou trabalha; nulo se não se sabe.
  final DateTime? since;

  String get key => '${bench.id}/${agent.id}/${request?.id ?? ''}';
}

/// O Início: quem espera você, quem trabalha e quem terminou, de todas as
/// bancadas de pé.
class HomeBoard {
  const HomeBoard({
    this.waiting = const [],
    this.working = const [],
    this.finished = const [],
  });

  factory HomeBoard.of(TeamState team) {
    final waiting = <HomeAgent>[];
    final working = <HomeAgent>[];
    final finished = <HomeAgent>[];
    for (final bench in team.org?.workbenches ?? const <OrgBench>[]) {
      final thread = team.of(bench.id).thread;
      if (!bench.live || thread == null) continue;
      for (final agent in thread.participants) {
        if (!agent.isAgent) continue;
        final asks = thread.permissions.where((ask) => _asks(agent, ask));
        for (final ask in asks) {
          waiting.add(
            HomeAgent(
              bench: bench,
              agent: agent,
              request: ask,
              since: ask.openedAt,
            ),
          );
        }
        if (asks.isNotEmpty) continue;
        HomeAgent plain() => HomeAgent(
          bench: bench,
          agent: agent,
          since: turnStart(thread, agent.id),
        );
        if (agent.needsAttention && agent.activity != 'waiting') {
          waiting.add(plain());
        } else if (_busy.contains(agent.activity)) {
          working.add(plain());
        } else if (agent.activity == 'waiting') {
          finished.add(plain());
        }
      }
    }
    // O pedido mais novo no alto, no cartão grande; sem hora, no fim.
    waiting.sort((a, b) {
      final (from, to) = (a.since, b.since);
      if (a.request == null ||
          b.request == null ||
          from == null ||
          to == null) {
        return (a.request == null ? 1 : 0) - (b.request == null ? 1 : 0);
      }
      return to.compareTo(from);
    });
    return HomeBoard(waiting: waiting, working: working, finished: finished);
  }

  static const _busy = {'starting', 'working', 'retrying', 'background'};

  final List<HomeAgent> waiting;
  final List<HomeAgent> working;
  final List<HomeAgent> finished;

  static bool _asks(ChatParticipantInfo agent, PermissionRequest ask) =>
      ask.agent == agent.id || ask.address == agent.address;
}

/// Quando [agent] recebeu a última mensagem, sua ou de um vizinho: é o começo do
/// turno dele.
DateTime? turnStart(ChatThread thread, String agent) {
  for (final block in thread.blocks.reversed) {
    switch (block) {
      case PromptBlock(:final to, :final at) when to.id == agent:
        return at;
      case ConversationBlock(:final messages):
        for (final message in messages.reversed) {
          if (message.to == agent) return message.at;
        }
      default:
        break;
    }
  }
  return null;
}

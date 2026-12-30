import 'package:egeon_client/commons/utils/search_fold.dart';
import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/chat/domain/entities/bench_conversation.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';

import '../../../core/cubits/team_cubit.dart';

/// Uma conversa que casa com a busca.
class ConversationHit {
  const ConversationHit(this.bench, this.agent, this.says, this.at);

  final OrgBench bench;
  final ChatParticipantInfo agent;

  /// A linha a mostrar: a última fala, ou o estado.
  final String says;
  final DateTime? at;
}

/// O que a busca acha: bancadas pelo nome, projeto ou workspace, e conversas
/// pelo agente ou pelo que se disse por último.
class SearchHits {
  const SearchHits(this.benches, this.conversations);

  factory SearchHits.of(TeamState team, String query) {
    final org = team.org;
    if (org == null) return const SearchHits([], []);
    final wanted = searchFold(query);
    bool matches(Iterable<String?> texts) =>
        wanted.isEmpty ||
        texts.any((t) => t != null && searchFold(t).contains(wanted));
    final conversations = <ConversationHit>[];
    for (final bench in org.workbenches) {
      final thread = team.of(bench.id).thread;
      if (thread == null) continue;
      final agents = {for (final p in thread.participants) p.id: p};
      for (final talk in BenchConversation.listOf(thread)) {
        final agent = agents[talk.agent];
        if (agent == null) continue;
        final says = talk.ask ?? talk.last?.text ?? talk.status;
        if (matches([agent.title, says])) {
          conversations.add(ConversationHit(bench, agent, says, talk.last?.at));
        }
      }
    }
    return SearchHits([
      for (final bench in org.workbenches)
        if (matches([bench.name, placeOf(org, bench)])) bench,
    ], conversations);
  }

  final List<OrgBench> benches;
  final List<ConversationHit> conversations;

  bool get isEmpty => benches.isEmpty && conversations.isEmpty;
}

/// Onde a bancada mora: "Estúdio › loja". Nulo na sem projeto.
String? placeOf(Organization org, OrgBench bench) {
  final project = org.project(bench.project ?? '');
  if (project == null) return null;
  return [?org.workspaceOf(project.id)?.name, project.name].join(' › ');
}

/// Onde [query] aparece em [text], sem ligar para maiúscula nem acento; nulo se
/// não aparece.
({int start, int end})? whereIn(String text, String query) {
  final wanted = searchFold(query);
  if (wanted.isEmpty) return null;
  // `searchFold` apara as pontas: com espaço na frente as posições andariam.
  final lead = text.length - text.trimLeft().length;
  final at = searchFold(text).indexOf(wanted);
  if (at < 0) return null;
  final start = at + lead;
  final end = start + wanted.length;
  return end > text.length ? null : (start: start, end: end);
}

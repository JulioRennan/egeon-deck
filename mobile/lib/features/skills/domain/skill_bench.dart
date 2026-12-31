import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';

import '../../../core/cubits/team_cubit.dart';
import '../../benches/domain/bench_order.dart';

/// A bancada em que as skills da Biblioteca se vinculam: a mais recente de pé;
/// sem nenhuma, a primeira, que ainda assim mostra as skills guardadas.
OrgBench? skillBench(TeamState team) {
  final org = team.org;
  if (org == null) return null;
  return liveBenches(org).firstOrNull ?? org.workbenches.firstOrNull;
}

/// Os agentes de [bench], pelo id.
Map<String, ChatParticipantInfo> agentsOf(TeamState team, String bench) => {
  for (final p in team.of(bench).thread?.participants ?? const [])
    if (p.isAgent) p.id: p,
};

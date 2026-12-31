import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_thread.dart';

enum BenchTone { quiet, attention, success }

/// O que uma bancada diz de si numa linha: quem precisa de você, quem terminou,
/// quem trabalha. Os nomes vêm da conversa; sem ela, só os números.
({String text, BenchTone tone}) benchSays(OrgBench bench, ChatThread? thread) {
  if (bench.access case final access?) {
    return (text: access.message, tone: BenchTone.attention);
  }
  if (bench.busy case final busy?) return (text: busy, tone: BenchTone.quiet);
  if (!bench.live) return (text: 'Parada', tone: BenchTone.quiet);
  final activity = bench.activity;
  List<String> named(bool Function(ChatParticipantInfo) test) => [
    for (final agent in thread?.participants ?? const <ChatParticipantInfo>[])
      if (agent.isAgent && test(agent)) agent.title,
  ];
  if (activity.wantsAttention) {
    final who = named((a) => a.needsAttention && a.activity != 'waiting');
    return (
      text: switch (who) {
        [] => activity.label(activity.states.first),
        [final one] => '$one precisa de você',
        _ => '${joined(who)} precisam de você',
      },
      tone: BenchTone.attention,
    );
  }
  if (activity.done > 0) {
    final who = named((a) => a.activity == 'waiting');
    return (
      text: switch (who) {
        [] => 'Terminou',
        [final one] => '$one terminou',
        _ => '${joined(who)} terminaram',
      },
      tone: BenchTone.success,
    );
  }
  if (activity.isPreparing) {
    return (text: 'Preparando…', tone: BenchTone.quiet);
  }
  if (activity.isWorking) {
    final who = named((a) => a.isWorking);
    return (
      text: who.isEmpty ? 'Trabalhando' : '${joined(who)} trabalhando',
      tone: BenchTone.quiet,
    );
  }
  if (activity.background > 0) {
    return (text: 'Em segundo plano', tone: BenchTone.quiet);
  }
  return (
    text: switch (bench.agents) {
      0 => 'Sem agentes',
      1 => '1 agente, pronto',
      final n => '$n agentes, prontos',
    },
    tone: BenchTone.quiet,
  );
}

/// "front", "front e back", "front, back e mais 2".
String joined(List<String> names) => switch (names) {
  [final one] => one,
  [final a, final b] => '$a e $b',
  [final a, final b, ...final rest] => '$a, $b e mais ${rest.length}',
  _ => '',
};

/// O mesmo, de um computador que saiu do ar.
String inThePast(String says) => says
    .replaceFirst('precisa de você', 'precisava de você')
    .replaceFirst('precisam de você', 'precisavam de você');

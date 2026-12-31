import 'package:egeon_client/features/duo/domain/duo_order.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/doing.dart';
import '../../../../commons/navigation.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../core/cubits/duos_cubit.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../agent/presentation/page/agent_page.dart';
import '../../../bench/presentation/page/bench_page.dart';
import '../../../connection/presentation/widgets/lost_computer.dart';
import '../../../duo/presentation/page/duo_page.dart';
import '../../../duo/presentation/widgets/duo_ask_card.dart';
import '../../../duo/presentation/widgets/duo_heads.dart';
import '../../../search/presentation/page/search_page.dart';
import '../../../chat/presentation/answer_ask.dart';
import '../../domain/home_board.dart';
import '../widgets/ask_card.dart';
import '../widgets/finished_row.dart';
import '../widgets/working_card.dart';

/// O Início: quem espera você, quem trabalha e quem terminou.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<TeamCubit, TeamState>(
    builder: (context, team) {
      final duos = context.watch<DuosCubit>().state;
      final board = HomeBoard.of(team, duos);
      final waiting = board.calls;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TabHeader(
            title: switch (waiting) {
              0 when team.org == null => 'Início',
              0 => 'Tudo em dia',
              _ => '$waiting esperando você',
            },
            actions: [
              TouchIcon(
                EgIcons.search,
                key: const ValueKey('search'),
                label: 'Ir para bancada ou conversa',
                onPressed: () => push(context, const SearchPage()),
              ),
            ],
          ),
          if (duos != null && duos.duos.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: DuoHeads(
                duosInOrder(duos.duos),
                onOpen: (duo) => push(context, DuoPage(duo.id)),
              ),
            ),
          Expanded(
            child: team.org == null
                ? const LostComputer(orElse: Center(child: Spinner(size: 24)))
                : _Board(board, team),
          ),
        ],
      );
    },
  );
}

class _Board extends StatelessWidget {
  const _Board(this.board, this.team);

  final HomeBoard board;
  final TeamState team;

  void _open(BuildContext context, HomeAgent who, {bool sheet = false}) => push(
    context,
    sheet
        ? AgentPage(benchId: who.bench.id, agentId: who.agent.id)
        : BenchPage(benchId: who.bench.id, room: who.agent.id),
  );

  @override
  Widget build(BuildContext context) {
    final calm = board.calls == 0;
    if (calm && board.working.isEmpty && board.finished.isEmpty) {
      return ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: const [
          LostComputer(),
          EmptyNote(
            title: 'Ninguém trabalhando',
            text: 'Abra uma bancada e diga o que precisa.',
            child: Cast(),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      children: [
        const LostComputer(),
        for (final (i, (duo, job)) in board.asks.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: DuoAskCard(
              key: ValueKey('duo-asks-${job.id}'),
              duo: duo,
              job: job,
              large: i == 0,
              onOpen: () => push(context, DuoPage(duo.id, job: job.id)),
              onResult: () => push(
                context,
                DuoPage(duo.id, side: DuoSide.results, job: job.id),
              ),
            ),
          ),
        for (final (i, who) in board.waiting.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: AskCard(
              key: ValueKey('ask-${who.key}'),
              who: who,
              large: i == 0 && board.asks.isEmpty,
              onOpen: () => _open(context, who),
              onAnswer: ({answer, choice}) => answerAsk(
                context,
                who.bench.id,
                who.request!,
                answer: answer,
                choice: choice,
              ),
            ),
          ),
        if (board.working.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 22),
            child: Section(
              title: 'Trabalhando',
              count: calm ? board.working.length : null,
              gap: calm ? 10 : 8,
              children: _pairs([
                for (final who in board.working)
                  WorkingCard(
                    key: ValueKey('working-${who.key}'),
                    who: who,
                    figure: calm ? 96 : 64,
                    says:
                        doing(team.of(who.bench.id).thread, who.agent.id) ??
                        (who.agent.status.isEmpty
                            ? 'trabalhando'
                            : who.agent.status),
                    onOpen: () => _open(context, who, sheet: true),
                  ),
              ]),
            ),
          ),
        if (board.finished.isNotEmpty)
          Section(
            title: 'Terminou',
            gap: calm ? 10 : 8,
            children: [
              for (final (i, who) in board.finished.indexed)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                  child: FinishedRow(
                    key: ValueKey('finished-${who.key}'),
                    who: who,
                    at: lastAt(team.of(who.bench.id).thread),
                    says:
                        lastSaid(team.of(who.bench.id).thread, who.agent.id) ??
                        who.bench.name,
                    onOpen: () => _open(context, who),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  /// Dois por linha, da mesma altura.
  static List<Widget> _pairs(List<Widget> cards) => [
    for (var i = 0; i < cards.length; i += 2)
      Padding(
        padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
        child: Row(
          children: [
            Expanded(child: cards[i]),
            const SizedBox(width: 10),
            Expanded(
              child: i + 1 < cards.length ? cards[i + 1] : const SizedBox(),
            ),
          ],
        ),
      ),
  ];
}

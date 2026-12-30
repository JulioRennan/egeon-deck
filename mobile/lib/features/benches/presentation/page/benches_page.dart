import 'dart:async';

import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/navigation.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/segments.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/cubits/session_cubit.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../bench/presentation/page/bench_page.dart';
import '../../../connection/presentation/widgets/lost_computer.dart';
import '../../../new_bench/presentation/page/pick_project_page.dart';
import '../../../search/presentation/page/search_page.dart';
import '../../domain/bench_order.dart';
import '../widgets/bench_card.dart';
import '../widgets/bench_tree.dart';

/// As bancadas do computador: as de pé, com quem espera você no topo, ou todas
/// por projeto.
class BenchesPage extends StatefulWidget {
  const BenchesPage({super.key});

  @override
  State<BenchesPage> createState() => _BenchesPageState();
}

class _BenchesPageState extends State<BenchesPage> {
  var _all = false;

  void _open(String bench) => push(context, BenchPage(benchId: bench));

  void _create() => unawaited(push(context, const PickProjectPage()));

  @override
  Widget build(BuildContext context) => BlocBuilder<TeamCubit, TeamState>(
    builder: (context, team) {
      final lost = context.select<SessionCubit, bool>(
        (session) => switch (session.state) {
          SessionPaired(online: false, trouble: _?) => true,
          _ => false,
        },
      );
      final org = team.org;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TabHeader(
            title: 'Bancadas',
            actions: [
              if (!lost) ...[
                TouchIcon(
                  EgIcons.search,
                  label: 'Ir para bancada ou conversa',
                  onPressed: () => push(context, const SearchPage()),
                ),
                TouchIcon(
                  EgIcons.plus,
                  key: const ValueKey('new-bench'),
                  label: 'Nova bancada',
                  selected: false,
                  color: DefaultTextStyle.of(context).style.color,
                  onPressed: _create,
                ),
              ],
            ],
          ),
          if (org == null)
            const Expanded(
              child: LostComputer(orElse: Center(child: Spinner(size: 24))),
            )
          else ...[
            if (!lost)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Segments(
                  items: [
                    (label: 'Recentes', count: liveBenches(org).length),
                    (label: 'Todas', count: org.workbenches.length),
                  ],
                  selected: _all ? 1 : 0,
                  onChanged: (i) => setState(() => _all = i == 1),
                ),
              ),
            Expanded(
              child: org.workbenches.isEmpty
                  ? _empty(
                      title: 'Nenhuma bancada',
                      text: 'Crie a primeira e chame quem vai trabalhar.',
                      action: 'Nova bancada',
                      onPressed: _create,
                    )
                  : _all && !lost
                  ? BenchTree(org: org, team: team, onOpen: (b) => _open(b.id))
                  : _recent(team, lost: lost),
            ),
          ],
        ],
      );
    },
  );

  Widget _recent(TeamState team, {required bool lost}) {
    final live = liveBenches(team.org!);
    if (live.isEmpty && !lost) {
      return _empty(
        title: 'Nenhuma bancada aberta',
        text: 'Escolha uma em Todas e o time dela acorda.',
        action: 'Ver todas',
        onPressed: () => setState(() => _all = true),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      children: [
        const LostComputer(),
        for (final bench in live)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: BenchCard(
              key: ValueKey('bench-${bench.id}'),
              bench: bench,
              now: team.of(bench.id),
              offline: lost,
              onOpen: () => _open(bench.id),
            ),
          ),
      ],
    );
  }

  Widget _empty({
    required String title,
    required String text,
    required String action,
    required VoidCallback onPressed,
  }) => ListView(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    children: [
      const LostComputer(),
      EmptyNote(
        title: title,
        text: text,
        child: Column(
          children: [
            const Cast(),
            const SizedBox(height: 16),
            TouchButton(
              label: action,
              kind: TouchKind.primary,
              onPressed: onPressed,
            ),
          ],
        ),
      ),
    ],
  );
}

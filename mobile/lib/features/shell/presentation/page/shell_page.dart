import 'package:egeon_ds/commons/widgets/duo_emblem.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_type.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../core/cubits/duos_cubit.dart';
import '../../../../core/cubits/session_cubit.dart';
import '../../../../core/cubits/tab_cubit.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../benches/presentation/page/benches_page.dart';
import '../../../duo/presentation/page/duos_page.dart';
import '../../../home/domain/home_board.dart';
import '../../../home/presentation/page/home_page.dart';
import '../../../library/presentation/page/library_page.dart';
import '../../../settings/presentation/page/settings_page.dart';

/// O app pareado: as cinco abas e a barra que troca entre elas.
class ShellPage extends StatelessWidget {
  const ShellPage({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<TabCubit, AppTab>(
    builder: (context, tab) => Screen(
      bottom: false,
      child: Column(
        children: [
          Expanded(
            child: IndexedStack(
              index: tab.index,
              sizing: StackFit.expand,
              children: [
                for (final (i, page) in const [
                  HomePage(),
                  DuosPage(),
                  BenchesPage(),
                  LibraryPage(),
                  SettingsPage(),
                ].indexed)
                  // Fora da frente, os personagens param de gastar bateria.
                  TickerMode(enabled: i == tab.index, child: page),
              ],
            ),
          ),
          _TabBar(tab),
        ],
      ),
    ),
  );
}

class _TabBar extends StatelessWidget {
  const _TabBar(this.current);

  final AppTab current;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      padding: EdgeInsets.fromLTRB(8, 4, 8, footerInset(context, less: 4)),
      decoration: BoxDecoration(
        color: c.obsidian,
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          for (final (tab, icon, label) in const [
            (AppTab.home, EgIcons.home, 'Início'),
            (AppTab.duos, null, 'Duos'),
            (AppTab.benches, EgIcons.benches, 'Bancadas'),
            (AppTab.library, EgIcons.library, 'Biblioteca'),
            (AppTab.settings, EgIcons.settings, 'Ajustes'),
          ])
            Expanded(child: _tab(context, c, tab, icon, label)),
        ],
      ),
    );
  }

  Widget _tab(
    BuildContext context,
    EgeonColors c,
    AppTab tab,
    EgIconData? icon,
    String label,
  ) {
    final on = tab == current;
    final color = on ? c.textPrimary : c.textSecondary;
    return Semantics(
      selected: on,
      child: Pressable(
        key: ValueKey('tab-${tab.name}'),
        semanticLabel: label,
        onPressed: () => context.read<TabCubit>().open(tab),
        builder: (context, s) => SizedBox(
          height: 52,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  // O Duo tem a marca dele, colorida.
                  if (icon == null)
                    const DuoEmblem.section(size: 24)
                  else
                    EgIcon.scaled(icon, dimension: 22, color: color),
                  if (tab == AppTab.home)
                    const Positioned(top: -4, left: 14, child: _Badge()),
                ],
              ),
              SizedBox(height: icon == null ? 2 : 4),
              Text(
                label,
                maxLines: 1,
                style: TouchType.tiny.copyWith(
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Quantos esperam você.
class _Badge extends StatelessWidget {
  const _Badge();

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    // Fora do ar, o número seria de outra hora.
    final offline = context.select<SessionCubit, bool>(
      (session) => switch (session.state) {
        SessionPaired(online: false, trouble: _?) => true,
        _ => false,
      },
    );
    if (offline) return const SizedBox.shrink();
    final duos = context.watch<DuosCubit>().state;
    return BlocSelector<TeamCubit, TeamState, int>(
      selector: (team) => HomeBoard.of(team, duos).calls,
      builder: (context, waiting) => waiting == 0
          ? const SizedBox.shrink()
          : Container(
              key: const ValueKey('waiting-badge'),
              constraints: const BoxConstraints(minWidth: 16),
              height: 16,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.attention,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$waiting',
                semanticsLabel: '$waiting esperando você',
                style: EgeonType.small.copyWith(
                  fontSize: 11,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: c.onAttention,
                ),
              ),
            ),
    );
  }
}

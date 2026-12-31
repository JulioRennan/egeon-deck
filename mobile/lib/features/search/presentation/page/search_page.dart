import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/clock_text.dart';
import '../../../../commons/navigation.dart';
import '../../../../commons/touch_icons.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/entry.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../bench/presentation/page/bench_page.dart';
import '../../../benches/presentation/cubit/bench_cast_cubit.dart';
import '../../domain/search_hits.dart';

/// Ir direto a uma bancada ou a uma conversa.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _open(String bench, {String? room}) =>
      swap(context, BenchPage(benchId: bench, room: room));

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Screen(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 7, 8, 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Entry(
                    key: const ValueKey('search-field'),
                    controller: _query,
                    placeholder: 'Bancada, agente ou conversa',
                    icon: EgIcons.search,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 4),
                Pressable(
                  semanticLabel: 'Cancelar',
                  onPressed: () => Navigator.of(context).maybePop(),
                  builder: (context, s) => Container(
                    height: touchTarget,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      'Cancelar',
                      style: TouchType.body.copyWith(
                        color: s.pressed ? c.textSecondary : c.accent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: BlocBuilder<TeamCubit, TeamState>(
              builder: (context, team) => _hits(c, team),
            ),
          ),
        ],
      ),
    );
  }

  Widget _hits(EgeonColors c, TeamState team) {
    final query = _query.text;
    final hits = SearchHits.of(team, query);
    if (hits.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: EmptyNote(
          title: query.isEmpty ? 'Nada para abrir ainda' : 'Nada com “$query”',
        ),
      );
    }
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(16, 16, 16, footerInset(context)),
      children: [
        if (hits.benches.isNotEmpty) ...[
          Section(
            title: 'Bancadas',
            children: ruled(context, [
              for (final bench in hits.benches) _bench(c, team, bench),
            ]).toList(),
          ),
          const SizedBox(height: 24),
        ],
        if (hits.conversations.isNotEmpty)
          Section(
            title: 'Conversas',
            children: ruled(context, [
              for (final hit in hits.conversations) _conversation(c, hit),
            ]).toList(),
          ),
      ],
    );
  }

  Widget _bench(EgeonColors c, TeamState team, OrgBench bench) => ListRow(
    key: ValueKey('hit-${bench.id}'),
    semanticLabel: bench.name,
    leading: BlocProvider(
      create: (_) => inject<BenchCastCubit>(bench.id),
      child: BlocBuilder<BenchCastCubit, List<CanvasCard>>(
        builder: (context, agents) => agents.isEmpty
            ? SizedBox.square(
                dimension: 36,
                child: Center(
                  child: EgIcon(
                    TouchIcons.benches,
                    size: 20,
                    color: benchColor(c, bench),
                  ),
                ),
              )
            : RoundFace(
                Persona(
                  agents.first.id,
                  avatar: agents.first.avatar,
                  color: agents.first.color,
                ),
                size: 36,
              ),
      ),
    ),
    name: _lit(
      c,
      bench.name,
      TextStyle(color: benchColor(c, bench), fontWeight: FontWeight.w600),
    ),
    detail: placeOf(team.org!, bench) ?? 'Sem projeto',
    trailing: bench.activity.isWorking && !bench.activity.wantsAttention
        ? Spinner(size: 14, color: c.running)
        : null,
    opens: !bench.activity.isWorking || bench.activity.wantsAttention,
    onPressed: () => _open(bench.id),
  );

  Widget _conversation(EgeonColors c, ConversationHit hit) => ListRow(
    key: ValueKey('hit-${hit.bench.id}/${hit.agent.id}'),
    semanticLabel: '${hit.agent.title} em ${hit.bench.name}',
    leading: RoundFace(Persona.of(hit.agent), size: 36),
    name: TextSpan(
      children: [
        _lit(
          c,
          hit.agent.title,
          TextStyle(
            color: Persona.of(hit.agent).tint(c),
            fontWeight: FontWeight.w600,
          ),
        ),
        TextSpan(
          text: ' em ',
          style: TextStyle(color: c.textSecondary),
        ),
        TextSpan(text: hit.bench.name),
      ],
    ),
    detailSpan: _lit(c, hit.says.replaceAll('\n', ' '), null),
    trailing: hit.at == null
        ? null
        : Text(
            clockText(hit.at!),
            style: TouchType.mono(12).copyWith(color: c.textSecondary),
          ),
    onPressed: () => _open(hit.bench.id, room: hit.agent.id),
  );

  /// [text] com o que casou aceso; num texto longo, começando perto dele.
  TextSpan _lit(EgeonColors c, String text, TextStyle? style) {
    final at = whereIn(text, _query.text);
    if (at == null) return TextSpan(text: text, style: style);
    final from = at.start > 28 ? at.start - 20 : 0;
    return TextSpan(
      style: style,
      children: [
        TextSpan(
          text: '${from > 0 ? '…' : ''}${text.substring(from, at.start)}',
        ),
        TextSpan(
          text: text.substring(at.start, at.end),
          style: TextStyle(backgroundColor: c.accentSoft, color: c.accent),
        ),
        TextSpan(text: text.substring(at.end)),
      ],
    );
  }
}

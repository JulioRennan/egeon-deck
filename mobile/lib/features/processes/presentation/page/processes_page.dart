import 'dart:async';

import 'package:egeon_client/features/processes/domain/entities/processes_view.dart';
import 'package:egeon_client/features/processes/domain/repository/processes_repository.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';

/// O que o Egeon tem rodando no computador, com quem ficou sem dono em cima.
class ProcessesPage extends StatefulWidget {
  const ProcessesPage({required this.computer, super.key});

  final String computer;

  @override
  State<ProcessesPage> createState() => _ProcessesPageState();
}

class _ProcessesPageState extends State<ProcessesPage> {
  final _processes = inject<ProcessesRepository>();
  ProcessesView? _view;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _busy = true);
    await attempt(context, () async => _take(await _processes.list()));
    if (mounted) setState(() => _busy = false);
  }

  void _take(ProcessesView view) {
    if (mounted) setState(() => _view = view);
  }

  Future<void> _kill(List<ProcessRow> rows) => attempt(context, () async {
    final pids = [for (final row in rows) row.pid];
    final ask = await _processes.confirmKill(pids);
    if (!mounted) return;
    final sure = await confirm(
      context,
      title: ask.title,
      text: ask.detail,
      action: 'Encerrar',
    );
    if (sure) _take(await _processes.kill(pids));
  });

  @override
  Widget build(BuildContext context) {
    final view = _view;
    return Screen(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenBar(
            title: 'Processos',
            subtitle: Text('No ${widget.computer}'),
            actions: [
              TouchIcon(
                EgIcons.refresh,
                label: 'Atualizar',
                onPressed: _busy ? null : () => unawaited(_load()),
              ),
            ],
          ),
          Expanded(
            child: view == null
                ? Center(
                    child: _busy
                        ? const Spinner(size: 24)
                        : const EmptyNote(
                            title: 'Não deu para ler os processos',
                          ),
                  )
                : _list(view),
          ),
        ],
      ),
    );
  }

  Widget _list(ProcessesView view) {
    final c = context.eg;
    final orphans = [
      for (final row in view.rows)
        if (row.orphan) row,
    ];
    final byBench = <String, List<ProcessRow>>{};
    for (final row in view.rows) {
      if (row.orphan) continue;
      final bench = row.node?.split('/').first ?? '';
      (byBench[bench] ??= []).add(row);
    }
    final benches = context.watch<TeamCubit>().state.org?.workbenches;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, footerInset(context)),
      children: [
        if (view.rows.isEmpty) const EmptyNote(title: 'Nada rodando'),
        if (orphans.isNotEmpty) ...[
          Section(
            title: 'Órfãos',
            count: orphans.length,
            children: ruled(context, [
              for (final row in orphans) _row(c, row),
            ]).toList(),
          ),
          const SizedBox(height: 4),
          TouchButton(
            key: const ValueKey('kill-orphans'),
            label: 'Encerrar órfãos',
            kind: TouchKind.danger,
            onPressed: () => unawaited(_kill(orphans)),
          ),
          const SizedBox(height: 20),
        ],
        for (final MapEntry(key: name, value: rows) in byBench.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Section(
              name: name.isEmpty
                  ? const TextSpan(text: 'O próprio Egeon')
                  : switch ([
                      for (final b in benches ?? const [])
                        if (b.name == name) b,
                    ]) {
                      [final bench, ...] => benchSpan(c, bench),
                      _ => TextSpan(text: name),
                    },
              count: rows.length,
              children: ruled(context, [
                for (final row in rows) _row(c, row),
              ]).toList(),
            ),
          ),
      ],
    );
  }

  Widget _row(EgeonColors c, ProcessRow row) => ListRow(
    key: ValueKey('process-${row.pid}'),
    title: row.command,
    titleStyle: TouchType.mono(14, 20),
    detail: row.orphan
        ? 'sem dono há ${row.age}'
        : row.node ?? 'pid ${row.pid}',
    trailing: Row(
      children: [
        if (!row.orphan) ...[
          Text(
            row.age,
            style: TouchType.mono(13).copyWith(color: c.textSecondary),
          ),
          const SizedBox(width: 12),
        ],
        TouchIcon(
          EgIcons.x,
          label: 'Encerrar ${row.command}',
          onPressed: () => unawaited(_kill([row])),
        ),
      ],
    ),
  );
}

import 'dart:async';

import 'package:egeon_client/core/domain/entities/message_quote.dart';
import 'package:egeon_client/features/duo/domain/duo_order.dart';
import 'package:egeon_client/features/duo/domain/duo_words.dart';
import 'package:egeon_client/features/duo/domain/entities/duo.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_board.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/markdown_reader/markdown_reader.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/side_tab.dart';
import '../../../../commons/widgets/trouble_view.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/duos_cubit.dart';
import '../../../bench/presentation/page/bench_page.dart';
import '../../../preview/presentation/cubit/page_cubit.dart';
import '../../../preview/presentation/cubit/review_cubit.dart';
import '../../../preview/presentation/widgets/leave_full.dart';
import '../widgets/duo_face.dart';
import '../widgets/duo_jobs_view.dart';
import '../widgets/duo_result_view.dart';
import '../widgets/duo_talk_view.dart';

enum DuoSide { talk, jobs, results }

/// Um Duo por dentro: a conversa, as tarefas e o que elas fizeram.
class DuoPage extends StatefulWidget {
  const DuoPage(this.duoId, {this.side = DuoSide.talk, this.job, super.key});

  final String duoId;
  final DuoSide side;

  /// A tarefa de que se veio falar.
  final String? job;

  @override
  State<DuoPage> createState() => _DuoPageState();
}

class _DuoPageState extends State<DuoPage> {
  late var _side = widget.side;
  late var _job = widget.job;

  /// As perguntas que você deixou para depois: o campo volta a ser dele.
  final _later = <String>{};

  /// As abas que você fechou aqui; no computador nada fecha.
  final _closed = <String>{};
  final _draft = TextEditingController();
  var _quotes = const <MessageQuote>[];

  /// Ir à conversa e voltar encontra o resultado como estava. Uma página só,
  /// porque o computador abre as portas a uma por vez.
  final _readers = <String, MarkdownReaderController>{};
  final _reviews = <(String, String), ReviewCubit>{};
  ({String job, PageCubit cubit})? _page;

  /// A tela cheia que você escolheu, e se foi com o celular deitado.
  ({bool low, bool full})? _choice;

  bool get _low => MediaQuery.sizeOf(context).height < 500;

  @override
  void dispose() {
    for (final reader in _readers.values) {
      reader.dispose();
    }
    for (final review in _reviews.values) {
      unawaited(review.close());
    }
    unawaited(_page?.cubit.close());
    _draft.dispose();
    super.dispose();
  }

  MarkdownReaderController _readerOf(DuoJob job) => _readers.putIfAbsent(
    job.id,
    () => MarkdownReaderController(follow: true),
  );

  ReviewCubit _reviewOf(DuoJob job, String path) => _reviews.putIfAbsent((
    job.workbench!,
    path,
  ), () => inject<ReviewCubit>((bench: job.workbench!, path: path)));

  PageCubit _pageOf(DuoJob job) {
    final tab = job.result!.tab;
    if (_page case (
      job: final id,
      :final cubit,
    ) when id == job.id && cubit.tab == tab) {
      return cubit;
    }
    unawaited(_page?.cubit.close());
    final cubit = inject<PageCubit>((bench: job.workbench!, tab: tab));
    _page = (job: job.id, cubit: cubit);
    return cubit;
  }

  /// A tarefa entrou ou saiu: as portas que a página dela abriu se fecham.
  void _drop(List<DuoJob> results) {
    final page = _page;
    if (page == null || results.any((job) => job.id == page.job)) return;
    _page = null;
    // Depois do quadro: a tela ainda mostra a página que sai.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(page.cubit.close()),
    );
  }

  void _go(DuoSide side, {String? job}) => setState(() {
    _side = side;
    _job = job;
    if (side == DuoSide.results && job != null) _closed.remove(job);
    if (_choice?.full ?? false) _choice = null;
  });

  void _result(DuoJob job) => _go(DuoSide.results, job: job.id);

  /// Responder por escrito: a pergunta volta para o campo.
  void _reply(DuoJob job) {
    _later.remove(job.id);
    _go(DuoSide.talk, job: job.id);
  }

  void _adjust(DuoJob job) {
    if (_draft.text.trim().isEmpty) {
      final text = 'Em “${job.title}”, ';
      _draft.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    _go(DuoSide.talk);
  }

  void _cite(DuoJob job, MessageQuote quote) {
    final cited = MessageQuote(
      label: '${job.title}, ${quote.chip}',
      snippet: quote.snippet,
      comment: quote.comment,
    );
    if (!_quotes.contains(cited)) _quotes = [..._quotes, cited];
    _go(DuoSide.talk);
  }

  void _dismiss(List<DuoJob> results, String job) {
    _closed.add(job);
    if (results.every((j) => _closed.contains(j.id))) {
      return _go(DuoSide.talk);
    }
    setState(() {});
  }

  /// O que ele espera de você agora: a tarefa de que se veio falar ou a
  /// primeira. Uma pergunta deixada para depois não ocupa o campo.
  DuoJob? _ask(Duo duo) {
    final waiting = [
      for (final job in duoMenuJobs(duo))
        if (job.state.waitsYou && !_later.contains(job.id)) job,
    ];
    return waiting.where((job) => job.id == _job).firstOrNull ??
        waiting.firstOrNull;
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<DuosCubit, DuoBoard?>(
    builder: (context, board) {
      final duo = board?.duo(widget.duoId);
      if (board == null || duo == null) {
        return Screen(
          child: Column(
            children: [
              const ScreenBar(title: 'Duo'),
              Expanded(
                child: Center(
                  child: board == null
                      ? const Spinner(size: 24)
                      : const EmptyNote(title: 'Este Duo não existe mais'),
                ),
              ),
            ],
          ),
        );
      }
      final all = resultsOf(duo, picked: _job);
      _drop(all);
      final results = [
        for (final job in all)
          if (!_closed.contains(job.id)) job,
      ];
      final shown =
          results.where((job) => job.id == _job).firstOrNull ??
          results.where((job) => job.state == DuoJobState.ready).firstOrNull ??
          results.firstOrNull;
      final full =
          _side == DuoSide.results &&
          shown != null &&
          switch (_choice) {
            (:final low, :final full) when low == _low => full,
            _ => _low,
          };
      return PopScope(
        canPop: !full,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _fill(false);
        },
        child: Stack(
          children: [
            Screen(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!full) _header(context, duo, all.length),
                  const LinkBanner(),
                  Expanded(
                    child: switch (_side) {
                      DuoSide.talk => _talk(duo, board),
                      DuoSide.jobs => DuoJobsView(
                        duo: duo,
                        board: board,
                        target: _job,
                        onResult: _result,
                        onReply: _reply,
                        onAdjust: _adjust,
                      ),
                      DuoSide.results => DuoResultView(
                        duo: duo,
                        jobs: results,
                        shown: shown,
                        onPick: (id) => setState(() => _job = id),
                        onClose: (id) => _dismiss(all, id),
                        readerOf: _readerOf,
                        reviewOf: _reviewOf,
                        pageOf: _pageOf,
                        onCite: (quote, {to}) => _cite(shown!, quote),
                        onTalk: (agent) => unawaited(
                          push(
                            context,
                            BenchPage(benchId: shown!.workbench!, room: agent),
                          ),
                        ),
                        onAdjust: () => _adjust(shown!),
                        full: full,
                        onFull: () => _fill(true),
                      ),
                    },
                  ),
                ],
              ),
            ),
            if (full) LeaveFull(low: _low, onPressed: () => _fill(false)),
          ],
        ),
      );
    },
  );

  void _fill(bool full) => setState(() => _choice = (low: _low, full: full));

  Widget _talk(Duo duo, DuoBoard board) {
    final ask = _ask(duo);
    return DuoTalkView(
      duo: duo,
      board: board,
      ask: ask,
      draft: _draft,
      quotes: _quotes,
      onUncite: (quote) => setState(
        () => _quotes = [
          for (final q in _quotes)
            if (q != quote) q,
        ],
      ),
      onSent: () {
        if (mounted) setState(() => _quotes = const []);
      },
      onJob: (job) => _go(DuoSide.jobs, job: job.id),
      onResult: _result,
      onLeaveAsk: () => setState(() => _later.add(ask!.id)),
    );
  }

  Widget _header(BuildContext context, Duo duo, int results) {
    final c = context.eg;
    final asks = _side != DuoSide.talk && duo.waiting > 0;
    Widget tab(
      DuoSide side,
      EgIconData icon,
      String label, {
      int count = 0,
      bool asks = false,
    }) => SideTab(
      key: ValueKey('duo-side-${side.name}'),
      icon: icon,
      label: label,
      count: count,
      asks: asks,
      on: side == _side,
      onPressed: () => _go(side),
    );
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      padding: const EdgeInsets.fromLTRB(6, 3, 10, 8),
      child: Row(
        spacing: 2,
        children: [
          TouchIcon(
            EgIcons.chevronLeft,
            key: const ValueKey('back'),
            label: 'Voltar',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          DuoFace(duo, size: 36),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  duoSpan(duo),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.bar,
                ),
                Text(
                  duoBrief(duo),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.small.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
          tab(
            DuoSide.talk,
            EgIcons.message,
            asks ? 'Conversa, ele espera você' : 'Conversa',
            asks: asks,
          ),
          tab(DuoSide.jobs, EgIcons.checklist, 'Tarefas'),
          tab(DuoSide.results, EgIcons.eye, switch (results) {
            0 => 'Prévia',
            1 => 'Prévia, 1 resultado',
            _ => 'Prévia, $results resultados',
          }, count: results),
        ],
      ),
    );
  }
}

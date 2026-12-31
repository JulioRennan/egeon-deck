import 'dart:async';

import 'package:egeon_client/features/node/queue/domain/entities/queues_on.dart';
import 'package:egeon_client/core/adapters/organization_feed.dart';
import 'package:egeon_client/core/domain/entities/message_quote.dart';
import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/core/domain/repository/composer_focus.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/markdown_reader/markdown_reader.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/doing.dart';
import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../commons/widgets/trouble_view.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../agent/presentation/page/agent_page.dart';
import '../../../canvas/presentation/widgets/canvas_view.dart';
import '../../../canvas/presentation/widgets/team_sheet.dart';
import '../../../chat/presentation/cubit/chat_cubit.dart';
import '../../../chat/presentation/widgets/cast_strip.dart';
import '../../../chat/presentation/widgets/chat_view.dart';
import '../../../chat/presentation/widgets/people.dart';
import '../../../preview/presentation/cubit/page_cubit.dart';
import '../../../preview/presentation/cubit/preview_cubit.dart';
import '../../../preview/presentation/cubit/review_cubit.dart';
import '../../../preview/presentation/widgets/address_sheet.dart';
import '../../../preview/presentation/widgets/preview_view.dart';
import '../../../queue/presentation/cubit/queues_cubit.dart';
import '../../../queue/presentation/widgets/queue_view.dart';
import '../../../usage/presentation/page/usage_page.dart';

enum BenchSide { chat, canvas, preview, queue }

/// Uma bancada por dentro: a conversa, o canvas, a prévia e a fila.
class BenchPage extends StatelessWidget {
  const BenchPage({
    required this.benchId,
    this.room,
    this.side = BenchSide.chat,
    super.key,
  });

  final String benchId;

  /// O agente com quem se veio falar; nulo, o maestro.
  final String? room;
  final BenchSide side;

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(
        create: (_) => inject<ChatCubit>((bench: benchId, to: room)),
      ),
      BlocProvider(create: (_) => inject<QueuesCubit>(benchId)),
      BlocProvider(create: (_) => inject<PreviewCubit>(benchId)),
    ],
    child: _Bench(benchId, side),
  );
}

class _Bench extends StatefulWidget {
  const _Bench(this.id, this.side);

  final String id;
  final BenchSide side;

  @override
  State<_Bench> createState() => _BenchState();
}

class _BenchState extends State<_Bench> {
  late var _side = widget.side;

  /// Um leitor por aba da prévia: ir à conversa e voltar continua dali.
  final _readers = <String, MarkdownReaderController>{};

  /// Os comentários de cada documento, pelo mesmo motivo.
  final _reviews = <String, ReviewCubit>{};

  /// A página web aberta por último: ir à conversa e voltar a encontra como
  /// estava. Uma só, porque o computador abre as portas a uma por vez.
  PageCubit? _page;

  /// O que se escreve na conversa.
  final _draft = TextEditingController();

  /// A tela cheia que você escolheu, e se foi com o celular deitado.
  ({bool low, bool full})? _choice;

  /// O celular deitado: não cabem o cabeçalho, as abas e o texto.
  bool get _low => MediaQuery.sizeOf(context).height < 500;

  @override
  void dispose() {
    for (final reader in _readers.values) {
      reader.dispose();
    }
    for (final review in _reviews.values) {
      unawaited(review.close());
    }
    unawaited(_page?.close());
    _draft.dispose();
    super.dispose();
  }

  ReviewCubit _reviewOf(String path) => _reviews.putIfAbsent(
    path,
    () => inject<ReviewCubit>((bench: widget.id, path: path)),
  );

  PageCubit _pageOf(PreviewItem item) {
    if (_page case final page? when page.tab == item.tab) return page;
    unawaited(_page?.close());
    return _page = inject<PageCubit>((bench: widget.id, tab: item.tab));
  }

  /// A aba saiu, aqui ou no computador: a página dela também.
  void _drop(PreviewState preview) {
    final page = _page;
    if (page == null) return;
    if (preview case PreviewOpen(:final tabs)
        when tabs.any((t) => t.tab == page.tab)) {
      return;
    }
    if (preview is PreviewWaiting) return;
    _page = null;
    // Depois do quadro: a tela ainda mostra a página que sai.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(page.close()),
    );
  }

  /// O que se escolheu na prévia vai ao campo da conversa.
  void _cite(MessageQuote quote, {String? to}) {
    context.read<ChatCubit>().cite(quote);
    _talk(to);
  }

  /// Vai à conversa e, com [to], já escreve para ele.
  void _talk([String? to]) {
    if (to != null) context.read<ChatCubit>().sendTo(to);
    if (_choice?.full ?? false) _choice = null;
    setState(() => _side = BenchSide.chat);
  }

  void _address(PreviewItem item) {
    final page = _pageOf(item);
    if (!page.isFile) unawaited(showAddress(context, page));
  }

  void _fill(bool full) => setState(() => _choice = (low: _low, full: full));

  /// Deitar o celular já põe o documento em tela cheia, e a sua escolha vale
  /// até você virar o celular.
  bool _fills(PreviewState preview) {
    if (_side != BenchSide.preview || !preview.readable) return false;
    return switch (_choice) {
      (:final low, :final full) when low == _low => full,
      _ => _low,
    };
  }

  @override
  Widget build(BuildContext context) {
    final team = context.watch<TeamCubit>().state;
    final bench = team.org?.bench(widget.id);
    if (bench != null && !bench.live) {
      return Screen(bottom: false, child: _Asleep(bench));
    }
    final preview = context.watch<PreviewCubit>().state;
    _drop(preview);
    final full = _fills(preview);
    return PopScope(
      canPop: !full,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _fill(false);
      },
      child: Stack(
        children: [
          Screen(
            bottom: false,
            child: BlocConsumer<ChatCubit, ChatState>(
              listener: (context, state) {
                if (state is ChatShown) {
                  context.read<QueuesCubit>().follow(state.queues);
                  // Sem quem tenha gravado o arquivo, o comentário vai para
                  // quem recebe o que se escreve aqui.
                  inject<ComposerFocus>().publish(
                    widget.id,
                    agent: state.everyone ? null : state.to.firstOrNull?.id,
                    agents: [for (final agent in state.agents) agent.id],
                  );
                }
              },
              builder: (context, state) {
                final shown = state is ChatShown ? state : null;
                return People(
                  agents: shown?.agents ?? const [],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!full) _header(context, team, bench, shown, preview),
                      const LinkBanner(),
                      Expanded(
                        child: shown == null
                            ? const Center(child: Spinner(size: 24))
                            : switch (_side) {
                                BenchSide.chat => ChatView(
                                  shown,
                                  draft: _draft,
                                  onPreview: _look,
                                ),
                                BenchSide.queue => QueueView(shown),
                                BenchSide.canvas => _canvas(team, shown),
                                BenchSide.preview => PreviewView(
                                  benchId: widget.id,
                                  readerOf: (tab) => _readers.putIfAbsent(
                                    tab,
                                    () =>
                                        MarkdownReaderController(follow: true),
                                  ),
                                  reviewOf: _reviewOf,
                                  pageOf: _pageOf,
                                  onAddress: _address,
                                  onCite: _cite,
                                  onTalk: _talk,
                                  onClose: _dismiss,
                                  full: full,
                                  onFull: () => _fill(true),
                                ),
                              },
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          if (full) _leaveFull(preview),
        ],
      ),
    );
  }

  /// O botão de sair sai da frente do que sobe de baixo.
  Widget _leaveFull(PreviewState preview) {
    final leave = _LeaveFull(low: _low, onPressed: () => _fill(false));
    return switch (preview) {
      PreviewOpen(shown: PreviewItem(:final path?)) =>
        BlocBuilder<ReviewCubit, ReviewState>(
          bloc: _reviewOf(path),
          builder: (_, review) =>
              review is ReviewIdle ? leave : const SizedBox.shrink(),
        ),
      _ => leave,
    };
  }

  /// O que o aviso da conversa conta que abriu.
  void _look(PreviewBlock block) {
    context.read<PreviewCubit>().look(
      PreviewItem(block.tab, opener: block.node),
    );
    setState(() => _side = BenchSide.preview);
  }

  /// Fecha a aba aqui e no computador; sem mais nenhuma, volta à conversa.
  void _dismiss(PreviewItem item) {
    final preview = context.read<PreviewCubit>();
    unawaited(attempt(context, () => preview.dismiss(item)));
    if (preview.state is PreviewEmpty) setState(() => _side = BenchSide.chat);
  }

  void _open(ChatParticipantInfo agent) => unawaited(
    push(context, AgentPage(benchId: widget.id, agentId: agent.id)),
  );

  Widget _canvas(TeamState team, ChatShown shown) {
    final thread = team.of(widget.id).thread;
    return CanvasView(
      benchId: widget.id,
      bench: team.org?.bench(widget.id),
      agents: {for (final agent in shown.agents) agent.id: agent},
      onQueue: () => setState(() => _side = BenchSide.queue),
      says: (id) {
        for (final ask in shown.permissions) {
          if (ask.who == id) {
            return ask.isQuestion ? ask.questions.first.question : ask.summary;
          }
        }
        return doing(thread, id) ??
            lastSaid(thread, id) ??
            shown.agent(id)?.description ??
            '';
      },
    );
  }

  Widget _header(
    BuildContext context,
    TeamState team,
    OrgBench? bench,
    ChatShown? shown,
    PreviewState preview,
  ) {
    final c = context.eg;
    final asks =
        _side != BenchSide.chat &&
        shown != null &&
        (shown.permissions.isNotEmpty ||
            shown.agents.any(
              (a) => a.needsAttention && a.activity != 'waiting',
            ));
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 3, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 10, 0),
              child: Row(
                spacing: 2,
                children: [
                  TouchIcon(
                    EgIcons.chevronLeft,
                    key: const ValueKey('back'),
                    label: 'Voltar',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Expanded(child: _title(c, bench, team.of(widget.id).spent)),
                  _tab(
                    BenchSide.chat,
                    EgIcons.message,
                    asks ? 'Conversa, alguém precisa de você' : 'Conversa',
                    asks: asks,
                  ),
                  _tab(BenchSide.canvas, EgIcons.viewCanvas, 'Canvas'),
                  _tab(BenchSide.preview, EgIcons.eye, switch (preview.count) {
                    0 => 'Prévia',
                    1 => 'Prévia, 1 aberta',
                    final count => 'Prévia, $count abertas',
                  }, count: preview.count),
                  if (promptQueues)
                    BlocBuilder<QueuesCubit, QueuesState>(
                      builder: (context, queues) => _tab(
                        BenchSide.queue,
                        EgIcons.queue,
                        queues.next.isEmpty
                            ? 'Fila'
                            : 'Fila, ${queues.next.length}',
                        count: queues.next.length,
                      ),
                    ),
                ],
              ),
            ),
            if (shown != null &&
                (_side == BenchSide.chat || _side == BenchSide.queue))
              CastStrip(
                agents: shown.agents,
                to: shown.everyone ? null : shown.to.firstOrNull?.id,
                onEveryone: () =>
                    context.read<ChatCubit>().sendTo(ChatCubit.everyone),
                onAgent: (agent) => context.read<ChatCubit>().sendTo(agent.id),
                onSheet: _open,
                onTeam: () => unawaited(
                  showTeam(context, benchId: widget.id, bench: bench),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _title(EgeonColors c, OrgBench? bench, String? spent) => Pressable(
    key: const ValueKey('bench-usage'),
    semanticLabel: '${bench?.name ?? 'Bancada'}. Ver o consumo',
    onPressed: () => unawaited(push(context, UsagePage(benchId: widget.id))),
    builder: (context, s) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          bench?.name ?? 'Bancada',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TouchType.bar.copyWith(
            color: bench == null ? null : benchColor(c, bench),
          ),
        ),
        Text(
          spent ?? 'sem gasto',
          style: TouchType.mono(12).copyWith(color: c.textSecondary),
        ),
      ],
    ),
  );

  void _go(BenchSide side) {
    if (side == BenchSide.preview) context.read<PreviewCubit>().enter();
    setState(() => _side = side);
  }

  /// [label] é para o leitor de tela; [asks] põe o ponto de quem espera você.
  Widget _tab(
    BenchSide side,
    EgIconData icon,
    String label, {
    int count = 0,
    bool asks = false,
  }) {
    final on = side == _side;
    return Semantics(
      selected: on,
      child: Pressable(
        key: ValueKey('side-${side.name}'),
        semanticLabel: label,
        onPressed: () => _go(side),
        builder: (context, s) {
          final c = context.eg;
          final color = on ? c.textPrimary : c.textSecondary;
          return Stack(
            children: [
              Container(
                height: touchTarget,
                constraints: const BoxConstraints(minWidth: touchTarget),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: on || s.pressed ? c.steelActive : EgeonColors.clear,
                  borderRadius: BorderRadius.circular(EgeonRadius.md),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    EgIcon.scaled(icon, dimension: 18, color: color),
                    if (count > 0) ...[
                      const SizedBox(width: 6),
                      ExcludeSemantics(
                        child: Text(
                          '$count',
                          style: TouchType.mono(13).copyWith(color: color),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (asks)
                Positioned(
                  key: const ValueKey('chat-asks'),
                  right: 7,
                  top: 8,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.attention,
                      boxShadow: [
                        BoxShadow(color: c.obsidian, spreadRadius: 2),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Sai da tela cheia: em pé, no canto do polegar; deitado, na borda segura, ao
/// lado do texto.
class _LeaveFull extends StatelessWidget {
  const _LeaveFull({required this.low, required this.onPressed});

  final bool low;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final safe = MediaQuery.viewPaddingOf(context);
    return Positioned(
      right: safe.right < touchTarget ? 16 : (safe.right - touchTarget) / 2,
      top: low ? 12 : null,
      bottom: low ? null : safe.bottom + 8,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: EgeonShadow.glass,
        ),
        child: Pressable(
          key: const ValueKey('leave-full'),
          semanticLabel: 'Sair da tela cheia',
          onPressed: onPressed,
          builder: (context, s) => Container(
            width: touchTarget,
            height: touchTarget,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: s.pressed
                  ? c.steelActive
                  : c.obsidian.withValues(alpha: 0.86),
              border: Border.all(color: EgeonColors.overlay14),
            ),
            child: EgIcon.scaled(
              EgIcons.x,
              dimension: 20,
              color: c.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Parada no computador: abrir sobe os terminais dela lá, então é escolha sua.
class _Asleep extends StatefulWidget {
  const _Asleep(this.bench);

  final OrgBench bench;

  @override
  State<_Asleep> createState() => _AsleepState();
}

class _AsleepState extends State<_Asleep> {
  var _waking = false;

  Future<void> _wake() async {
    setState(() => _waking = true);
    await attempt(
      context,
      () => inject<OrganizationFeed>().command('open_workbench', {
        'workbench': widget.bench.id,
      }),
    );
    if (mounted) setState(() => _waking = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenBar(name: Text.rich(benchSpan(c, widget.bench))),
        const LinkBanner(),
        Expanded(
          child: Stage(
            glow: benchColor(c, widget.bench),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: EmptyNote(
                      title: 'Bancada parada',
                      text:
                          'Abrir sobe os terminais dela no computador e a '
                          'mostra na tela de lá.',
                      child: Cast(),
                    ),
                  ),
                  TouchButton(
                    key: const ValueKey('wake-bench'),
                    label: 'Abrir no computador',
                    kind: TouchKind.primary,
                    loading: _waking,
                    onPressed: _wake,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

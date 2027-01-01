import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/done_check.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/motion.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/toast.dart';
import '../../../../core/domain/entities/workbench_node.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../../domain/entities/duo_job.dart';
import '../cubit/duos_cubit.dart';
import 'duo_ask.dart';
import 'duo_bench_thumb.dart';
import 'duo_menu_section.dart';
import 'duo_parts.dart';
import 'duo_result.dart';
import 'duo_words.dart';

/// As tarefas dele: as abertas em cima, a que espera você primeiro, e as feitas
/// pelo dia em que terminaram. O pedido fica dentro da tarefa: uma aba só de
/// pedidos separaria a pergunta do que ela trata.
class DuoJobs extends StatelessWidget {
  const DuoJobs({
    required this.duo,
    required this.board,
    required this.onBench,
    this.focus,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final ValueChanged<String> onBench;

  /// A tarefa que se veio ver: na frente e de lista aberta.
  final String? focus;

  @override
  Widget build(BuildContext context) {
    var cards = duoOpenJobs(duo);
    if (focus != null) {
      cards = [
        ...duo.jobs.where((j) => j.id == focus),
        ...cards.where((j) => j.id != focus),
      ];
    }
    final past = duoPastJobs(duo).where((job) => job.id != focus);
    if (cards.isEmpty && past.isEmpty) {
      return DuoEmpty(
        'As tarefas aparecem aqui quando você pedir a primeira.',
        key: ValueKey('duo-jobs-empty-${duo.id}'),
      );
    }
    final now = DateTime.now();
    final days = <String, List<DuoJob>>{};
    for (final job in past) {
      (days[dayTitle(closedAtOf(job), now)] ??= []).add(job);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      children: [
        for (final job in cards)
          Padding(
            padding: const EdgeInsets.only(bottom: EgeonSpace.s3),
            child: DuoJobCard(
              // A que se veio ver reabre a lista mesmo já estando na tela.
              key: ValueKey('duo-job-${job.id}-${job.id == focus}'),
              duo: duo,
              board: board,
              job: job,
              onBench: onBench,
              open: job.id == focus,
            ),
          ),
        if (cards.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
            child: Text(
              'Nenhuma tarefa aberta agora.',
              style: duoSmall(context),
            ),
          ),
        for (final MapEntry(key: title, value: jobs) in days.entries)
          Padding(
            padding: const EdgeInsets.only(top: EgeonSpace.s2),
            child: _Day(
              key: ValueKey('duo-day-$title'),
              title: title,
              open: title == 'Hoje' || title == 'Ontem',
              duo: duo,
              board: board,
              jobs: jobs,
            ),
          ),
      ],
    );
  }
}

/// O aviso de uma aba vazia.
class DuoEmpty extends StatelessWidget {
  const DuoEmpty(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
    child: Text(text, style: duoSmall(context)),
  );
}

/// Uma tarefa inteira, igual na conversa e na coluna: quanto da lista já foi
/// conferido, a bancada que a faz, o pedido a você quando há um e a lista.
/// Clicar nele abre a lista: quem quer ir à bancada vai pelo menu.
class DuoJobCard extends StatefulWidget {
  const DuoJobCard({
    required this.duo,
    required this.board,
    required this.job,
    required this.onBench,
    this.open = false,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final DuoJob job;

  /// Abrir a bancada que ficou depois do merge.
  final ValueChanged<String> onBench;
  final bool open;

  @override
  State<DuoJobCard> createState() => _DuoJobCardState();
}

class _DuoJobCardState extends State<DuoJobCard> {
  late bool _open = widget.open;

  void _toggle() => setState(() => _open = !_open);

  void _more(BuildContext context) {
    final duos = context.read<DuosCubit>();
    final (:duo, :job) = (duo: widget.duo, job: widget.job);
    void move(DuoMove move) => unawaited(duos.move(duo.id, job.id, move));
    showMenu(
      context,
      anchor: globalRectOf(context),
      placement: PopoverPlacement.bottomEnd,
      items: [
        if (job.state.canTakeOver)
          MenuItem('Assumir', onSelected: () => move(DuoMove.takeOver)),
        if (job.state == DuoJobState.withYou) ...[
          MenuItem(
            'Terminei, pode conferir',
            onSelected: () => move(DuoMove.handBackDone),
          ),
          MenuItem(
            'Devolver para ${duo.name}',
            onSelected: () => move(DuoMove.handBack),
          ),
        ],
        if (job.state == DuoJobState.ready)
          MenuItem(
            job.inPlace ? 'Já fiz o commit' : 'Já fiz o merge',
            onSelected: () => move(DuoMove.merged),
          ),
        MenuItem(
          'Encerrar tarefa',
          danger: true,
          onSelected: () => unawaited(dropJob(this.context, duo, job)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final job = widget.job;
    final count = jobCount(job);
    final list = _open ? 'Esconder a lista' : 'Ver a lista';
    final head = Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: EgeonSpace.s2,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(job.title, style: duoText(context, strong: true)),
                ),
              ),
              if (count.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(count, style: duoSmall(context)),
                ),
              if (!job.state.isOver)
                Builder(
                  builder: (context) => IconButton(
                    key: ValueKey('duo-job-more-${job.id}'),
                    icon: EgIcons.more,
                    tooltip: 'Mais ações',
                    compact: true,
                    onPressed: () => _more(context),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 4, 0),
            child: JobBar(job),
          ),
          const SizedBox(height: EgeonSpace.s3),
          JobBench(duo: widget.duo, board: widget.board, job: job),
        ],
      ),
    );
    return DuoBox(
      border: job.kept == null ? null : c.attention.withValues(alpha: 0.5),
      padding: const EdgeInsets.all(EgeonSpace.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (job.items.isEmpty)
            head
          else
            Pressable(
              onPressed: _toggle,
              // O teclado abre pelo botão da lista, logo abaixo.
              canRequestFocus: false,
              semanticLabel: '$list de ${job.title}',
              builder: (context, s) => DecoratedBox(
                decoration: BoxDecoration(
                  color: s.hovered ? EgeonColors.overlay4 : null,
                  borderRadius: BorderRadius.circular(EgeonRadius.md),
                ),
                child: head,
              ),
            ),
          // Aberta, a própria lista o mostra.
          if (!_open && job.underway.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s1),
              child: JobUnderway(job),
            ),
          // Com o resultado aberto, o mesmo pedido está ao lado, junto dele.
          if (job.state.waitsYou && !_isBeside(widget.duo, job))
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: DuoAsk(duo: widget.duo, job: job),
            ),
          if (job.state == DuoJobState.done &&
              _kept(widget.duo, job).isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: DuoActions(children: _kept(widget.duo, job)),
            ),
          if (job.state == DuoJobState.landing && job.link != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _LinkButton('Abrir o pull request', job.link!),
              ),
            ),
          if (job.kept != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: _Kept(
                duo: widget.duo,
                board: widget.board,
                job: job,
                onBench: widget.onBench,
              ),
            ),
          if (job.items.isNotEmpty) ...[
            Row(
              children: [
                Button(
                  key: ValueKey('duo-job-list-${job.id}'),
                  label: list,
                  iconRight: _open ? EgIcons.chevronUp : EgIcons.chevronDown,
                  kind: ButtonKind.ghost,
                  size: ButtonSize.sm,
                  onPressed: _toggle,
                ),
                if (job.delivery case final delivery?)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: EgeonSpace.s2,
                      ),
                      child: Text(
                        deliveryText(delivery),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: duoSmall(context),
                      ),
                    ),
                  ),
              ],
            ),
            if (_open)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: JobItems(job, duo: widget.duo.name),
              ),
          ],
        ],
      ),
    );
  }
}

bool _isBeside(Duo duo, DuoJob job) => shownJob(duo)?.id == job.id;

/// A bancada da tarefa: o desenho dela, em que pé está e quem trabalha nela.
class JobBench extends StatelessWidget {
  const JobBench({
    required this.duo,
    required this.board,
    required this.job,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final DuoJob job;

  @override
  Widget build(BuildContext context) {
    final why = _isBeside(duo, job)
        ? 'Aberta ao lado'
        : jobWhy(job, duo, board);
    final team = [
      for (final card in board.drawing(job.workbench)?.cards ?? const [])
        if (card.kind == NodeKind.agent) card.id,
    ].join(', ');
    return Row(
      spacing: 14,
      children: [
        // A bancada de uma tarefa que entrou já foi apagada: não há o que
        // desenhar.
        if (!job.state.isOver || board.benchOf(job) != null)
          DuoBenchThumb(board: board, workbench: job.workbench),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                jobNow(job),
                style: duoText(
                  context,
                  strong: true,
                  color: jobTone(context.eg, job),
                ),
              ),
              if (why.isNotEmpty)
                Text(
                  why,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: duoSmall(context),
                ),
              if (team.isNotEmpty)
                Text(
                  team,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: duoSmall(context),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// O que abre o que ficou guardado numa concluída fora da principal.
List<Widget> _kept(Duo duo, DuoJob job) {
  final links = linksIn(job.delivery?.summary);
  return [
    if (job.result != null) DuoResultButton(duo: duo, job: job),
    for (final link in links)
      _LinkButton(
        links.length == 1 ? 'Abrir o link' : 'Abrir ${Uri.parse(link).host}',
        link,
      ),
  ];
}

class _LinkButton extends StatelessWidget {
  const _LinkButton(this.label, this.url);

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) => Button(
    label: label,
    iconRight: EgIcons.external,
    size: ButtonSize.sm,
    onPressed: () => unawaited(context.read<DuosCubit>().openLink(url)),
  );
}

/// A tarefa entrou, mas há na bancada algo que só existe nela: apagar é com
/// você.
class _Kept extends StatelessWidget {
  const _Kept({
    required this.duo,
    required this.board,
    required this.job,
    required this.onBench,
  });

  final Duo duo;
  final DuoBoard board;
  final DuoJob job;
  final ValueChanged<String> onBench;

  @override
  Widget build(BuildContext context) => DuoAskBox(
    title: 'A bancada ${board.benchOf(job)?.name ?? job.title} ficou',
    line: job.kept,
    child: DuoActions(
      children: [
        if (job.workbench case final bench?)
          Button(
            key: ValueKey('duo-kept-open-${job.id}'),
            label: 'Abrir a bancada',
            kind: ButtonKind.primary,
            size: ButtonSize.sm,
            onPressed: () => onBench(bench),
          ),
        Button(
          key: ValueKey('duo-kept-clear-${job.id}'),
          label: 'Apagar assim mesmo',
          kind: ButtonKind.ghost,
          size: ButtonSize.sm,
          onPressed: () => unawaited(clearKept(context, duo, job)),
        ),
      ],
    ),
  );
}

/// As feitas num dia. Hoje e ontem nascem abertos.
class _Day extends StatefulWidget {
  const _Day({
    required this.title,
    required this.open,
    required this.duo,
    required this.board,
    required this.jobs,
    super.key,
  });

  final String title;
  final bool open;
  final Duo duo;
  final DuoBoard board;
  final List<DuoJob> jobs;

  @override
  State<_Day> createState() => _DayState();
}

class _DayState extends State<_Day> {
  late bool _open = widget.open;

  @override
  Widget build(BuildContext context) {
    final count = pastCount(widget.jobs);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          onPressed: () => setState(() => _open = !_open),
          semanticLabel: '${widget.title}, $count',
          builder: (context, s) => Container(
            height: EgeonSize.controlMd,
            padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
            decoration: BoxDecoration(
              color: s.hovered ? EgeonColors.overlay4 : null,
              borderRadius: BorderRadius.circular(EgeonRadius.md),
            ),
            child: Row(
              spacing: EgeonSpace.s2,
              children: [
                Text(widget.title, style: duoText(context, strong: true)),
                Expanded(child: Text(count, style: duoSmall(context))),
                _Chevron(open: _open),
              ],
            ),
          ),
        ),
        if (_open)
          for (final job in widget.jobs)
            _Past(
              key: ValueKey('duo-past-${job.id}'),
              duo: widget.duo,
              board: widget.board,
              job: job,
            ),
      ],
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron({required this.open});

  final bool open;

  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: open ? 0.25 : 0,
    duration: egDuration(context, EgeonMotion.fast),
    child: EgIcon(
      EgIcons.chevronRight,
      size: EgIconSize.xs,
      color: context.eg.textSecondary,
    ),
  );
}

/// Uma tarefa que terminou: uma linha que abre no registro dela.
class _Past extends StatefulWidget {
  const _Past({
    required this.duo,
    required this.board,
    required this.job,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final DuoJob job;

  @override
  State<_Past> createState() => _PastState();
}

class _PastState extends State<_Past> {
  bool _open = false;
  List<DuoHappened>? _happened;

  Future<void> _toggle() async {
    setState(() => _open = !_open);
    if (!_open || _happened != null) return;
    final happened = await context.read<DuosCubit>().history(
      widget.duo.id,
      widget.job.id,
    );
    if (mounted) setState(() => _happened = happened);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final (:duo, :job) = (duo: widget.duo, job: widget.job);
    final closed = job.closedAt;
    final detail = [
      widget.board.projectName(job.project),
      ...pastParts(job),
    ].where((part) => part.isNotEmpty).join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          onPressed: () => unawaited(_toggle()),
          semanticLabel: '${job.title}, $detail',
          builder: (context, s) => Container(
            padding: const EdgeInsets.all(EgeonSpace.s2),
            decoration: BoxDecoration(
              color: s.hovered ? EgeonColors.overlay4 : null,
              borderRadius: BorderRadius.circular(EgeonRadius.md),
            ),
            child: Row(
              spacing: 10,
              children: [
                if (job.state.isDone)
                  const DoneCheck(size: 14)
                else
                  EgIcon(EgIcons.x, size: EgIconSize.sm, color: c.textMuted),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: duoText(context),
                      ),
                      Text(detail, style: duoSmall(context)),
                    ],
                  ),
                ),
                if (closed != null)
                  Text(clockText(closed), style: duoSmall(context)),
                _Chevron(open: _open),
              ],
            ),
          ),
        ),
        if (_open)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 4, 8, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (job.request.isNotEmpty) ...[
                  Text('Você pediu', style: duoSmall(context)),
                  Text(job.request, style: duoText(context)),
                  const SizedBox(height: EgeonSpace.s3),
                ],
                if (job.delivery?.summary case final summary?
                    when job.state == DuoJobState.done) ...[
                  Text('O que ela entregou', style: duoSmall(context)),
                  Text(summary, style: duoText(context)),
                  const SizedBox(height: EgeonSpace.s3),
                ],
                JobItems(job, duo: duo.name),
                if (_happened case final happened?
                    when happened.isNotEmpty) ...[
                  const SizedBox(height: EgeonSpace.s3),
                  Text('O que aconteceu', style: duoSmall(context)),
                  for (final one in happened)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 48,
                            child: Text(
                              clockText(one.at),
                              style: duoSmall(context),
                            ),
                          ),
                          Expanded(
                            child: Text(one.text, style: duoText(context)),
                          ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: EgeonSpace.s3),
                DuoActions(
                  children: [
                    if (job.state == DuoJobState.done) ..._kept(duo, job),
                    if (job.link case final link?)
                      _LinkButton('Ver no GitHub', link),
                    Button(
                      key: ValueKey('duo-hide-${job.id}'),
                      label: 'Tirar do histórico',
                      kind: ButtonKind.ghost,
                      size: ButtonSize.sm,
                      onPressed: () => unawaited(_hide(context)),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _hide(BuildContext context) async {
    final duos = context.read<DuosCubit>();
    final (:duo, :job) = (duo: widget.duo, job: widget.job);
    if (!await duos.move(duo.id, job.id, DuoMove.hide) || !context.mounted) {
      return;
    }
    showToast(
      context,
      title: 'Tirada do histórico',
      actions: (close) => [
        Button(
          label: 'Desfazer',
          size: ButtonSize.sm,
          onPressed: () {
            close();
            unawaited(duos.move(duo.id, job.id, DuoMove.unhide));
          },
        ),
      ],
    );
  }
}

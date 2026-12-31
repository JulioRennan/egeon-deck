import 'dart:async';

import 'package:egeon_client/features/duo/domain/duo_words.dart';
import 'package:egeon_client/features/duo/domain/entities/duo.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_ds/commons/widgets/duo_avatar.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/markdown_reader/markdown_reader.dart';
import 'package:egeon_ds/commons/widgets/web_preview/web_preview_controller.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../preview/presentation/cubit/page_cubit.dart';
import '../../../preview/presentation/cubit/preview_cubit.dart';
import '../../../preview/presentation/cubit/review_cubit.dart';
import '../../../preview/presentation/widgets/page_view.dart';
import '../../../preview/presentation/widgets/preview_pane.dart';
import '../../../preview/presentation/widgets/preview_tabs.dart';
import '../duo_actions.dart';
import 'duo_face.dart';
import 'job_parts.dart';

/// As que têm o que mostrar e ainda não entraram, e a guardada que se veio ver.
List<DuoJob> resultsOf(Duo duo, {String? picked}) => [
  for (final job in duo.jobs)
    if (job.result != null &&
        job.workbench != null &&
        (!job.state.isOver ||
            job.state == DuoJobState.done && job.id == picked))
      job,
];

/// O que cada tarefa fez, funcionando, com o que conferir embaixo.
class DuoResultView extends StatefulWidget {
  const DuoResultView({
    required this.duo,
    required this.jobs,
    required this.shown,
    required this.onPick,
    required this.onClose,
    required this.readerOf,
    required this.reviewOf,
    required this.pageOf,
    required this.onCite,
    required this.onTalk,
    required this.onAdjust,
    required this.full,
    required this.onFull,
    super.key,
  });

  final Duo duo;
  final List<DuoJob> jobs;
  final DuoJob? shown;
  final ValueChanged<String> onPick;
  final ValueChanged<String> onClose;
  final MarkdownReaderController Function(DuoJob job) readerOf;
  final ReviewCubit Function(DuoJob job, String path) reviewOf;
  final PageCubit Function(DuoJob job) pageOf;
  final Cite onCite;
  final ValueChanged<String> onTalk;
  final VoidCallback onAdjust;
  final bool full;
  final VoidCallback onFull;

  @override
  State<DuoResultView> createState() => _DuoResultViewState();
}

class _DuoResultViewState extends State<DuoResultView> {
  /// As que já abriram aqui: o computador ir ver outra não fecha a desta tela.
  final _up = <String>{};
  String? _asked;

  @override
  void initState() {
    super.initState();
    _raise();
  }

  @override
  void didUpdateWidget(DuoResultView old) {
    super.didUpdateWidget(old);
    _raise();
  }

  /// O site da tarefa pode estar parado: quem o sobe é o Duo.
  void _raise({bool again = false}) {
    final job = widget.shown;
    if (job == null) return;
    final showing = widget.duo.showing;
    // A bancada da guardada pode ter sido removida: o Duo a traz antes.
    if (!job.result!.web && job.state != DuoJobState.done ||
        showing?.job == job.id && showing?.state == DuoShowState.open) {
      _up.add(job.id);
      return;
    }
    if (_up.contains(job.id) || _asked == job.id && !again) return;
    _asked = job.id;
    if (showing?.job == job.id && showing?.state == DuoShowState.rising) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final went = await askDuo(
        context,
        (duos) => duos.show(widget.duo.id, job.id),
      );
      if (mounted && !went) setState(() => _refused = job.id);
    });
  }

  /// O computador nem começou a subir.
  String? _refused;

  @override
  Widget build(BuildContext context) {
    final (:duo, :shown) = (duo: widget.duo, shown: widget.shown);
    if (shown == null) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyNote(
            title: 'Nada para ver ainda',
            text: 'Quando uma tarefa tiver tela, ela aparece aqui funcionando.',
            child: DuoStanding(duo, size: 108),
          ),
        ),
      );
    }
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.full)
          PreviewTabs(
            tabs: [
              for (final job in widget.jobs)
                (
                  id: job.id,
                  title: job.title,
                  web: PreviewItem(job.result!.tab).path == null,
                  color: duoColor(duo.profile.face),
                ),
            ],
            shown: shown.id,
            onPick: widget.onPick,
            onClose: widget.onClose,
          ),
        Expanded(
          child: _up.contains(shown.id)
              ? PreviewPane(
                  key: ValueKey('result-${shown.id}'),
                  benchId: shown.workbench!,
                  item: PreviewItem(shown.result!.tab),
                  reader: () => widget.readerOf(shown),
                  reviewOf: (path) => widget.reviewOf(shown, path),
                  page: () => widget.pageOf(shown),
                  owner: (
                    face: DuoFace(duo, size: 28, still: true),
                    name: duo.name,
                    says: shown.inPlace
                        ? jobNow(shown)
                        : 'Fora da ${mainName(shown)}',
                  ),
                  onCite: widget.onCite,
                  onTalk: widget.onTalk,
                  full: widget.full,
                  onFull: widget.onFull,
                )
              : _rising(shown),
        ),
        if (!widget.full &&
            !keyboard &&
            shown.state == DuoJobState.ready &&
            _up.contains(shown.id))
          _checking(shown),
      ],
    );
  }

  Widget _checking(DuoJob job) {
    final checking = _Checking(
      key: ValueKey('checking-${job.id}'),
      duo: widget.duo,
      job: job,
      onAdjust: widget.onAdjust,
    );
    if (PreviewItem(job.result!.tab).path != null) return checking;
    // Escolhendo um elemento, a folha de baixo é a dele.
    final page = widget.pageOf(job).preview;
    return ListenableBuilder(
      listenable: page,
      builder: (_, _) =>
          page.value.pick is WebPickOff ? checking : const SizedBox.shrink(),
    );
  }

  Widget _rising(DuoJob job) {
    final showing = widget.duo.showing;
    final failed = showing?.job == job.id
        ? showing?.state == DuoShowState.failed
        : _refused == job.id;
    return Center(
      child: SingleChildScrollView(
        child: failed
            ? EmptyNote(
                title: job.result!.web
                    ? 'O site não abriu'
                    : 'O resultado não abriu',
                text: showing?.job == job.id ? showing?.why : null,
                child: TouchButton(
                  key: const ValueKey('duo-show-again'),
                  label: 'Tentar de novo',
                  onPressed: () {
                    setState(() => _refused = null);
                    _raise(again: true);
                  },
                ),
              )
            : EmptyNote(
                title: 'Abrindo o resultado',
                text: job.result!.web
                    ? '${widget.duo.name} está subindo o site no computador.'
                    : '${widget.duo.name} está abrindo no computador.',
                child: const Spinner(size: 24),
              ),
      ),
    );
  }
}

/// O que conferir antes do sim.
class _Checking extends StatelessWidget {
  const _Checking({
    required this.duo,
    required this.job,
    required this.onAdjust,
    super.key,
  });

  final Duo duo;
  final DuoJob job;
  final VoidCallback onAdjust;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final seen = job.checks.where((check) => check.seen).length;
    return Container(
      key: const ValueKey('duo-checks'),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.42,
      ),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(EgeonRadius.window),
        ),
        border: Border(top: BorderSide(color: c.line)),
      ),
      padding: EdgeInsets.fromLTRB(16, 14, 16, footerInset(context)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  job.checks.isEmpty
                      ? 'Conferida e pronta'
                      : 'Para você conferir',
                  style: TouchType.name,
                ),
              ),
              if (job.checks.isNotEmpty)
                Text(
                  '$seen de ${job.checks.length}',
                  style: TouchType.small.copyWith(color: c.textSecondary),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Flexible(
            child: SingleChildScrollView(
              child: JobChecks(duo: duo, job: job),
            ),
          ),
          const SizedBox(height: 10),
          ButtonRow([
            TouchButton(
              key: const ValueKey('duo-approve'),
              label: job.inPlace ? 'Fazer o commit' : 'Aprovar merge',
              kind: TouchKind.primary,
              padding: 8,
              onPressed: () =>
                  unawaited(moveJob(context, duo, job, DuoMove.merge)),
            ),
            TouchButton(
              key: const ValueKey('duo-adjust'),
              label: 'Pedir ajuste',
              padding: 8,
              onPressed: onAdjust,
            ),
          ]),
        ],
      ),
    );
  }
}

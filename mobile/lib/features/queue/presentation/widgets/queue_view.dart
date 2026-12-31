import 'dart:async';

import 'package:egeon_client/features/node/queue/domain/entities/queue_item.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/clock_text.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/actor_row.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/entry.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/ticking.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../chat/presentation/cubit/chat_cubit.dart';
import '../../../chat/presentation/widgets/composer.dart';
import '../../../chat/presentation/widgets/people.dart';
import '../../../chat/presentation/widgets/send_sheet.dart';
import '../cubit/queues_cubit.dart';

/// A fila da bancada: o que anda agora, o que vem depois e o que já foi.
class QueueView extends StatelessWidget {
  const QueueView(this.chat, {super.key});

  final ChatShown chat;

  @override
  Widget build(BuildContext context) => BlocBuilder<QueuesCubit, QueuesState>(
    builder: (context, state) {
      final (now, next, done) = (state.now, state.next, state.done);
      final empty = now.isEmpty && next.isEmpty && done.isEmpty;
      final to = chat.everyone ? null : chat.to.firstOrNull;
      return Column(
        children: [
          Expanded(
            child: empty
                ? const Center(
                    child: SingleChildScrollView(
                      child: EmptyNote(
                        title: 'A fila está vazia',
                        text:
                            'O que você puser aqui vai ao agente quando ele '
                            'acabar o que faz.',
                      ),
                    ),
                  )
                : ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    children: [
                      if (now.isNotEmpty || next.isNotEmpty)
                        _now(context, state, now),
                      if (next.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        _section(context, 'Próximos', next.length, [
                          for (final (i, task) in next.indexed)
                            _Next(i + 1, task),
                        ]),
                      ],
                      if (done.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        _section(context, 'Feitos', done.length, [
                          for (final task in done.reversed) _Done(task),
                        ]),
                      ],
                    ],
                  ),
          ),
          Composer(
            placeholder: to == null
                ? 'Escolha para quem é o próximo item'
                : 'Próximo item…',
            onSend: to == null
                ? null
                : (text) => attempt(
                    context,
                    () => context.read<QueuesCubit>().add(text, to.id),
                  ),
            onOptions: () => unawaited(showSendSheet(context)),
          ),
        ],
      );
    },
  );

  static Widget _now(
    BuildContext context,
    QueuesState state,
    List<QueuedTask> now,
  ) => Section(
    title: 'Agora',
    trailing: TouchButton(
      key: const ValueKey('run-queue'),
      label: state.running ? 'Pausar' : 'Retomar',
      icon: state.running ? EgIcons.pause : EgIcons.play,
      kind: TouchKind.ghost,
      padding: 0,
      onPressed: () => unawaited(
        attempt(
          context,
          () => context.read<QueuesCubit>().run(on: !state.running),
        ),
      ),
    ),
    gap: 8,
    children: [
      if (now.isEmpty)
        Text(
          state.running ? 'Ninguém ocupado com a fila' : 'A fila está pausada',
          style: TouchType.hint.copyWith(color: context.eg.textSecondary),
        ),
      for (final (i, task) in now.indexed)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
          child: _Now(task),
        ),
    ],
  );

  static Widget _section(
    BuildContext context,
    String title,
    int count,
    List<Widget> rows,
  ) => Section(
    title: title,
    count: count,
    gap: 4,
    children: [
      Container(height: 1, color: context.eg.lineSubtle),
      ...ruled(context, rows),
    ],
  );
}

/// O que um agente faz agora, vindo da fila. Se ele perguntou, tocar responde.
class _Now extends StatelessWidget {
  const _Now(this.task);

  final QueuedTask task;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final id = task.agent ?? '';
    final item = task.item;
    final question = item.awaiting
        ? item.thread.where((m) => m.kind == MessageKind.question).lastOrNull
        : null;
    return ActorRow(
      who: People.persona(context, id),
      activity: question == null
          ? People.of(context, id)?.activity ?? 'working'
          : 'asking',
      edge: question == null ? null : c.attention.withValues(alpha: 0.4),
      semanticLabel: question == null ? null : 'Responder: ${question.text}',
      onPressed: question == null
          ? null
          : () => unawaited(_reply(context, question.text)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            item.text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TouchType.button.copyWith(fontWeight: FontWeight.w400),
          ),
          Text.rich(
            TextSpan(
              children: [
                People.name(context, id),
                if (question != null)
                  TextSpan(
                    text: ' pergunta: ${question.text}',
                    style: TextStyle(color: c.attention),
                  )
                else if (item.sentAt case final at?)
                  TextSpan(text: ' ${_ago(at)}'),
              ],
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TouchType.small.copyWith(color: c.textSecondary),
          ),
        ],
      ),
    );
  }

  static String _ago(DateTime at) {
    final minutes = TickingClock.clock().difference(at).inMinutes;
    if (minutes < 1) return 'agora';
    if (minutes < 60) return 'há $minutes min';
    return 'há ${minutes ~/ 60} h';
  }

  Future<void> _reply(BuildContext context, String question) async {
    final text = await askText(
      context,
      title: question,
      placeholder: 'Sua resposta',
      action: 'Responder',
    );
    if (text == null || !context.mounted) return;
    await attempt(context, () => context.read<QueuesCubit>().reply(task, text));
  }
}

class _Next extends StatelessWidget {
  const _Next(this.number, this.task);

  final int number;
  final QueuedTask task;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      key: ValueKey('task-${task.item.id}'),
      constraints: const BoxConstraints(minHeight: 61),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 14,
            child: Text(
              '$number',
              style: TouchType.mono(13).copyWith(color: c.textSecondary),
            ),
          ),
          const SizedBox(width: 12),
          RoundFace(People.persona(context, task.agent ?? ''), size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              task.item.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TouchType.button.copyWith(fontWeight: FontWeight.w400),
            ),
          ),
          const SizedBox(width: 12),
          TouchIcon(
            EgIcons.more,
            label: 'Mudar esta tarefa',
            onPressed: () => unawaited(_more(context)),
          ),
        ],
      ),
    );
  }

  Future<void> _more(BuildContext context) {
    final queues = context.read<QueuesCubit>();
    void go(Future<void> Function() what) => unawaited(attempt(context, what));
    return showActions(
      context,
      title: task.item.text,
      actions: [
        (
          icon: EgIcons.sendPlane,
          label: 'Enviar agora',
          run: () => go(() => queues.sendNow(task)),
          danger: false,
        ),
        (
          icon: EgIcons.edit,
          label: 'Editar…',
          run: () => unawaited(_edit(context, queues)),
          danger: false,
        ),
        if (queues.canMove(task, -1))
          (
            icon: EgIcons.chevronUp,
            label: 'Subir',
            run: () => go(() => queues.move(task, -1)),
            danger: false,
          ),
        if (queues.canMove(task, 1))
          (
            icon: EgIcons.chevronDown,
            label: 'Descer',
            run: () => go(() => queues.move(task, 1)),
            danger: false,
          ),
        (
          icon: EgIcons.x,
          label: 'Tirar da fila',
          run: () => go(() => queues.remove(task)),
          danger: true,
        ),
      ],
    );
  }

  Future<void> _edit(BuildContext context, QueuesCubit queues) async {
    final text = await askText(
      context,
      title: 'Editar a tarefa',
      placeholder: 'O que fazer',
      action: 'Salvar',
      initial: task.item.text,
    );
    if (text == null || !context.mounted) return;
    await attempt(context, () => queues.edit(task, text));
  }
}

class _Done extends StatelessWidget {
  const _Done(this.task);

  final QueuedTask task;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final item = task.item;
    final at =
        item.thread.where((m) => m.kind == MessageKind.done).lastOrNull?.at ??
        item.sentAt;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Row(
        children: [
          EgIcon(EgIcons.check, size: 16, color: c.success),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              item.text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TouchType.body.copyWith(color: c.textSecondary),
            ),
          ),
          if (at != null) ...[
            const SizedBox(width: 12),
            Text(
              clockText(at),
              style: TouchType.mono(12).copyWith(color: c.textSecondary),
            ),
          ],
          const SizedBox(width: 12),
          TouchIcon(
            EgIcons.refresh,
            label: 'Fazer de novo',
            onPressed: () => unawaited(
              attempt(context, () => context.read<QueuesCubit>().reopen(task)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pede um texto numa gaveta; nulo se desistiu ou deixou em branco.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String placeholder,
  required String action,
  String initial = '',
}) => showSheet<String>(
  context,
  (_) => _AskText(title, placeholder, action, initial),
);

class _AskText extends StatefulWidget {
  const _AskText(this.title, this.placeholder, this.action, this.initial);

  final String title;
  final String placeholder;
  final String action;
  final String initial;

  @override
  State<_AskText> createState() => _AskTextState();
}

class _AskTextState extends State<_AskText> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(widget.title, style: TouchType.sheet),
      const SizedBox(height: 12),
      Entry(
        key: const ValueKey('ask-text'),
        controller: _text,
        placeholder: widget.placeholder,
        lines: 8,
        autofocus: true,
        capitalize: true,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 16),
      TouchButton(
        label: widget.action,
        kind: TouchKind.primary,
        onPressed: _text.text.trim().isEmpty
            ? null
            : () => Navigator.of(context).pop(_text.text.trim()),
      ),
    ],
  );
}

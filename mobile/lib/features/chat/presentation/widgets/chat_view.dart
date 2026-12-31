import 'dart:async';

import 'package:egeon_client/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_client/features/chat/domain/entities/permission_request.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../queue/presentation/cubit/queues_cubit.dart';
import '../answer_ask.dart';
import '../cubit/chat_cubit.dart';
import 'composer.dart';
import 'message_view.dart';
import 'permission_card.dart';
import 'send_sheet.dart';

/// A conversa da bancada: as falas, quem trabalha agora, o pedido em aberto e o
/// campo de escrever.
class ChatView extends StatelessWidget {
  const ChatView(
    this.state, {
    required this.draft,
    required this.onPreview,
    super.key,
  });

  final ChatShown state;

  /// O que se escreve: ir à prévia citar algo e voltar não o perde.
  final TextEditingController draft;

  /// Vai ver o que um agente abriu.
  final ValueChanged<PreviewBlock> onPreview;

  @override
  Widget build(BuildContext context) {
    final chat = context.read<ChatCubit>();
    final ask = state.permissions.firstOrNull;
    final question = ask != null && ask.isQuestion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Listener(
            onPointerDown: (_) => chat.touched(),
            child: state.messages.isEmpty && state.busy.isEmpty
                ? _Quiet(state)
                : _Messages(state, onPreview: onPreview),
          ),
        ),
        if (question)
          Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, footerInset(context)),
            child: QuestionAsk(
              request: ask,
              onAnswer: ({answer, answers, choice, other}) => other == null
                  ? answerAsk(
                      context,
                      chat.benchId,
                      ask,
                      answer: answer,
                      choice: choice,
                      answers: answers,
                    )
                  : _other(context, ask, other),
            ),
          )
        else
          Composer(
            draft: draft,
            quotes: state.quotes,
            onUncite: chat.uncite,
            placeholder: _placeholder,
            onSend: state.to.isEmpty ? null : (text) => _send(context, text),
            onOptions: state.agents.isEmpty
                ? null
                : () => unawaited(showSendSheet(context)),
            ask: ask == null
                ? null
                : ToolAsk(
                    request: ask,
                    waiting: state.permissions.length - 1,
                    onAnswer: ({answer, answers, choice, other}) =>
                        answerAsk(context, chat.benchId, ask, answer: answer),
                  ),
          ),
      ],
    );
  }

  String get _placeholder {
    if (state.to.isEmpty) return 'Nenhum agente aberto aqui';
    if (state.everyone) return 'Para todos…';
    final name = state.to.first.title;
    return state.queued ? 'Na fila de $name…' : 'Para $name…';
  }

  Future<bool> _send(BuildContext context, String text) => attempt(
    context,
    // Item de fila é só texto.
    () => state.queued && !state.everyone && state.quotes.isEmpty
        ? context.read<QueuesCubit>().add(text, state.to.first.id)
        : context.read<ChatCubit>().send(text),
  );

  /// O computador só aceita as opções do agente: outra resposta fecha a
  /// pergunta e segue como mensagem a ele.
  Future<bool> _other(
    BuildContext context,
    PermissionRequest ask,
    String text,
  ) async {
    final chat = context.read<ChatCubit>();
    final closed = await answerAsk(context, chat.benchId, ask, answer: 'deny');
    if (!closed || !context.mounted) return closed;
    if (ask.who case final who?) chat.sendTo(who);
    await attempt(context, () => chat.send(text));
    return true;
  }
}

/// As mensagens, da última para cima: a lista invertida fica no fim sozinha
/// enquanto o texto cresce, e não pula se você subiu para ler.
class _Messages extends StatelessWidget {
  const _Messages(this.state, {required this.onPreview});

  final ChatShown state;
  final ValueChanged<PreviewBlock> onPreview;

  @override
  Widget build(BuildContext context) {
    final chat = context.read<ChatCubit>();
    final rows = <({String id, Widget Function() build})>[
      for (final message in state.messages)
        (
          id: message.id,
          build: () => MessageView(message, onPreview: onPreview),
        ),
      for (final busy in state.busy)
        (id: 'busy-${busy.agent.id}', build: () => BusyRow(busy)),
    ];
    // A pergunta toma o lugar do campo e a conversa respira mais.
    final loose = state.permissions.firstOrNull?.isQuestion ?? false;
    final places = {for (final (i, row) in rows.indexed) row.id: i};
    return NotificationListener<ScrollEndNotification>(
      onNotification: (end) {
        if (end.metrics.extentAfter < 400) chat.loadMore();
        return false;
      },
      child: Align(
        alignment: Alignment.topCenter,
        child: ListView.builder(
          reverse: true,
          // Conversa curta começa em cima, como no computador.
          shrinkWrap: rows.length < 8,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(12, loose ? 16 : 14, 12, loose ? 16 : 8),
          itemCount: rows.length,
          findChildIndexCallback: (key) {
            final place = places[(key as ValueKey<String>).value];
            return place == null ? null : rows.length - 1 - place;
          },
          itemBuilder: (context, i) {
            final at = rows.length - 1 - i;
            return Padding(
              key: ValueKey(rows[at].id),
              padding: EdgeInsets.only(top: at == 0 ? 0 : (loose ? 20 : 14)),
              child: rows[at].build(),
            );
          },
        ),
      ),
    );
  }
}

/// Ninguém falou ainda.
class _Quiet extends StatelessWidget {
  const _Quiet(this.state);

  final ChatShown state;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        state.agents.isEmpty
            ? 'Esta bancada não tem agentes. Traga um pelo canvas.'
            : 'Diga o que precisa. O time está pronto.',
        textAlign: TextAlign.center,
        style: TouchType.body.copyWith(color: context.eg.textSecondary),
      ),
    ),
  );
}

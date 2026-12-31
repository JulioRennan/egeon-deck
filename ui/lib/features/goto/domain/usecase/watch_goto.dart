import 'dart:async';

import '../../../chat/domain/entities/chat_thread.dart';
import '../../../chat/domain/usecase/watch_chat.dart';
import '../entities/goto_bench.dart';
import '../entities/goto_catalog.dart';
import 'package:egeon_client/features/chat/domain/entities/bench_conversation.dart';
import '../repository/goto_repository.dart';

/// O catálogo da paleta, vivo: as bancadas do core e a thread das que
/// importam agora, de onde saem os agentes, os pedidos e as prévias. Cada
/// assinatura faz o core ler o histórico, e a paleta nasce a cada ⌘K: sem
/// busca, só a da bancada na tela e as que o resumo diz que pedem você;
/// buscando ([searched]), todas as de pé. Parada não tem agente rodando.
class WatchGoto {
  const WatchGoto(this._repository, this._chat);

  final GotoRepository _repository;
  final WatchChat _chat;

  Stream<GotoCatalog> call({required Stream<void> searched}) {
    late final StreamController<GotoCatalog> out;
    StreamSubscription<List<GotoBench>>? benches;
    StreamSubscription<void>? searches;
    final threads = <String, StreamSubscription<ChatThread>>{};
    final conversations = <String, List<BenchConversation>>{};
    List<GotoBench>? list;
    var everyone = false;

    void emit() => out.add(
      GotoCatalog(benches: list!, conversations: Map.of(conversations)),
    );

    void follow() {
      final wanted = {
        for (final b in list!)
          if (b.isUp && (everyone || b.current || b.activity.wantsAttention))
            b.id,
      };
      for (final id in threads.keys.toList()) {
        if (wanted.contains(id)) continue;
        unawaited(threads.remove(id)!.cancel());
        conversations.remove(id);
      }
      for (final id in wanted) {
        threads[id] ??= _chat(id).listen((thread) {
          conversations[id] = BenchConversation.listOf(thread);
          emit();
        }, onError: out.addError);
      }
      emit();
    }

    out = StreamController<GotoCatalog>(
      onListen: () {
        // Uma vez alargado, fica: apagar a busca não solta o que já veio.
        searches = searched.listen((_) {
          if (everyone) return;
          everyone = true;
          if (list != null) follow();
        });
        benches = _repository.watch().listen((next) {
          list = next;
          follow();
        }, onError: out.addError);
      },
      // Todas de uma vez: esperar a lista de bancadas para só então soltar as
      // threads as deixaria assinadas enquanto isso.
      onCancel: () async {
        final cancels = [
          ?benches?.cancel(),
          ?searches?.cancel(),
          for (final t in threads.values) t.cancel(),
        ];
        threads.clear();
        await Future.wait(cancels);
      },
    );
    return out.stream;
  }
}

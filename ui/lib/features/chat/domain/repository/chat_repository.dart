import '../../../../core/domain/entities/message_quote.dart';
import '../entities/chat_completion.dart';
import '../entities/chat_thread.dart';
import '../entities/chat_update.dart';

/// O chat de uma bancada. As linhas, o que está aberto e o histórico carregado
/// são do core Rust; aqui se escuta o diff e se manda o gesto.
abstract interface class ChatRepository {
  /// O que mudou a cada evento; a primeira entrega traz tudo num `reset`. Com
  /// [node], a conversa só daquele nó (`chat/<bancada>/<nó>`): todos os turnos
  /// dele, inclusive os pedidos por outro agente.
  Stream<ChatUpdate> watch(String workbenchId, {String? node});

  /// A thread inteira, para quem perdeu uma revisão.
  Future<ChatThread> snapshot(String workbenchId, {String? node});

  /// Abre ou fecha um passo (o clique no título dele).
  Future<void> toggleStep(String workbenchId, String blockId, {String? node});

  /// Avança o nível da capa de uma sequência de passos.
  Future<void> cycleGroup(String workbenchId, String blockId, {String? node});

  /// Carrega mais histórico (a janela cresce).
  /// Alarga a janela da conversa até a mensagem [messageKey]; os blocos
  /// chegam pelo tópico antes da resposta. Recusa quando a conversa não tem a
  /// chave.
  Future<void> reveal(String workbenchId, String messageKey, {String? node});

  Future<void> loadMore(String workbenchId, {String? node});

  /// As sugestões do menu do composer (@menção e /slash) para o [text] e o
  /// [caret] (em UTF-16). Sem gatilho antes do cursor, a lista vem vazia.
  Future<ChatCompletion> complete(
    String workbenchId,
    String text,
    int caret, {
    String? to,
    String? search,
  });

  /// Arquiva a conversa (não é o limpar dos agentes).
  Future<void> clear(String workbenchId);

  /// Um clique no chat: o "terminou" dos agentes fica por visto (decisão 70).
  Future<void> seen(String workbenchId);

  /// Abre o link da resposta no navegador do sistema; quem abre é o core.
  Future<void> openLink(String url);

  /// Responde ao pedido de permissão: [answer] é `allow`, `always` ou `deny`;
  /// [choice] a opção escolhida de uma pergunta; [answers] as escolhas de
  /// várias perguntas (`{pergunta: [opções]}`).
  Future<void> answerPermission(
    String workbenchId,
    String request, {
    String? answer,
    String? choice,
    Map<String, List<String>>? answers,
  });

  /// Manda a mensagem do composer para [to] (ids dos participantes), citando a
  /// linha de [quoteKey] se houver. [quotes] são trechos de arquivo: o core
  /// lê as linhas do disco e as põe antes do texto (decisão 94).
  Future<void> send(
    String workbenchId, {
    required List<String> to,
    required String text,
    String? quoteKey,
    List<MessageQuote> quotes = const [],

    /// Pelo chat privado do agente: fica fora da Geral (decisão 63).
    bool private = false,
  });

  /// A mensagem [messageKey], que espera o turno do agente acabar, entra já no
  /// turno em curso. Recusa quando ela não espera mais.
  Future<void> sendNow(String workbenchId, String messageKey);

  /// Começa a gravar pela voz do CLI de [to] (o id do participante): é segurar
  /// a tecla dele. O que acontece depois chega por evento, no tópico do chat.
  Future<void> holdVoice(String workbenchId, String to);

  /// Solta: o CLI transcreve e o core manda o texto ao agente; com [private],
  /// pelo chat privado dele, como no [send].
  Future<void> releaseVoice(String workbenchId, String to, {bool private});

  /// Cria uma fila na bancada, já ligada a [agent] (sem ele, o core escolhe o
  /// agente), e devolve o id do nó.
  Future<String> newQueue(String workbenchId, {String? agent});
}

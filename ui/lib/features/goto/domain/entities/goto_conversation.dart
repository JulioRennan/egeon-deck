import '../../../chat/domain/entities/chat_block.dart';
import '../../../chat/domain/entities/chat_participant.dart';
import '../../../chat/domain/entities/chat_room.dart';
import '../../../chat/domain/entities/chat_thread.dart';
import '../../../chat/domain/entities/permission_request.dart';

/// Uma conversa de uma bancada: a Geral ou a de um agente, com o que a paleta
/// mostra ao lado do nome.
class GotoConversation {
  const GotoConversation({
    this.agent,
    this.name,
    this.activity = '',
    this.needsYou = false,
    this.ask,
    this.isQuestion = false,
    this.status = '',
    this.last,
  });

  /// O id do agente; `null` é a Geral, a conversa da bancada inteira.
  final String? agent;

  /// O nome do agente na tela.
  final String? name;

  /// O estado do agente como o core o nomeia (`working`, `asking`…).
  final String activity;

  /// Espera você: pergunta ou falhou, como o core marca.
  final bool needsYou;

  /// O que ele pede: o comando a aprovar ou a pergunta. Só com pedido aberto.
  final String? ask;

  /// O pedido é uma pergunta, e não permissão de ferramenta.
  final bool isQuestion;

  /// A linha de estado pronta do core.
  final String status;

  /// A última fala da conversa.
  final ChatPreview? last;

  /// O que se escreve e se procura.
  String get title => name ?? agent ?? 'Geral';

  bool get isGeneral => agent == null;
  bool get failed => activity == 'failed';

  /// A Geral e depois os agentes vivos, na ordem do core. Terminal comum não
  /// é conversa; o de agente fechado não recebe, então não se oferece.
  static List<GotoConversation> listOf(ChatThread thread) {
    final owners = ownersByMessage(thread.blocks);
    return [
      GotoConversation(
        last: lastPreview(
          benchBlocks(thread.blocks, withPrivate: !privateRooms),
        ),
      ),
      for (final p in thread.participants)
        if (p.isAgent && !p.isDead)
          _of(p, _requestOf(thread.permissions, p), [
            for (final block in thread.blocks)
              if (owners[block.messageKey]?.contains(p.id) ?? false) block,
          ]),
    ];
  }

  static GotoConversation _of(
    ChatParticipantInfo agent,
    PermissionRequest? request,
    List<ChatBlock> said,
  ) => GotoConversation(
    agent: agent.id,
    name: agent.title,
    activity: agent.activity,
    needsYou: agent.needsAttention,
    ask: switch (request) {
      null => null,
      final r when r.isQuestion => r.questions.first.question,
      final r when r.summary.isEmpty => r.tool,
      final r => r.summary,
    },
    isQuestion: request?.isQuestion ?? false,
    status: agent.status,
    last: lastPreview(said),
  );

  static PermissionRequest? _requestOf(
    List<PermissionRequest> permissions,
    ChatParticipantInfo agent,
  ) => permissions
      .where((p) => p.agent == agent.id || p.address == agent.address)
      .firstOrNull;
}

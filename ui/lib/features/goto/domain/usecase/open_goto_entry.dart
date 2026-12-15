import '../../../../core/domain/repository/conversation_requests.dart';
import '../entities/goto_section.dart';
import '../repository/goto_repository.dart';

/// Abre o que se escolheu na paleta.
class OpenGotoEntry {
  const OpenGotoEntry(this._repository, this._conversations);

  final GotoRepository _repository;
  final ConversationRequests _conversations;

  Future<void> call(GotoEntry entry) async {
    final bench = entry.bench.id;
    await _repository.open(bench);
    if (entry case GotoRoomEntry(:final conversation)) {
      await _repository.showChat(bench);
      _conversations.ask(ConversationRequest(bench, agent: conversation.agent));
    }
  }
}

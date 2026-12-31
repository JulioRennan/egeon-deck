import 'goto_bench.dart';
import 'package:egeon_client/features/chat/domain/entities/bench_conversation.dart';

/// Uma linha escolhível da paleta.
sealed class GotoEntry {
  const GotoEntry(this.bench);

  final GotoBench bench;

  /// O que distingue a linha das outras entre uma thread e a seguinte.
  String get id;
}

/// A bancada: abrir é pô-la na tela, no modo em que ela está.
final class GotoBenchEntry extends GotoEntry {
  const GotoBenchEntry(super.bench);

  @override
  String get id => 'bench:${bench.id}';
}

/// Uma conversa: abrir é pôr a bancada na tela, no chat, falando com ela.
final class GotoRoomEntry extends GotoEntry {
  const GotoRoomEntry(super.bench, this.conversation, {this.waiting = false});

  final BenchConversation conversation;

  /// A linha do grupo "Esperando você".
  final bool waiting;

  @override
  String get id =>
      '${waiting ? 'waiting' : 'room'}:${bench.id}/${conversation.agent ?? ''}';
}

enum GotoSectionKind { waiting, benches, conversations }

class GotoSection {
  const GotoSection(this.kind, this.entries, {this.bench});

  final GotoSectionKind kind;
  final List<GotoEntry> entries;

  /// De qual bancada são as conversas do grupo.
  final GotoBench? bench;
}

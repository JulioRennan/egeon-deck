part of 'chat_queue_cubit.dart';

/// A fila da bancada como o chat a mostra: o que roda agora, os próximos e os
/// feitos, todos lidos da fila que o core manda.
sealed class ChatQueueState {
  const ChatQueueState(this.queue);

  final PromptQueue queue;

  /// Um item que ainda vai: pendente e com o que mandar.
  static bool isNext(QueueItem item) =>
      item.status == ItemStatus.pending && !item.empty;

  /// O item entregue cujo turno ainda não fechou.
  QueueItem? get now =>
      queue.items.where((i) => i.status == ItemStatus.sent).firstOrNull;

  List<QueueItem> get next => [
    for (final item in queue.items)
      if (isNext(item)) item,
  ];

  List<QueueItem> get done => [
    for (final item in queue.items)
      if (item.status == ItemStatus.done) item,
  ];

  /// Nada novo sai até retomar.
  bool get paused => false;

  /// O nome do nó [id] entre os ligados à fila; sem ninguém ligado, o aviso.
  String nameOf(String? id) {
    if (id == null) return 'ninguém ligado';
    return queue.targets.where((t) => t.id == id).firstOrNull?.label ?? id;
  }

  /// Para quem vão os próximos: a fila tem um destino só, o que o core
  /// resolveu entre os ligados.
  String get destination => nameOf(queue.destination);
}

/// A bancada não tem fila: adicionar pelo composer cria uma.
final class ChatQueueAbsent extends ChatQueueState {
  const ChatQueueAbsent() : super(const PromptQueue());
}

/// A fila [nodeId], como o core a mandou por último.
final class ChatQueueShown extends ChatQueueState {
  const ChatQueueShown(this.nodeId, super.queue);

  final String nodeId;

  @override
  bool get paused => !queue.auto;
}

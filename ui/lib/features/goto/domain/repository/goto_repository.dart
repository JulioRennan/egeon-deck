import '../entities/goto_bench.dart';

/// As bancadas que a paleta oferece e os gestos de abrir uma delas.
abstract interface class GotoRepository {
  /// A lista inteira a cada mudança do core.
  Stream<List<GotoBench>> watch();

  /// Põe a bancada na tela (ganha aba e sobe os terminais, se não tinha).
  Future<void> open(String benchId);

  /// Passa a bancada para o chat, onde as conversas moram.
  Future<void> showChat(String benchId);
}

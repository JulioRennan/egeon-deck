import '../../../../core/domain/entities/bench_panels.dart';
import '../entities/shell_snapshot.dart';

/// A casca: qual bancada está na tela e em que modo. O core Rust decide; aqui
/// se pergunta e se manda o gesto.
abstract interface class ShellRepository {
  Stream<ShellSnapshot> watch();

  /// Põe a bancada na tela (a mesma troca de aba que o core já faz).
  Future<void> activate(String benchId);

  /// Os painéis da bancada de uma vez (decisão 102); [filesWidth] é a
  /// largura do arquivos, que o core guarda no editor.
  Future<void> setPanels(
    String benchId,
    BenchPanels panels, {
    double? filesWidth,
  });

  /// Divide a janela com mais uma bancada; sem [benchId], a próxima aberta.
  Future<void> splitOpen([String? benchId]);

  /// Fecha a divisão da bancada; ela continua aberta na faixa.
  Future<void> splitClose(String benchId);

  /// A bancada na divisão [slot], contando da esquerda.
  Future<void> splitPlace(String benchId, int slot);

  Future<void> openSettings();

  Future<void> askAccessAgain();

  /// O número no ícone do app; zero tira (decisão 92).
  Future<void> showBadge(int count);
}

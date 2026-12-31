/// Os limites da janela dividida (decisão 102).
abstract final class ShellLimits {
  /// A largura que cada divisão pede.
  static const division = 440.0;
  static const maxDivisions = 3;

  /// O vão entre as divisões.
  static const gap = 6.0;

  /// Por que não cabe mais uma ao lado das [open] que já estão em [room];
  /// nulo, cabe.
  static String? blocked(int open, {required double room}) {
    final fits = (room / division).floor().clamp(1, maxDivisions);
    if (open < fits) return null;
    return open >= maxDivisions
        ? 'No máximo $maxDivisions bancadas lado a lado'
        : 'A janela não comporta mais uma bancada (cada uma pede ~${division.round()} px)';
  }
}

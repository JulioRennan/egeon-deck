import '../entities/dictation.dart';

/// O ditado no core. A chave é de quem pede: é como reconhece o texto dele.
abstract interface class DictationRepository {
  Stream<DictationStatus> watch();

  Future<void> start(String key);

  /// Parou de falar: o que falta ainda chega pelo [watch].
  Future<void> finish(String key);

  Future<void> cancel(String key);
}

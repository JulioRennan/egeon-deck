import 'package:egeon_ds/commons/widgets/web_surface.dart';

/// As páginas que o celular mostra, e o acesso delas ao computador (decisão
/// 153). O computador atende uma por vez: a que abriu por último.
abstract interface class ComputerPages {
  /// Este aparelho consegue levar uma página até o computador?
  Future<bool> get reaches;

  /// A página nativa, ainda sem endereço.
  Future<WebSurfaceController> create();

  /// Os endereços que uma página pediu e que mudam de lado: do computador para
  /// fora dele, ou o contrário.
  Stream<String> crossings(WebSurfaceController page);

  /// Abre as portas do computador para [holder] e diz onde [tab] está.
  Future<String> open(Object holder, String bench, String tab);

  /// Fecha as portas, se ainda são de [holder].
  void close(Object holder);

  /// A conexão com o computador voltou: a de antes levou o acesso com ela.
  Stream<void> get returns;

  /// Refaz o caminho de [page] até o computador, depois de [returns].
  Future<void> renew(WebSurfaceController page);
}

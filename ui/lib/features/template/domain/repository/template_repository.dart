import 'dart:ui';

import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import '../entities/template_board.dart';

/// O template aberto no modo canvas. Quem o guarda é o core, em memória, até
/// [save]; cada comando leva o id que o [open] deu.
abstract interface class TemplateRepository {
  Future<String> open(TemplateSource source);

  Stream<TemplateBoard> watch(String draft);

  Future<void> rename(String draft, String name);

  /// Um nó do [component]; sem ele, um terminal comum. Devolve o id dele.
  Future<String> add(String draft, Rect frame, {String? component});

  /// O nome, o comando e a pasta de um terminal comum; vazios, os padrões.
  Future<void> setShell(
    String draft,
    String node, {
    required String name,
    required String command,
    required String folder,
  });

  /// Todos os que andaram num gesto, de uma vez.
  Future<void> place(String draft, Map<String, Rect> frames);

  Future<void> remove(String draft, String node);

  Future<void> link(String draft, String from, String to);

  Future<void> unlink(String draft, EdgeLink link);

  /// Ida, ida e volta, volta.
  Future<void> turn(String draft, EdgeLink link);

  /// Nulo tira o limite.
  Future<void> limit(String draft, EdgeLink link, int? maxSends);

  /// Com o nome de outro já salvo, só grava com [replace].
  Future<TemplateSaved> save(String draft, {required bool replace});

  /// Joga fora o que não foi salvo.
  Future<void> close(String draft);
}

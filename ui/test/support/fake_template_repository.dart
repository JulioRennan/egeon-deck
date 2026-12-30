import 'dart:async';
import 'dart:ui';

import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:egeon_deck/features/template/domain/entities/template_board.dart';
import 'package:egeon_deck/features/template/domain/errors/template_error.dart';
import 'package:egeon_deck/features/template/domain/repository/template_repository.dart';

/// O template aberto em memória: aplica o mínimo de cada edição, guarda cada
/// comando em [calls] e recusa com [refuse] quando dado.
class FakeTemplateRepository implements TemplateRepository {
  FakeTemplateRepository({this.board = const TemplateBoard()});

  TemplateBoard board;
  final calls = <String>[];
  String? refuse;

  /// Os nomes já usados por outros templates.
  final taken = <String>{};
  final _changes = StreamController<TemplateBoard>.broadcast();
  var _opened = 0;

  void push(TemplateBoard next) {
    board = next;
    _changes.add(next);
  }

  void _edit({
    String? name,
    List<TemplateNode>? nodes,
    List<EdgeLink>? links,
    bool dirty = true,
  }) => push(
    TemplateBoard(
      name: name ?? board.name,
      origin: board.origin,
      dirty: dirty,
      nodes: nodes ?? board.nodes,
      links: links ?? board.links,
    ),
  );

  void _command(String call) {
    calls.add(call);
    if (refuse case final message?) throw TemplateRefused(message);
  }

  static String _at(Rect r) =>
      '${r.left.round()},${r.top.round()} '
      '${r.width.round()}x${r.height.round()}';

  @override
  Future<String> open(TemplateSource source) async {
    _command(switch (source) {
      BlankTemplate() => 'open',
      SavedTemplate(:final name) => 'open template $name',
      BenchCopy(:final workbenchId) => 'open bench $workbenchId',
    });
    return 'draft-${++_opened}';
  }

  @override
  Stream<TemplateBoard> watch(String draft) async* {
    yield board;
    yield* _changes.stream;
  }

  @override
  Future<void> rename(String draft, String name) async {
    _command('rename $name');
    _edit(name: name);
  }

  @override
  Future<String> add(String draft, Rect frame, {String? component}) async {
    _command('add ${component ?? '-'} ${_at(frame)}');
    final id = component ?? 'sh';
    _edit(
      nodes: [
        ...board.nodes,
        TemplateNode(
          id: id,
          kind: component == null ? NodeKind.shell : NodeKind.agent,
          frame: frame,
          port: true,
        ),
      ],
    );
    return id;
  }

  @override
  Future<void> setShell(
    String draft,
    String node, {
    required String name,
    required String command,
    required String folder,
  }) async => _command('shell $node [$name] [$command] [$folder]');

  @override
  Future<void> place(String draft, Map<String, Rect> frames) async {
    for (final e in frames.entries) {
      _command('place ${e.key} ${_at(e.value)}');
    }
  }

  @override
  Future<void> remove(String draft, String node) async {
    _command('remove $node');
    _edit(
      nodes: [
        for (final n in board.nodes)
          if (n.id != node) n,
      ],
    );
  }

  @override
  Future<void> link(String draft, String from, String to) async {
    _command('link $from $to');
    _edit(
      links: [
        ...board.links,
        EdgeLink(a: from, b: to, aToB: true, bToA: false),
      ],
    );
  }

  @override
  Future<void> unlink(String draft, EdgeLink link) async =>
      _command('unlink ${link.a} ${link.b}');

  @override
  Future<void> turn(String draft, EdgeLink link) async =>
      _command('turn ${link.a} ${link.b}');

  @override
  Future<void> limit(String draft, EdgeLink link, int? maxSends) async =>
      _command('limit ${link.a} ${link.b} $maxSends');

  @override
  Future<TemplateSaved> save(String draft, {required bool replace}) async {
    _command('save${replace ? ' replace' : ''}');
    final exists = !replace && taken.contains(board.name);
    if (!exists) {
      push(
        TemplateBoard(
          name: board.name,
          origin: board.name,
          nodes: board.nodes,
          links: board.links,
        ),
      );
    }
    return (name: board.name, exists: exists);
  }

  @override
  Future<void> close(String draft) async => _command('close $draft');
}

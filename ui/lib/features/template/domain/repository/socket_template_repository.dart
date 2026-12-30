import 'dart:ui';

import '../../../../core/adapters/egeon_socket_client.dart';
import '../../../../core/adapters/event_parsing.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import '../entities/template_board.dart';
import '../errors/template_error.dart';
import 'template_repository.dart';

/// Os comandos `template_*` e o tópico `template/<id>`.
class SocketTemplateRepository implements TemplateRepository {
  const SocketTemplateRepository(this._client);

  final EgeonSocketClient _client;

  Future<EgeonMessage> _request(String cmd, EgeonMessage args) => _client
      .request(cmd, args)
      .failingAs(refused: TemplateRefused.new, offline: TemplateOffline.new);

  Future<EgeonMessage> _edit(String draft, EgeonMessage edit) =>
      _request('template_edit', {'draft': draft, 'edit': edit});

  static EgeonMessage _rect(Rect r) => {
    'x': r.left,
    'y': r.top,
    'w': r.width,
    'h': r.height,
  };

  @override
  Future<String> open(TemplateSource source) async {
    final reply = await _request('template_open', switch (source) {
      BlankTemplate() => const {},
      SavedTemplate(:final name) => {'template': name},
      BenchCopy(:final workbenchId) => {'workbench': workbenchId},
    });
    return reply['draft']! as String;
  }

  @override
  Stream<TemplateBoard> watch(String draft) => _client
      .subscribe('template/$draft')
      .parsed('template/$draft', TemplateBoard.fromMap);

  @override
  Future<void> rename(String draft, String name) =>
      _edit(draft, {'op': 'rename', 'name': name});

  @override
  Future<String> add(String draft, Rect frame, {String? component}) async {
    final reply = await _edit(draft, {
      'op': 'add',
      'component': ?component,
      'frame': _rect(frame),
    });
    return reply['node']! as String;
  }

  @override
  Future<void> setShell(
    String draft,
    String node, {
    required String name,
    required String command,
    required String folder,
  }) => _edit(draft, {
    'op': 'set_shell',
    'node': node,
    'name': name,
    if (command.isNotEmpty) 'command': command,
    if (folder.isNotEmpty) 'cwd': folder,
  });

  @override
  Future<void> place(String draft, Map<String, Rect> frames) => _edit(draft, {
    'op': 'place',
    'frames': [
      for (final e in frames.entries) {'node': e.key, 'frame': _rect(e.value)},
    ],
  });

  @override
  Future<void> remove(String draft, String node) =>
      _edit(draft, {'op': 'remove', 'node': node});

  @override
  Future<void> link(String draft, String from, String to) =>
      _edit(draft, {'op': 'link', 'from': from, 'to': to});

  Future<void> _pair(
    String draft,
    String op,
    EdgeLink link, [
    EgeonMessage more = const {},
  ]) => _edit(draft, {'op': op, 'from': link.a, 'to': link.b, ...more});

  @override
  Future<void> unlink(String draft, EdgeLink link) =>
      _pair(draft, 'unlink', link);

  @override
  Future<void> turn(String draft, EdgeLink link) => _pair(draft, 'turn', link);

  @override
  Future<void> limit(String draft, EdgeLink link, int? maxSends) =>
      _pair(draft, 'limit', link, {'max_sends': ?maxSends});

  @override
  Future<TemplateSaved> save(String draft, {required bool replace}) async {
    final reply = await _request('template_save', {
      'draft': draft,
      'replace': replace,
    });
    return (
      name: reply['template']! as String,
      exists: reply['exists'] as bool? ?? false,
    );
  }

  @override
  Future<void> close(String draft) =>
      _request('template_close', {'draft': draft});
}

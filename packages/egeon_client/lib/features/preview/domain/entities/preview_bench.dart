/// O perfil persistente do navegador em que a prévia web abre (o mesmo dos
/// nós web): o login do claude.ai e do Figma vale nos dois.
class PreviewProfile {
  const PreviewProfile({required this.name, required this.id});

  factory PreviewProfile.fromMap(Map<String, Object?> map) => PreviewProfile(
    name: map['name'] as String? ?? '',
    id: map['id'] as String,
  );

  final String name;

  /// O UUID do armazenamento do navegador.
  final String id;
}

/// Um arquivo que um agente gravou: a prévia web recarrega por ele.
typedef PreviewWrite = ({
  String node,
  String path,
  DateTime? at,
  int added,
  int removed,
});

/// O que se gravou entre um quadro da bancada e o seguinte.
class FreshWrites {
  Map<(String, String), (DateTime?, int, int)>? _seen;

  /// O que [board] traz gravado por último: [fresh] diz se foi depois do quadro
  /// anterior. Nulo, nada mudou.
  ({PreviewWrite write, bool fresh})? next(PreviewBench board) {
    final seen = _seen;
    _seen = {
      for (final w in board.writes)
        (w.node, w.path): (w.at, w.added, w.removed),
    };
    PreviewWrite? last;
    for (final w in board.writes) {
      if (seen?[(w.node, w.path)] == (w.at, w.added, w.removed)) continue;
      final (at, before) = (w.at, last?.at);
      if (last == null ||
          (at != null && (before == null || at.isAfter(before)))) {
        last = w;
      }
    }
    return last == null ? null : (write: last, fresh: seen != null);
  }
}

/// O que a prévia lê do tópico `files/<bancada>`: a raiz, os agentes, o
/// perfil do navegador e quem gravou o quê.
class PreviewBench {
  const PreviewBench({
    this.root = '',
    this.agents = const [],
    this.profile,
    this.writes = const [],
  });

  factory PreviewBench.fromMap(Map<String, Object?> map) => PreviewBench(
    root: map['root'] as String? ?? '',
    agents: [
      for (final a in map['agents'] as List<Object?>? ?? const [])
        if (a case final String node) node,
    ],
    profile: switch (map['web_profile']) {
      final Map<String, Object?> profile => PreviewProfile.fromMap(profile),
      _ => null,
    },
    writes: [
      for (final c in map['changes'] as List<Object?>? ?? const [])
        if (c case final Map<String, Object?> change)
          for (final f in change['files'] as List<Object?>? ?? const [])
            if (f case final Map<String, Object?> file)
              (
                node: change['node']! as String,
                path: file['path']! as String,
                at: DateTime.tryParse(file['at'] as String? ?? ''),
                added: (file['added'] as num?)?.toInt() ?? 0,
                removed: (file['removed'] as num?)?.toInt() ?? 0,
              ),
    ],
  );

  final String root;
  final List<String> agents;
  final PreviewProfile? profile;
  final List<PreviewWrite> writes;
}

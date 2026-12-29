/// O que uma aba do grupo mostra (decisão 98). No layout a aba é uma string,
/// e o tipo vem do começo: `preview:<caminho>` é a prévia do markdown,
/// `http://…`/`https://…` a prévia web, o resto um arquivo.
sealed class EditorTab {
  const EditorTab();

  factory EditorTab.of(String tab) {
    if (tab.startsWith(previewPrefix)) {
      return PreviewTab(tab.substring(previewPrefix.length));
    }
    if (tab.startsWith('http://') || tab.startsWith('https://')) {
      return WebTab(tab);
    }
    return FileTab(tab);
  }

  static const previewPrefix = 'preview:';

  /// A aba da prévia de [path].
  static String preview(String path) => '$previewPrefix$path';

  /// O arquivo que a aba mostra (o próprio, ou o markdown da prévia); nulo na
  /// web.
  String? get filePath => switch (this) {
    FileTab(:final path) || PreviewTab(:final path) => path,
    WebTab() => null,
  };

  /// O nome da aba: o do arquivo, ou o endereço sem o esquema.
  String get title => switch (this) {
    FileTab(:final path) || PreviewTab(:final path) => path.split('/').last,
    WebTab(:final url) => webTitle(url),
  };

  /// `localhost:5173/carrinho` de `http://localhost:5173/carrinho`.
  /// A aba nova do `> Abrir prévia web`: a barra abre com o foco, para o
  /// endereço do servidor.
  static const blankWeb = 'http://localhost/';

  static String webTitle(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return url;
    final port = uri.hasPort ? ':${uri.port}' : '';
    final path = uri.path == '/' ? '' : uri.path;
    return '${uri.host}$port$path';
  }
}

final class FileTab extends EditorTab {
  const FileTab(this.path);

  final String path;
}

final class PreviewTab extends EditorTab {
  const PreviewTab(this.path);

  final String path;
}

final class WebTab extends EditorTab {
  const WebTab(this.url);

  final String url;
}

/// A página que abre na prévia web do arquivo (decisão 98).
bool isHtmlPath(String path) {
  final name = path.toLowerCase();
  return name.endsWith('.html') || name.endsWith('.htm');
}

/// O que abre direto na prévia, e não no texto: markdown e HTML.
bool opensInPreview(String path) => isMarkdownPath(path) || isHtmlPath(path);

/// O markdown que abre na prévia (decisão 98).
bool isMarkdownPath(String path) {
  final name = path.toLowerCase();
  return name.endsWith('.md') ||
      name.endsWith('.markdown') ||
      name.endsWith('.mdx');
}

/// Um grupo de editores: as abas (caminhos relativos à raiz, prévias e
/// endereços, ver [EditorTab]) e a ativa.
class EditorGroup {
  const EditorGroup({this.tabs = const [], this.active});

  factory EditorGroup.fromMap(Map<String, Object?> map) => EditorGroup(
    tabs: [
      for (final t in map['tabs'] as List<Object?>? ?? const []) t! as String,
    ],
    active: map['active'] as String?,
  );

  final List<String> tabs;
  final String? active;

  Map<String, Object?> toMap() => {'tabs': tabs, 'active': active};
}

/// A janela de prévia que o agente abriu (decisão 101): à vista (`preview`)
/// ou fechada (`editor`, o nome antigo no fio). É à parte do painel Arquivos.
enum SidePane {
  editor('editor'),
  preview('preview');

  const SidePane(this.wire);

  final String wire;

  /// Ausente ou desconhecido é o editor.
  static SidePane fromWire(Object? raw) => values.firstWhere(
    (pane) => pane.wire == raw,
    orElse: () => SidePane.editor,
  );
}

/// O grupo de editores da bancada, o mesmo ao lado do canvas, ao lado do chat
/// e na tela inteira. O core só guarda; quem muda é a UI (`files_layout`).
/// O editor da bancada como o `workspaces` o conta: o [layout] e a pasta da
/// bancada ([root], absoluta), que valem sem o `files/<bancada>` assinado.
typedef BenchEditor = ({EditorLayout layout, String root});

class EditorLayout {
  const EditorLayout({
    this.side = false,
    this.sideWidth = defaultSideWidth,
    this.focused = 0,
    this.history = false,
    this.groups = const [EditorGroup()],
    this.openedBy = const {},
    this.pane = SidePane.editor,
    this.previewWidth = defaultPreviewWidth,
    this.preview = const EditorGroup(),
  });

  factory EditorLayout.fromMap(Map<String, Object?>? map) {
    if (map == null) return const EditorLayout();
    final groups = [
      for (final g in map['groups'] as List<Object?>? ?? const [])
        EditorGroup.fromMap(g! as Map<String, Object?>),
    ];
    final safe = groups.isEmpty ? const [EditorGroup()] : groups;
    final focused = (map['focused'] as num?)?.toInt() ?? 0;
    return EditorLayout(
      side: map['side'] as bool? ?? false,
      sideWidth: (map['side_width'] as num?)?.toDouble() ?? defaultSideWidth,
      focused: focused.clamp(0, safe.length - 1),
      history: map['history'] as bool? ?? false,
      groups: safe,
      openedBy: {
        for (final e
            in (map['opened_by'] as Map<String, Object?>? ?? const {}).entries)
          if (e.value case final String node) e.key: node,
      },
      pane: SidePane.fromWire(map['pane']),
      previewWidth:
          (map['preview_width'] as num?)?.toDouble() ?? defaultPreviewWidth,
      preview: switch (map['preview']) {
        final Map<String, Object?> window => EditorGroup.fromMap(window),
        _ => const EditorGroup(),
      },
    );
  }

  static const defaultSideWidth = 760.0;
  static const defaultPreviewWidth = 560.0;

  final bool side;
  final double sideWidth;
  final int focused;
  final bool history;
  final List<EditorGroup> groups;

  /// Quem abriu cada aba (o nó do terminal ou do chat do link clicado,
  /// decisão 98; o `egeon preview`, decisões 100 e 101): o card dele mostra
  /// "localhost:5173 aberto à direita".
  final Map<String, String> openedBy;

  /// A janela de prévia à vista ou fechada (decisão 101).
  final SidePane pane;

  /// A largura da janela de prévia.
  final double previewWidth;

  /// A janela de prévia: as abas que o agente abriu, fora dos [groups] do
  /// editor.
  final EditorGroup preview;

  /// A janela de prévia à vista, à direita da bancada: independe do painel
  /// Arquivos, então trocar de painel não a fecha.
  bool get showsPreview => pane == SidePane.preview && preview.tabs.isNotEmpty;

  /// O agente que abriu [url], se a aba ainda está aberta.
  String? openerOf(String url) =>
      openPaths.contains(url) ? openedBy[url] : null;

  bool get split => groups.length > 1;

  EditorGroup get focusedGroup => groups[focused];

  /// A aba ativa do grupo com foco (o caminho, numa aba de arquivo).
  String? get activePath => focusedGroup.active;

  /// O arquivo que a aba ativa mostra: o dela ou o markdown da prévia.
  String? get activeDocument => switch (activePath) {
    final tab? => EditorTab.of(tab).filePath,
    null => null,
  };

  /// O arquivo da aba ativa do grupo com foco, se ela é de arquivo.
  String? get activeFile => switch (activePath) {
    final tab? => switch (EditorTab.of(tab)) {
      FileTab(:final path) => path,
      _ => null,
    },
    null => null,
  };

  /// Todas as abas abertas, do editor e da janela de prévia, sem repetir.
  Set<String> get openPaths => {
    for (final g in groups) ...g.tabs,
    ...preview.tabs,
  };

  Map<String, Object?> toMap() => {
    'side': side,
    'side_width': sideWidth,
    'focused': focused,
    'history': history,
    'groups': [for (final g in groups) g.toMap()],
    'pane': pane.wire,
    'preview_width': previewWidth,
    'preview': preview.toMap(),
    // Só o das abas que ainda estão abertas; sem nenhum, o campo nem vai.
    if (_openedNow case final opened when opened.isNotEmpty)
      'opened_by': opened,
  };

  Map<String, String> get _openedNow => {
    for (final e in openedBy.entries)
      if (openPaths.contains(e.key)) e.key: e.value,
  };

  /// [url] aberta por [node].
  EditorLayout openedByNode(String url, String node) =>
      _with(openedBy: {..._openedNow, url: node});

  EditorLayout _with({
    bool? side,
    double? sideWidth,
    int? focused,
    bool? history,
    List<EditorGroup>? groups,
    Map<String, String>? openedBy,
    SidePane? pane,
    double? previewWidth,
    EditorGroup? preview,
  }) => EditorLayout(
    side: side ?? this.side,
    sideWidth: sideWidth ?? this.sideWidth,
    focused: focused ?? this.focused,
    history: history ?? this.history,
    groups: groups ?? this.groups,
    openedBy: openedBy ?? this.openedBy,
    pane: pane ?? this.pane,
    previewWidth: previewWidth ?? this.previewWidth,
    preview: preview ?? this.preview,
  );

  /// O painel Arquivos aberto ou fechado; a janela de prévia fica como está.
  EditorLayout withSide(bool open) => _with(side: open);

  /// A janela de prévia com a aba [tab] ativa (o card do agente).
  EditorLayout showingPreview(String tab) => _with(
    pane: SidePane.preview,
    preview: EditorGroup(tabs: preview.tabs, active: tab),
  );

  /// Fecha a aba [tab] da janela de prévia; a última fecha a janela.
  EditorLayout closingPreview(String tab) {
    final tabs = [...preview.tabs];
    final at = tabs.indexOf(tab);
    if (at < 0) return this;
    tabs.removeAt(at);
    if (tabs.isEmpty) {
      return _with(pane: SidePane.editor, preview: const EditorGroup());
    }
    final active = preview.active == tab
        ? tabs[at.clamp(0, tabs.length - 1)]
        : preview.active;
    return _with(
      preview: EditorGroup(tabs: tabs, active: active),
    );
  }

  /// Na janela de prévia, a aba [from] passa a ser [to] (o endereço digitado
  /// na barra da prévia web); quem a abriu continua dono dela.
  EditorLayout replacingPreview(String from, String to) => _with(
    preview: EditorGroup(
      tabs: [
        for (final t in preview.tabs)
          if (t == from && !preview.tabs.contains(to)) to else if (t != from) t,
      ],
      active: preview.active == from ? to : preview.active,
    ),
    openedBy: {
      for (final e in openedBy.entries) (e.key == from ? to : e.key): e.value,
    },
  );

  EditorLayout withSideWidth(double width) => _with(sideWidth: width);

  EditorLayout withPreviewWidth(double width) => _with(previewWidth: width);

  EditorLayout withHistory(bool open) => _with(history: open);

  EditorLayout focusing(int group) =>
      _with(focused: group.clamp(0, groups.length - 1));

  /// Abre [path] no grupo com foco ou, com [beside], no outro grupo (criando a
  /// divisão se não houver). Abrir também abre o painel ao lado.
  EditorLayout opening(String path, {bool beside = false}) {
    var target = focused;
    var all = [...groups];
    if (beside) {
      if (all.length == 1) all.add(const EditorGroup());
      target = focused == 0 ? 1 : 0;
    }
    final group = all[target];
    all[target] = EditorGroup(
      tabs: group.tabs.contains(path) ? group.tabs : [...group.tabs, path],
      active: path,
    );
    return _with(side: true, focused: target, groups: all);
  }

  /// Ativa a aba [path] do grupo [group].
  EditorLayout activating(int group, String path) {
    final all = [...groups];
    all[group] = EditorGroup(tabs: all[group].tabs, active: path);
    return _with(focused: group, groups: all);
  }

  /// A aba [from] passa a ser [to] onde estiver (a URL digitada na barra da
  /// prévia web); se [to] já estava aberta no grupo, fica uma só.
  EditorLayout replacing(String from, String to) => _with(
    groups: [
      for (final g in groups)
        EditorGroup(
          tabs: [
            for (final t in g.tabs)
              if (t == from && !g.tabs.contains(to)) to else if (t != from) t,
          ],
          active: g.active == from ? to : g.active,
        ),
    ],
    openedBy: {
      for (final e in openedBy.entries) (e.key == from ? to : e.key): e.value,
    },
  );

  /// No grupo com foco, a aba [from] dá lugar a [to] na mesma posição (o
  /// ⌘⇧V entre a prévia e o texto), ativa; se [to] já estava no grupo, sai
  /// de onde estava.
  EditorLayout swapping(String from, String to) {
    final group = focusedGroup;
    final all = [...groups];
    all[focused] = EditorGroup(
      tabs: [
        for (final t in group.tabs)
          if (t == from) to else if (t != to) t,
      ],
      active: to,
    );
    return _with(groups: all);
  }

  /// Fecha a aba; a última de um grupo que não é o único tira a divisão.
  EditorLayout closing(int group, String path) {
    final all = [...groups];
    final tabs = [...all[group].tabs];
    final at = tabs.indexOf(path);
    if (at < 0) return this;
    tabs.removeAt(at);
    if (tabs.isEmpty && all.length > 1) {
      all.removeAt(group);
      return _with(focused: 0, groups: all);
    }
    final active = all[group].active == path
        ? (tabs.isEmpty ? null : tabs[at.clamp(0, tabs.length - 1)])
        : all[group].active;
    all[group] = EditorGroup(tabs: tabs, active: active);
    return _with(groups: all);
  }

  /// ⌘\: divide abrindo a aba ativa no segundo grupo; dividido, junta tudo no
  /// primeiro.
  EditorLayout toggledSplit() {
    if (split) {
      final tabs = <String>[
        for (final g in groups) ...g.tabs,
      ].fold<List<String>>([], (acc, t) => acc.contains(t) ? acc : [...acc, t]);
      return _with(
        focused: 0,
        groups: [EditorGroup(tabs: tabs, active: focusedGroup.active)],
      );
    }
    final active = groups.first.active;
    return _with(
      focused: 1,
      groups: [
        groups.first,
        EditorGroup(tabs: [?active], active: active),
      ],
    );
  }

  /// Tira um caminho de todos os grupos (o arquivo foi apagado e fechado).
  EditorLayout forgetting(String path) {
    var next = this;
    for (var g = groups.length - 1; g >= 0; g--) {
      if (next.groups.length > g && next.groups[g].tabs.contains(path)) {
        next = next.closing(g, path);
      }
    }
    return next;
  }
}

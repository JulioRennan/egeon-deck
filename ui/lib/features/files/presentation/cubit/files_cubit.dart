import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/entities/message_quote.dart';
import '../../domain/entities/editor_layout.dart';
import '../../domain/entities/files_board.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/edit_files.dart';
import '../../domain/usecase/quote_in_chat.dart';
import '../../domain/usecase/watch_files.dart';
import '../../../../core/domain/repository/web_previews.dart';
import '../../domain/usecase/open_in_browser.dart';
import '../../domain/usecase/web_preview_requests.dart';
import 'files_session.dart';

part 'files_state.dart';

/// Um pedido de levar o cursor à linha [line] (1-based) de [path].
typedef FileReveal = ({String path, int line});

/// Os arquivos de uma bancada: dono do grupo de editores e da assinatura de
/// `files/<bancada>`, que só fica aberta com o editor na tela (a tela inteira
/// ou o painel ao lado): fora dela, o layout vem do `workspaces`. O layout é
/// da UI (o core só guarda): cada mudança vale na tela na hora e vai ao core
/// inteira; o próximo quadro do core confirma.
class FilesCubit extends Cubit<FilesState> {
  FilesCubit({
    required this.workbenchId,
    required this._watch,
    required WatchEditorLayout watchEditor,
    required this._edit,
    required this._chat,
    required this._session,
    WebPreviewRequests? previews,
    this._browser,
  }) : super(const FilesWaiting()) {
    _editorSubscription = watchEditor(workbenchId).listen((editor) {
      _editor = editor;
      if (!isClosed) _follow();
    });
    _previewSubscription = previews?.requests().listen((request) {
      if (isClosed) return;
      final opened = layout.opening(request.url);
      _apply(switch (request.opener) {
        final node? => opened.openedByNode(request.url, node),
        null => opened,
      });
    });
  }

  StreamSubscription<WebPreviewRequest>? _previewSubscription;
  final OpenInBrowser? _browser;

  /// "Abrir no navegador" da aba web onde não há página nativa.
  Future<void> openInBrowser(String url) async {
    try {
      await _browser?.call(url);
    } on FilesError catch (error) {
      if (!_failures.isClosed) _failures.add(error);
    }
  }

  /// O agente que abriu a prévia web [url] (o link dele no chat ou no
  /// terminal), pelo `openedBy` do layout.
  String? openerOf(String url) => layout.openerOf(url);

  final String workbenchId;

  /// A pasta da bancada, absoluta (vazia antes do primeiro quadro).
  String get root => _editor?.root ?? state.root;

  /// Para quem vai o "Mandar para" das linhas que ninguém editou: o agente
  /// do composer do chat e, sem ele, o primeiro agente da bancada.
  String? get defaultAgent =>
      _chat.focusAgent ?? state.board?.agents.firstOrNull;
  final WatchFilesBoard _watch;
  StreamSubscription<BenchEditor>? _editorSubscription;
  StreamSubscription<FilesBoard>? _subscription;

  /// O que o `workspaces` conta do editor, e se a bancada está no modo
  /// Arquivos (o editor sempre na tela).
  BenchEditor? _editor;
  var _full = false;

  /// A bancada está (ou não) no modo Arquivos.
  void showFull(bool full) {
    if (_full == full) return;
    _full = full;
    _follow();
  }

  /// Assina o `files/<bancada>` quando o editor entra na tela e solta quando
  /// sai. Assinado, o layout do quadro (com o da tela por cima) decide; antes
  /// do primeiro quadro e solto, o do `workspaces`.
  void _follow() {
    final shown = switch (state) {
      FilesShown(:final board) => board.layout,
      _ => _pendingLayout ?? _editor?.layout ?? const EditorLayout(),
    };
    if (_full || shown.side) {
      _subscription ??= _watch(workbenchId).listen(_received);
      return;
    }
    unawaited(_subscription?.cancel());
    _subscription = null;
    _core = null;
    final hidden = FilesHidden(shown, _editor?.root ?? state.root);
    if (state case FilesHidden(:final layout, :final root)
        when identical(layout, hidden.layout) && root == hidden.root) {
      return;
    }
    emit(hidden);
  }

  void _received(FilesBoard board) {
    _core = board;
    if (isClosed) return;
    final before = switch (state) {
      FilesWaiting() => null,
      final state => state.layout,
    };
    final pending = _pendingLayout;
    emit(FilesShown(pending == null ? board : board.withLayout(pending)));
    _follow();
    // O primeiro quadro (a bancada que acabou de entrar na tela) não é
    // pedido de agora: o que ele já trazia aberto fica onde está.
    if (before == null || _openedByAgent.isClosed) return;
    for (final tab in layout.openedBy.keys) {
      if (layout.openerOf(tab) != null && before.openerOf(tab) == null) {
        _openedByAgent.add(tab);
      }
    }
  }

  final _openedByAgent = StreamController<String>.broadcast();

  /// A aba que um agente acabou de abrir (`egeon preview`, decisão 100),
  /// quando o core a conta: na tela inteira, a bancada vai para o painel ao
  /// lado.
  Stream<String> get openedByAgent => _openedByAgent.stream;

  final EditFiles _edit;
  final QuoteInChat _chat;
  final FilesSession _session;

  /// O último quadro do core e o layout mudado na tela que ele ainda não
  /// confirmou: um evento que já vinha a caminho traz o layout de antes, e
  /// não pode desfazer o clique. Vale até a resposta do último
  /// `files_layout` (o core manda o evento antes dela).
  FilesBoard? _core;
  EditorLayout? _pendingLayout;
  var _asked = 0;

  /// "Citar no composer": o chip no composer da bancada.
  void cite(MessageQuote quote) => _chat.cite(quote);

  /// "Mandar para" [node]: o chip e o agente no Para do composer.
  void sendTo(String node, MessageQuote quote) => _chat.sendTo(node, quote);

  /// "Ver turno na conversa": o chat rola até a mensagem [messageKey].
  void showTurn(String messageKey) => _chat.showTurn(messageKey);
  final _failures = StreamController<FilesError>.broadcast();
  final _reveals = StreamController<FileReveal>.broadcast();
  FileReveal? _pending;

  /// "Leve o cursor a esta linha": da busca, do ⌘P, do histórico. O editor
  /// que já está aberto escuta; o que ainda vai nascer pega com [takeReveal].
  Stream<FileReveal> get reveals => _reveals.stream;

  void reveal(String path, int line) {
    final request = (path: path, line: line);
    _pending = request;
    if (!_reveals.isClosed) _reveals.add(request);
  }

  /// O pedido de linha que esperava o editor de [path] nascer.
  int? takeReveal(String path) {
    final pending = _pending;
    if (pending == null || pending.path != path) return null;
    _pending = null;
    return pending.line;
  }

  final _saves = StreamController<void>.broadcast();

  /// "Salvar" do ⌘P: o editor ativo do grupo com foco grava.
  Stream<void> get saves => _saves.stream;

  void requestSave() {
    if (!_saves.isClosed) _saves.add(null);
  }

  /// O editor de [path] já levou o cursor: o pedido não vale mais.
  void revealed(String path) {
    if (_pending?.path == path) _pending = null;
  }

  /// Cada comando recusado, uma vez.
  Stream<FilesError> get failures => _failures.stream;

  EditorLayout get layout => switch (state) {
    FilesWaiting() => _pendingLayout ?? _editor?.layout ?? const EditorLayout(),
    final state => state.layout,
  };

  /// Abre [path] no grupo com foco ou, com [beside], no outro.
  void open(String path, {bool beside = false}) =>
      _apply(layout.opening(path, beside: beside));

  /// A prévia do markdown ou HTML [path] (decisão 98), como aba do grupo
  /// com foco.
  void openPreview(String path, {bool beside = false}) =>
      open(EditorTab.preview(path), beside: beside);

  /// O arquivo escolhido na árvore, no ⌘P, num chip do chat ou nas mudanças:
  /// `.md` e `.html` abrem na prévia, o resto no editor; com [text] (o
  /// ⌥-clique), o texto sempre.
  void openFile(String path, {bool beside = false, bool text = false}) =>
      text || !opensInPreview(path)
      ? open(path, beside: beside)
      : openPreview(path, beside: beside);

  /// ⌘⇧V: do `.md` ou `.html` ativo vai à prévia, da prévia ao texto, na
  /// mesma posição do grupo. Falso quando a aba ativa não é nenhum dos dois.
  bool togglePreview() {
    final active = layout.activePath;
    if (active == null) return false;
    final other = switch (EditorTab.of(active)) {
      FileTab(:final path) when opensInPreview(path) => EditorTab.preview(path),
      PreviewTab(:final path) => path,
      _ => null,
    };
    if (other == null) return false;
    _apply(layout.swapping(active, other));
    return true;
  }

  /// A aba [from] vira [to] (o endereço digitado na prévia web).
  void retab(String from, String to) {
    if (from != to) _apply(layout.replacing(from, to));
  }

  void activate(int group, String path) =>
      _apply(layout.activating(group, path));

  void closeTab(int group, String path) => _apply(layout.closing(group, path));

  /// Fechar [path] em [group] perde edição: há buffer não salvo e o arquivo
  /// não continua aberto no outro grupo.
  bool losesEdit(int group, String path) {
    if (_session.buffer(workbenchId, path) == null) return false;
    final groups = layout.groups;
    return ![
      for (var i = 0; i < groups.length; i++)
        if (i != group) ...groups[i].tabs,
    ].contains(path);
  }

  /// "Salvar" da pergunta ao fechar: grava o buffer e só então fecha. Se a
  /// gravação falha (conflito incluído), a aba fica, com o aviso.
  Future<void> saveAndClose(int group, String path) async {
    final buffer = _session.buffer(workbenchId, path);
    if (buffer == null) return closeTab(group, path);
    _session.writing[(workbenchId, path)] = buffer.text;
    try {
      await _edit.save(path, text: buffer.text, version: buffer.base);
      if (_session.buffer(workbenchId, path)?.text == buffer.text) {
        _session.drop(workbenchId, path);
      }
      if (!isClosed) closeTab(group, path);
    } on FilesError catch (error) {
      if (!_failures.isClosed) _failures.add(error);
    } finally {
      _session.writing.remove((workbenchId, path));
    }
  }

  /// "Descartar" da pergunta ao fechar.
  void discardAndClose(int group, String path) {
    _session.drop(workbenchId, path);
    closeTab(group, path);
  }

  void focus(int group) {
    if (layout.focused != group) _apply(layout.focusing(group));
  }

  void toggleSplit() => _apply(layout.toggledSplit());

  void setSide(bool open) {
    if (layout.side != open) _apply(layout.withSide(open));
  }

  /// ⌘⇧E e o botão de arquivos: com a janela de prévia à vista, o painel
  /// passa ao editor (decisão 101); senão, abre ou fecha.
  void toggleSide() => _apply(
    layout.showsPreview
        ? layout.showingEditor()
        : layout.withSide(!layout.side),
  );

  /// A aba [tab] na janela de prévia (a aba clicada, o card do agente).
  void showPreview(String tab) {
    if (layout.showsPreview && layout.preview.active == tab) return;
    _apply(layout.showingPreview(tab));
  }

  /// Fecha a aba [tab] da janela de prévia; a última fecha o painel.
  void closePreview(String tab) => _apply(layout.closingPreview(tab));

  /// Na janela de prévia, a aba [from] vira o endereço [to].
  void retabPreview(String from, String to) {
    if (from != to) _apply(layout.replacingPreview(from, to));
  }

  /// "Abrir no editor" da janela de prévia: a aba [tab] no editor, que volta
  /// ao painel como estava.
  void openInEditor(String tab) => open(tab);

  void setSideWidth(double width) => _apply(layout.withSideWidth(width));

  void toggleHistory() => _apply(layout.withHistory(!layout.history));

  void setHistory(bool open) {
    if (layout.history != open) _apply(layout.withHistory(open));
  }

  /// Fecha [path] em todos os grupos (a aba de um arquivo apagado).
  void forget(String path) => _apply(layout.forgetting(path));

  void _apply(EditorLayout next) {
    final board = state.board ?? FilesBoard(root: state.root);
    _pendingLayout = next;
    emit(FilesShown(board.withLayout(next)));
    _follow();
    unawaited(_store(next, ++_asked));
  }

  Future<void> _store(EditorLayout next, int asked) async {
    try {
      await _edit.layout(next);
      // O core guardou: é o que o `workspaces` vai contar. Vale até ele
      // contar, senão, sem o quadro assinado, o de antes reabriria o painel.
      _editor = (layout: next, root: _editor?.root ?? state.root);
    } on FilesError catch (error) {
      if (!_failures.isClosed) _failures.add(error);
    } finally {
      if (asked == _asked) {
        _pendingLayout = null;
        if (!isClosed) {
          // Confirmado, vale o do core (o que ele aparou); recusado, o de
          // antes volta.
          if (_core case final core?) emit(FilesShown(core));
          _follow();
        }
      }
    }
  }

  @override
  Future<void> close() async {
    await _editorSubscription?.cancel();
    await _subscription?.cancel();
    await _previewSubscription?.cancel();
    await _failures.close();
    await _reveals.close();
    await _saves.close();
    await _openedByAgent.close();
    return super.close();
  }
}

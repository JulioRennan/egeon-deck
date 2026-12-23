import 'dart:async';
import 'dart:ui';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/template_board.dart';
import '../../domain/errors/template_error.dart';
import '../../domain/usecase/edit_template.dart';
import '../../domain/usecase/open_template.dart';
import '../../domain/usecase/save_template.dart';
import '../../domain/usecase/watch_template.dart';

part 'template_state.dart';

/// O template aberto no modo canvas, um por casca: quem o abre está na barra
/// lateral, na biblioteca e no canvas da bancada. É dono da assinatura dele.
class TemplateCubit extends Cubit<TemplateState> {
  TemplateCubit({
    required this._open,
    required this._watch,
    required this._edit,
    required this._save,
  }) : super(const TemplateClosed());

  final OpenTemplate _open;
  final WatchTemplate _watch;
  final EditTemplate _edit;
  final SaveTemplate _save;

  StreamSubscription<TemplateBoard>? _boards;
  String? _draft;

  /// Sobe a cada abrir e fechar: a resposta de um pedido velho não vale.
  var _turn = 0;
  final _failures = StreamController<TemplateError>.broadcast();

  /// Cada comando que não deu certo, para a tela avisar.
  Stream<TemplateError> get failures => _failures.stream;

  TemplateOnScreen? get _onScreen => switch (state) {
    final TemplateOnScreen on => on,
    TemplateClosed() || TemplateOpening() => null,
  };

  /// Há mudança que fechar jogaria fora.
  bool get unsaved => switch (state) {
    TemplateEditing(:final board) => board.dirty && board.nodes.isNotEmpty,
    TemplateReading() || TemplateClosed() || TemplateOpening() => false,
  };

  Future<void> open(TemplateSource source) async {
    leave();
    final turn = ++_turn;
    emit(const TemplateOpening());
    final draft = await _try(() => _open(source));
    if (isClosed || turn != _turn) {
      if (draft != null) unawaited(_try(() => _open.close(draft)));
      return;
    }
    if (draft == null) {
      emit(const TemplateClosed());
      return;
    }
    _draft = draft;
    _boards = _watch(draft).listen(
      (board) => emit(
        state is TemplateReading
            ? TemplateReading(draft, board)
            : TemplateEditing(draft, board),
      ),
    );
  }

  /// Fecha sem salvar. Quem pergunta antes é a tela ([unsaved]).
  void leave() {
    _turn++;
    unawaited(_boards?.cancel());
    _boards = null;
    if (_draft case final draft?) {
      _draft = null;
      unawaited(_try(() => _open.close(draft)));
    }
    if (state is! TemplateClosed) emit(const TemplateClosed());
  }

  /// Do template salvo de volta para a edição.
  void edit() {
    if (state case TemplateReading(:final draft, :final board)) {
      emit(TemplateEditing(draft, board));
    }
  }

  Future<bool> rename(String name) async {
    final on = _onScreen;
    if (on == null) return false;
    return await _try(() async {
          await _edit.rename(on.draft, name);
          return true;
        }) ??
        false;
  }

  /// O id do nó novo; nulo, não deu.
  Future<String?> add(Offset corner, {String? component}) async {
    final on = _onScreen;
    if (on == null) return null;
    return _try(() => _edit.add(on.draft, corner, component: component));
  }

  Future<void> setShell(
    String node, {
    required String name,
    required String command,
    required String folder,
  }) async {
    final on = _onScreen;
    if (on == null) return;
    await _try(
      () => _edit.setShell(
        on.draft,
        node,
        name: name,
        command: command,
        folder: folder,
      ),
    );
  }

  /// Nulo, não deu; `exists`, o nome é de outro e nada foi gravado.
  Future<TemplateSaved?> save({bool replace = false}) async {
    final on = _onScreen;
    if (on == null) return null;
    final saved = await _try(() => _save(on.draft, replace: replace));
    if (isClosed) return null;
    // O quadro novo pode ter chegado antes da resposta: vale o da tela.
    final now = _onScreen;
    if (saved != null && !saved.exists && now?.draft == on.draft) {
      emit(TemplateReading(on.draft, now!.board));
    }
    return saved;
  }

  Future<T?> _try<T>(Future<T> Function() act) async {
    try {
      return await act();
    } on TemplateError catch (error) {
      if (!_failures.isClosed) _failures.add(error);
      return null;
    }
  }

  @override
  Future<void> close() async {
    await _boards?.cancel();
    await _failures.close();
    return super.close();
  }
}

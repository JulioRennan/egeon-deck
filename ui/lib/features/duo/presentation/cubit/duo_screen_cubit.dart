import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

part 'duo_screen_state.dart';

/// O que se vê do Duo. Com lugar, a conversa fica sempre à esquerda e [talk]
/// mostra as tarefas ao lado; numa janela estreita, é uma coisa por vez.
enum DuoTab { talk, jobs, benches, routines, memory }

/// O que está na tela no lugar da bancada: um Duo, a configuração dele ou todos
/// eles. Um só para a casca: o menu, a faixa das bancadas e a tela leem o mesmo.
class DuoScreenCubit extends Cubit<DuoScreenState> {
  DuoScreenCubit() : super(const DuoScreenClosed());

  final _drafts = StreamController<String>.broadcast();
  (String, String)? _draft;

  /// Um começo de frase para o campo da conversa ("No chat rápido, ").
  Stream<String> get drafts => _drafts.stream;

  /// Com [job], já na tarefa, de lista aberta.
  void show(String duo, {DuoTab tab = DuoTab.talk, String? job}) =>
      emit(DuoScreenOpen(duo, tab: job == null ? tab : DuoTab.jobs, job: job));

  void showTab(DuoTab tab) {
    if (state.duo case final duo?) emit(DuoScreenOpen(duo, tab: tab));
  }

  void configure(String duo) => emit(DuoScreenSettings(duo));

  void showAll() => emit(const DuoScreenAll());

  /// Leva [text] ao campo da conversa com [duo]. Numa janela estreita o campo
  /// só nasce com a aba: ele o busca em [takeDraft].
  void draft(String duo, String text) {
    _draft = (duo, text);
    if (state case DuoScreenOpen(tab: != DuoTab.talk)) showTab(DuoTab.talk);
    _drafts.add(text);
  }

  String? takeDraft(String duo) {
    final waiting = _draft;
    if (waiting?.$1 != duo) return null;
    _draft = null;
    return waiting?.$2;
  }

  void hide() {
    if (state.isOpen) emit(const DuoScreenClosed());
  }

  @override
  Future<void> close() {
    unawaited(_drafts.close());
    return super.close();
  }
}

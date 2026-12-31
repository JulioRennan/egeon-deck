import 'package:flutter_bloc/flutter_bloc.dart';

part 'duo_screen_state.dart';

/// O que se vê do Duo. Com lugar, a conversa fica sempre à esquerda e [talk]
/// mostra as tarefas ao lado; numa janela estreita, é uma coisa por vez.
enum DuoTab { talk, jobs, routines, memory }

/// Qual Duo está na tela, no lugar da bancada. Um só para a casca: o menu, a
/// faixa das bancadas e a tela leem o mesmo.
class DuoScreenCubit extends Cubit<DuoScreenState> {
  DuoScreenCubit() : super(const DuoScreenClosed());

  /// Com [job], já na tarefa, de lista aberta.
  void show(String duo, {DuoTab tab = DuoTab.talk, String? job}) =>
      emit(DuoScreenOpen(duo, tab: job == null ? tab : DuoTab.jobs, job: job));

  void showTab(DuoTab tab) {
    if (state.duo case final duo?) emit(DuoScreenOpen(duo, tab: tab));
  }

  void hide() {
    if (state is DuoScreenOpen) emit(const DuoScreenClosed());
  }
}

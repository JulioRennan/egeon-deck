import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/duo_agent.dart';
import '../../domain/entities/duo_profile.dart';
import '../../domain/errors/duo_error.dart';
import '../../domain/usecase/shape_duo.dart';

part 'duo_form_state.dart';

/// O formulário de criar e de ajustar um Duo.
class DuoFormCubit extends Cubit<DuoFormState> {
  DuoFormCubit(this._shape) : super(const DuoFormEditing()) {
    unawaited(_open());
  }

  final ShapeDuo _shape;

  Future<void> _open() async {
    try {
      final agent = await _shape.agent();
      emit(DuoFormEditing(agent));
    } on DuoError catch (error) {
      emit(DuoFormFailed(null, error));
    }
  }

  /// Verdadeiro, o core guardou.
  Future<bool> save(DuoProfile profile) => _run(() => _shape.save(profile));

  Future<bool> dismiss(String duo) => _run(() => _shape.dismiss(duo));

  Future<bool> _run(Future<void> Function() command) async {
    if (state.isSaving) return false;
    emit(DuoFormSaving(state.agent));
    try {
      await command();
      emit(DuoFormEditing(state.agent));
      return true;
    } on DuoError catch (error) {
      emit(DuoFormFailed(state.agent, error));
      return false;
    }
  }

  /// Mexeu no formulário: o erro de antes já não vale.
  void edited() {
    if (state is DuoFormFailed) emit(DuoFormEditing(state.agent));
  }

  @override
  void emit(DuoFormState state) {
    // Fechar a janela não desfaz o que já foi pedido.
    if (!isClosed) super.emit(state);
  }
}

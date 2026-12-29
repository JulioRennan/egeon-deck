import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/assistant_settings.dart';
import '../../domain/errors/assistant_error.dart';
import '../../domain/usecase/edit_assistant.dart';

part 'assistant_state.dart';

/// A IA do Egeon nas configurações: cada troca vale na hora.
class AssistantCubit extends Cubit<AssistantState> {
  AssistantCubit(this._edit) : super(const AssistantLoading()) {
    _load();
  }

  final EditAssistant _edit;

  Future<void> _load() async {
    try {
      final settings = await _edit.settings();
      if (!isClosed) emit(AssistantReady(settings));
    } on AssistantError catch (error) {
      if (!isClosed) emit(AssistantUnavailable(error));
    }
  }

  Future<void> choose(AssistantChoice choice) async {
    final before = state;
    if (before is! AssistantReady) return;
    final settings = before.settings;
    emit(
      AssistantReady(AssistantSettings(clis: settings.clis, choice: choice)),
    );
    try {
      await _edit(choice);
    } on AssistantError catch (error) {
      if (!isClosed) emit(AssistantNotSaved(settings, error));
    }
  }
}

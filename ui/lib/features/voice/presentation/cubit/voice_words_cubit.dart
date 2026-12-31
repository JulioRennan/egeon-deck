import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/voice_words.dart';
import '../../domain/errors/voice_error.dart';
import '../../domain/usecase/edit_voice_words.dart';

part 'voice_words_state.dart';

/// O dicionário de pronúncia nas Configurações: cada troca vale na hora.
class VoiceWordsCubit extends Cubit<VoiceWordsState> {
  VoiceWordsCubit(this._edit) : super(const VoiceWordsHidden()) {
    _subscription = _edit.watch().listen(
      (book) => emit(
        book.available
            ? VoiceWordsShown(book, voice: _voice(book))
            : const VoiceWordsHidden(),
      ),
      onError: (_) => emit(const VoiceWordsHidden()),
    );
  }

  final EditVoiceWords _edit;
  StreamSubscription<VoiceWords>? _subscription;

  String _voice(VoiceWords book) => switch (state) {
    VoiceWordsShown(:final voice) => voice,
    VoiceWordsHidden() => book.options.firstOrNull?.value ?? '',
  };

  void chooseVoice(String voice) {
    if (state case VoiceWordsShown(:final book)) {
      emit(VoiceWordsShown(book, voice: voice));
    }
  }

  /// Adiciona, ou corrige a que já existe. Diz se o core aceitou: a tela então
  /// limpa os campos.
  Future<bool> keep(String word, String spoken) => _try((shown) {
    final saved = shown.book.words.named(word);
    return saved == null
        ? _edit.add(shown.book, VoiceWord(word, spoken))
        : _edit.change(shown.book, VoiceWord(saved.word, spoken));
  });

  Future<bool> remove(String word) =>
      _try((shown) => _edit.remove(shown.book, word));

  Future<bool> allowAgents({required bool on}) =>
      _try((_) => _edit.allowAgents(on: on));

  Future<bool> listen(String spoken) =>
      _try((shown) => _edit.listen(spoken, voice: shown.voice));

  Future<bool> _try(Future<void> Function(VoiceWordsShown shown) act) async {
    final before = state;
    if (before is! VoiceWordsShown) return false;
    if (before is VoiceWordsRefused) {
      emit(VoiceWordsShown(before.book, voice: before.voice));
    }
    try {
      await act(before);
      return true;
    } on VoiceError catch (error) {
      if (state case VoiceWordsShown(:final book, :final voice)
          when !isClosed) {
        emit(VoiceWordsRefused(book, error, voice: voice));
      }
      return false;
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}

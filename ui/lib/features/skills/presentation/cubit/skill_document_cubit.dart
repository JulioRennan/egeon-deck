import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:egeon_client/features/skills/domain/entities/skill_document.dart';
import 'package:egeon_client/features/skills/domain/errors/skills_error.dart';
import 'package:egeon_client/features/skills/domain/usecase/skill_library.dart';

part 'skill_document_state.dart';

/// Uma skill da biblioteca, lida do core para mostrar ou editar. Sem nome, é
/// uma skill nova, em branco.
class SkillDocumentCubit extends Cubit<SkillDocumentState> {
  SkillDocumentCubit({required this.name, required this._library})
    : super(
        name == null
            ? const SkillDocumentReady(SkillDocument(name: ''))
            : const SkillDocumentLoading(),
      ) {
    if (name != null) _load(name!);
  }

  /// O nome com que a skill foi aberta: salvar com outro renomeia.
  final String? name;
  final SkillLibrary _library;

  Future<void> _load(String name) async {
    try {
      final document = await _library.read(name);
      if (!isClosed) emit(SkillDocumentReady(document));
    } on SkillsError catch (error) {
      if (!isClosed) emit(SkillDocumentUnavailable(_text(error)));
    }
  }

  Future<void> save(SkillDocument document) async {
    emit(SkillDocumentSaving(document));
    try {
      await _library.save(document, previous: name);
      if (!isClosed) emit(SkillDocumentSaved(document));
    } on SkillsError catch (error) {
      if (!isClosed) emit(SkillDocumentRefused(document, _text(error)));
    }
  }

  Future<void> delete(SkillDocument document) async {
    final current = name;
    if (current == null) return;
    emit(SkillDocumentSaving(document));
    try {
      await _library.delete(current);
      if (!isClosed) emit(SkillDocumentDeleted(document));
    } on SkillsError catch (error) {
      if (!isClosed) emit(SkillDocumentRefused(document, _text(error)));
    }
  }

  static String _text(SkillsError error) => switch (error) {
    SkillsRefused(:final message) => message,
    SkillsOffline() => 'O app perdeu a conexão com o core.',
  };
}

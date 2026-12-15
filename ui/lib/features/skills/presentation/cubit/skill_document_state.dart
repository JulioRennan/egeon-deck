part of 'skill_document_cubit.dart';

sealed class SkillDocumentState {
  const SkillDocumentState();
}

final class SkillDocumentLoading extends SkillDocumentState {
  const SkillDocumentLoading();
}

/// O core não entregou a skill; [message] diz por quê.
final class SkillDocumentUnavailable extends SkillDocumentState {
  const SkillDocumentUnavailable(this.message);

  final String message;
}

/// A skill aberta, como o core a leu (ou em branco, se nova).
final class SkillDocumentReady extends SkillDocumentState {
  const SkillDocumentReady(this.document);

  final SkillDocument document;
}

final class SkillDocumentSaving extends SkillDocumentState {
  const SkillDocumentSaving(this.document);

  final SkillDocument document;
}

/// O core recusou salvar ou apagar: o texto dele vai para a tela.
final class SkillDocumentRefused extends SkillDocumentState {
  const SkillDocumentRefused(this.document, this.message);

  final SkillDocument document;
  final String message;
}

final class SkillDocumentSaved extends SkillDocumentState {
  const SkillDocumentSaved(this.document);

  final SkillDocument document;
}

final class SkillDocumentDeleted extends SkillDocumentState {
  const SkillDocumentDeleted(this.document);

  final SkillDocument document;
}

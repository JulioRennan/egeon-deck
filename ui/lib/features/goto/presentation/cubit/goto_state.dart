part of 'goto_cubit.dart';

/// O que a paleta mostra.
sealed class GotoState {
  const GotoState();
}

/// Antes das bancadas chegarem.
final class GotoLoading extends GotoState {
  const GotoLoading();
}

/// A busca não achou nada.
final class GotoNoMatch extends GotoState {
  const GotoNoMatch();
}

/// Os grupos, com uma linha escolhida: a que o Enter abre.
final class GotoListing extends GotoState {
  GotoListing(this.sections, {this.selected = 0})
    : entries = [for (final s in sections) ...s.entries];

  final List<GotoSection> sections;

  /// As linhas de todos os grupos, na ordem em que as setas andam.
  final List<GotoEntry> entries;
  final int selected;

  GotoEntry get chosen => entries[selected];
}

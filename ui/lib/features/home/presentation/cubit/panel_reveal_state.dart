part of 'panel_reveal_cubit.dart';

sealed class PanelRevealState {
  const PanelRevealState();

  bool shows(String benchId) => false;
}

final class PanelsHidden extends PanelRevealState {
  const PanelsHidden();
}

/// Os cabeçalhos da bancada [benchId] à vista.
final class PanelsRevealed extends PanelRevealState {
  const PanelsRevealed(this.benchId);

  final String benchId;

  @override
  bool shows(String benchId) => benchId == this.benchId;
}

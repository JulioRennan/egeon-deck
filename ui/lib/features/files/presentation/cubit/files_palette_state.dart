part of 'files_palette_cubit.dart';

sealed class FilesPaletteState {
  const FilesPaletteState({required this.query});

  final String query;

  int get length => switch (this) {
    PaletteFiles(:final items) => items.length,
    PaletteSymbols(:final symbols) => symbols.length,
    PaletteCommands(:final commands) => commands.length,
  };
}

final class PaletteFiles extends FilesPaletteState {
  const PaletteFiles({required super.query, required this.items});

  final List<FoundFile> items;
}

final class PaletteSymbols extends FilesPaletteState {
  const PaletteSymbols({required super.query, required this.symbols});

  final List<FileSymbol> symbols;
}

final class PaletteCommands extends FilesPaletteState {
  const PaletteCommands({required super.query, required this.commands});

  final List<PaletteCommand> commands;
}

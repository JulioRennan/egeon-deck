import 'package:flutter/widgets.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/square_button.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';

/// O que a lateral dos arquivos mostra.
enum FilesPane { explorer, search, changes, turns }

/// O trilho de 44 dos arquivos: o Explorador, os commits, com o contador do que
/// não foi commitado, e os turnos (decisão 124). A busca (⌘⇧F) e o histórico do arquivo não têm botão aqui
/// (decisão 123).
class FilesRail extends StatelessWidget {
  const FilesRail({
    required this.pane,
    required this.onPane,
    required this.changeCount,
    super.key,
  });

  final FilesPane? pane;
  final ValueChanged<FilesPane> onPane;

  /// Quantos arquivos o `git status` mostra, de quem quer que seja a mudança.
  final int changeCount;

  static const width = EgeonEditorSize.rail;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    Widget button(FilesPane p, EgIconData icon, String tip, String? keys) =>
        SquareButton(
          key: ValueKey('files-rail-${p.name}'),
          icon: icon,
          tooltip: tip,
          shortcut: keys,
          size: EgeonSpace.s8,
          selected: pane == p,
          onPressed: () => onPane(p),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.obsidian,
        border: Border(right: BorderSide(color: c.lineSubtle)),
      ),
      child: SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.only(top: EgeonSpace.s2),
          child: Column(
            spacing: EgeonSpace.s1,
            children: [
              button(
                FilesPane.explorer,
                EgIcons.files,
                'Explorador',
                appShortcutLabel('E', shift: true),
              ),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  button(FilesPane.changes, EgIcons.changes, 'Commits', null),
                  if (changeCount > 0)
                    Positioned(
                      right: EgeonSpace.s05,
                      top: EgeonSpace.s05,
                      child: IgnorePointer(
                        child: Container(
                          constraints: const BoxConstraints(
                            minWidth: EgeonEditorSize.counter,
                          ),
                          height: EgeonEditorSize.counter,
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: c.steelActive,
                            borderRadius: BorderRadius.circular(
                              EgeonRadius.full,
                            ),
                          ),
                          child: Text(
                            '$changeCount',
                            style: EgeonEditorType.counter.copyWith(
                              color: c.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              button(FilesPane.turns, EgIcons.layers, 'Turnos', null),
            ],
          ),
        ),
      ),
    );
  }
}

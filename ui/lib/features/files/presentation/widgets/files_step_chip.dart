import '../../../../commons/widgets/file_type_icon.dart';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/files_board.dart';
import '../cubit/files_cubit.dart';
import 'files_rows.dart';

/// O chip de um passo `±`/leitura do chat: `src/checkout/cart.ts +3 −1`,
/// aceso com "aberto ao lado" quando é a aba ativa do painel. Clique abre ao
/// lado; ⌘-clique, numa nova divisão. Fora da raiz da bancada, nada.
class FilesStepChip extends StatelessWidget {
  const FilesStepChip({required this.path, this.counts, super.key});

  /// O caminho absoluto, como o passo o traz.
  final String path;

  /// As linhas que o passo editou, do diff dele; nulo na leitura.
  final ({int added, int removed})? counts;

  @override
  Widget build(BuildContext context) {
    // A pasta vem do `workspaces`: o chip vale com o editor fechado, sem o
    // `files/<bancada>` assinado.
    final root = context.select((FilesCubit f) => f.state.root);
    final relative = FilesBoard(root: root).relative(path);
    if (relative == null) return const SizedBox.shrink();
    final change = counts;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s1),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Tooltip(
          message: filesChipHint,
          child: FileChip(
            path: relative,
            added: change?.added,
            removed: change?.removed,
          ),
        ),
      ),
    );
  }
}

/// Como abrir o arquivo de um chip: a legenda embaixo dos chips da resposta.
String get filesChipHint =>
    'Clique abre ao lado · ${usesCommandKey ? '⌘' : 'Ctrl'} clique abre numa '
    'nova divisão';

/// Os arquivos que um trecho do agente editou, embaixo da capa no chat:
/// um chip por arquivo, na ordem do primeiro toque, e a legenda.
class FilesTurnChips extends StatelessWidget {
  const FilesTurnChips({required this.files, super.key});

  /// Relativos à raiz da bancada, como o core os soma no trecho.
  final List<({String path, int added, int removed})> files;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      padding: const EdgeInsets.only(top: EgeonSpace.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: EgeonSpace.s2,
        children: [
          for (final f in files)
            FileChip(path: f.path, added: f.added, removed: f.removed),
          Text(
            filesChipHint,
            style: EgeonType.caption.copyWith(
              color: c.textMuted,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

/// O chip de um arquivo: `src/checkout/cart.ts +3 −1`, aceso com "aberto ao
/// lado" quando é a aba ativa do painel. Clique abre ao lado; ⌘-clique, numa
/// nova divisão.
class FileChip extends StatelessWidget {
  const FileChip({required this.path, this.added, this.removed, super.key});

  /// Relativo à raiz da bancada.
  final String path;
  final int? added;
  final int? removed;

  @override
  Widget build(BuildContext context) {
    final layout = context.select((FilesCubit f) => f.layout);
    final open = layout.side && layout.activePath == path;
    final c = context.eg;
    final mono = EgeonType.monoMeta.copyWith(fontWeight: FontWeight.w400);
    return Pressable(
      key: ValueKey('step-file-$path'),
      onPressed: () => context.read<FilesCubit>().openFile(
        path,
        beside: besidePressed,
        text: textPressed,
      ),
      builder: (context, s) => Container(
        height: EgeonEditorSize.row,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: open
              ? c.accentSoft
              : s.hovered
              ? c.steel
              : c.carbon,
          borderRadius: BorderRadius.circular(EgeonRadius.sm),
          border: Border.all(
            color: open ? c.accent.withValues(alpha: 0.33) : c.line,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: EgeonSpace.s2,
          children: [
            FileTypeIcon(path),
            Flexible(
              child: Text(
                path,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mono.copyWith(color: c.textPrimary),
              ),
            ),
            if (added != null)
              Text('+$added', style: mono.copyWith(color: c.gitAdded)),
            if (removed != null)
              Text('−$removed', style: mono.copyWith(color: c.gitDeleted)),
            if (open)
              Text(
                'aberto ao lado',
                key: const ValueKey('step-file-open'),
                style: EgeonType.caption.copyWith(
                  color: c.accent,
                  fontWeight: FontWeight.w400,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/utils/bench_identity.dart';
import '../../../../commons/widgets/bench_thumb.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo_board.dart';

/// A cor de uma bancada pelo id; a que saiu fica sem cor própria.
Color benchColor(BuildContext context, DuoBoard board, String? workbench) {
  final bench = workbench == null ? null : board.organization.bench(workbench);
  return bench == null
      ? context.eg.textPrimary
      : BenchIdentity.of(bench.color).color(context.eg);
}

/// O desenho de uma bancada: quem está nela, no lugar que tem no canvas. Sem
/// bancada ainda, o lugar vazio que ela vai ocupar.
class DuoBenchThumb extends StatelessWidget {
  const DuoBenchThumb({
    required this.board,
    required this.workbench,
    this.size = large,
    super.key,
  });

  final DuoBoard board;
  final String? workbench;
  final Size size;

  static const large = Size(80, 60);
  static const small = Size(64, 48);

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final drawing = board.drawing(workbench);
    if (drawing != null && drawing.cards.isNotEmpty) {
      return BenchThumb(
        cards: <TemplateCard>[...drawing.cards],
        links: drawing.links,
        color: benchColor(context, board, workbench),
        size: size,
      );
    }
    return ExcludeSemantics(
      child: Container(
        width: size.width,
        height: size.height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.obsidian,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
          border: Border.all(color: c.lineSubtle),
        ),
        child: EgIcon(EgIcons.benches, color: c.textDisabled),
      ),
    );
  }
}

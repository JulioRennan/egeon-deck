import 'package:egeon_client/features/duo/domain/duo_words.dart';
import 'package:egeon_client/features/duo/domain/entities/duo.dart';
import 'package:egeon_ds/commons/widgets/duo_avatar.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import 'duo_face.dart';

/// No alto do Início, os Duos lado a lado: quem espera você e quem trabalha. A
/// faixa desliza quando não cabem.
class DuoHeads extends StatelessWidget {
  const DuoHeads(this.duos, {required this.onOpen, super.key});

  final List<Duo> duos;
  final ValueChanged<Duo> onOpen;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const ValueKey('duo-heads'),
    scrollDirection: Axis.horizontal,
    // A primeira cara começa na margem da tela, e não a coluna dela.
    padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [for (final duo in duos) _head(context, duo)],
    ),
  );

  Widget _head(BuildContext context, Duo duo) {
    final c = context.eg;
    final running = duo.jobs.any((job) => job.state.isRunning);
    return Pressable(
      key: ValueKey('duo-head-${duo.id}'),
      semanticLabel: '${duo.name}, ${duoSummary(duo)}',
      onPressed: () => onOpen(duo),
      builder: (context, s) => SizedBox(
        width: 70,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                DuoFace(duo, size: 52),
                if (duo.waiting > 0 || running)
                  Positioned(
                    right: -5,
                    bottom: -4,
                    child: Container(
                      height: 20,
                      constraints: const BoxConstraints(minWidth: 20),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: duo.waiting > 0 ? c.attention : c.obsidian,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: c.obsidian,
                          width: 2,
                          strokeAlign: BorderSide.strokeAlignOutside,
                        ),
                      ),
                      child: duo.waiting > 0
                          ? Text(
                              '${duo.waiting}',
                              textScaler: TextScaler.noScaling,
                              style: TouchType.tiny.copyWith(
                                fontWeight: FontWeight.w600,
                                color: c.obsidian,
                              ),
                            )
                          : const Spinner(size: 12),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              duo.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TouchType.small.copyWith(
                fontWeight: FontWeight.w500,
                color: duoColor(duo.profile.face),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

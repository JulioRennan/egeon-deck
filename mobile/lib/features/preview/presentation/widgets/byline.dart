import 'package:egeon_client/features/preview/domain/entities/preview_file.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/clock_text.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/ticking.dart';
import '../../../chat/presentation/widgets/people.dart';

/// Quem mexe no que se vê: "back está escrevendo", "front salvou há 12 s" ou,
/// sem toque nenhum, quem o abriu.
class Byline extends StatelessWidget {
  const Byline({
    required this.opener,
    this.writer,
    this.last,
    this.face,
    this.says,
    this.onBack,
    this.actions = const [],
    super.key,
  });

  final String? opener;

  /// Quem escreve agora.
  final String? writer;
  final PreviewTouch? last;

  /// No lugar do rosto de quem mexe.
  final Widget? face;

  /// No lugar de quem mexe: o que a tela espera, ou onde se está.
  final Widget? says;

  /// Voltar, no lugar do rosto.
  final VoidCallback? onBack;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final writer = this.writer;
    final last = this.last;
    final who = writer ?? last?.node ?? opener;
    return Container(
      padding: EdgeInsets.only(left: onBack == null ? 14 : 4, right: 4),
      decoration: BoxDecoration(
        color: c.graphite,
        border: Border(bottom: BorderSide(color: c.lineSubtle)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            if (onBack case final onBack?)
              TouchIcon(
                EgIcons.chevronLeft,
                key: const ValueKey('page-back'),
                label: 'Voltar uma página',
                color: c.textPrimary,
                onPressed: onBack,
              )
            else if (face case final face?) ...[
              face,
              const SizedBox(width: 10),
            ] else if (who != null) ...[
              RoundFace(
                People.persona(context, who),
                size: 28,
                surface: c.graphite,
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Row(
                spacing: 8,
                children: [
                  if (says != null || who != null)
                    Flexible(
                      child: DefaultTextStyle.merge(
                        style: TouchType.hint.copyWith(color: c.textSecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        child:
                            says ??
                            (writer == null && last != null
                                ? _touched(context, last)
                                : _says(
                                    context,
                                    who!,
                                    before: writer == null ? 'Aberto por ' : '',
                                    after: writer == null
                                        ? ''
                                        : ' está escrevendo',
                                  )),
                      ),
                    ),
                  if (writer != null) const Spinner(),
                ],
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }

  static Widget _says(
    BuildContext context,
    String who, {
    String before = '',
    String after = '',
  }) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: before),
        People.name(context, who),
        TextSpan(text: after),
      ],
    ),
  );

  static Widget _touched(BuildContext context, PreviewTouch last) {
    final verb = last.read ? 'leu' : 'salvou';
    final at = last.at;
    if (at == null) return _says(context, last.node, after: ' $verb');
    return Ticking(
      builder: (context, now) => _says(
        context,
        last.node,
        after: ' $verb ${agoText(now.difference(at))}',
      ),
    );
  }
}

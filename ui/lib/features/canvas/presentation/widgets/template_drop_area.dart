import 'package:flutter/widgets.dart';

import '../../../../commons/utils/name_list.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/canvas/domain/entities/template_drag.dart';

/// O canvas como lugar de soltar um template. A prévia é a etiqueta que segue
/// o ponteiro; aqui entra, embaixo dela, o que soltar faz.
class TemplateDropArea extends StatefulWidget {
  const TemplateDropArea({
    required this.onDrop,
    required this.child,
    super.key,
  });

  /// Solto com o canto do conjunto em [corner], em pixels do canvas.
  final void Function(TemplateDrag template, Offset corner) onDrop;
  final Widget child;

  @override
  State<TemplateDropArea> createState() => _TemplateDropAreaState();
}

class _TemplateDropAreaState extends State<TemplateDropArea> {
  final _over = ValueNotifier<(TemplateDrag, Offset)?>(null);

  static const _captionWidth = 300.0;

  /// O quanto a frase pode ocupar: perto do pé, ela vai para cima da prévia.
  static const _captionRoom = 84.0;

  @override
  void dispose() {
    _over.dispose();
    super.dispose();
  }

  Offset _corner(DragTargetDetails<TemplateDrag> details) =>
      (context.findRenderObject()! as RenderBox).globalToLocal(details.offset);

  @override
  Widget build(BuildContext context) => DragTarget<TemplateDrag>(
    onMove: (details) => _over.value = (details.data, _corner(details)),
    onLeave: (_) => _over.value = null,
    onAcceptWithDetails: (details) {
      _over.value = null;
      widget.onDrop(details.data, _corner(details));
    },
    builder: (context, _, _) => Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.hardEdge,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: LayoutBuilder(
              builder: (context, box) => ValueListenableBuilder(
                valueListenable: _over,
                builder: (context, over, _) {
                  if (over == null) return const SizedBox.shrink();
                  final (template, corner) = over;
                  final below =
                      corner.dy + template.preview.height + EgeonSpace.s3;
                  final fits = below + _captionRoom <= box.maxHeight;
                  return Stack(
                    children: [
                      Positioned(
                        left: corner.dx,
                        top: fits ? below : null,
                        bottom: fits
                            ? null
                            : box.maxHeight - corner.dy + EgeonSpace.s3,
                        width: _captionWidth,
                        child: _Caption(template),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Caption extends StatelessWidget {
  const _Caption(this.template);

  final TemplateDrag template;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return DecoratedBox(
      key: const ValueKey('template-drop-caption'),
      // O fundo do canvas por baixo: a frase pode cair em cima de um card.
      decoration: BoxDecoration(
        color: c.graphite.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(EgeonRadius.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.all(EgeonSpace.s1),
        child: Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Soltar acrescenta '),
              for (final part in nameList(template.nodes))
                TextSpan(
                  text: part.text,
                  style: part.name
                      ? EgeonType.monoMeta.copyWith(color: c.accent)
                      : null,
                ),
              TextSpan(
                text:
                    ' onde você soltar'
                    '${template.linked ? ', ligados como no template' : ''}. '
                    'O que já está na bancada não muda.',
              ),
            ],
          ),
          style: EgeonType.small.copyWith(
            color: c.accent,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

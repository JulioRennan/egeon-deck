import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/dashed_ring.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/canvas/domain/entities/component_drag.dart';

/// O canvas como lugar de soltar um componente: com um no ar, mostra o
/// terminal que vai nascer, no tamanho e no lugar em que nasce.
class ComponentDropArea extends StatefulWidget {
  const ComponentDropArea({
    required this.sizeOnScreen,
    required this.onDrop,
    required this.child,
    this.benchName,
    super.key,
  });

  /// A bancada em que o terminal nasce; sem ela, solta-se num template.
  final String? benchName;

  /// O tamanho do card novo na tela, com o zoom de agora.
  final Size Function(ComponentDrag component) sizeOnScreen;

  /// Solto com o canto do terminal em [corner], em pixels do canvas.
  final void Function(ComponentDrag component, Offset corner) onDrop;
  final Widget child;

  @override
  State<ComponentDropArea> createState() => _ComponentDropAreaState();
}

class _ComponentDropAreaState extends State<ComponentDropArea> {
  final _over = ValueNotifier<(ComponentDrag, Offset)?>(null);

  /// A moldura começa um pouco antes da etiqueta, que fica dentro dela.
  static const _lead = Offset(20, 18);

  @override
  void dispose() {
    _over.dispose();
    super.dispose();
  }

  Offset _corner(DragTargetDetails<ComponentDrag> details) =>
      (context.findRenderObject()! as RenderBox).globalToLocal(details.offset) -
      _lead;

  @override
  Widget build(BuildContext context) => DragTarget<ComponentDrag>(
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
            child: ValueListenableBuilder(
              valueListenable: _over,
              builder: (context, over, _) {
                if (over == null) return const SizedBox.shrink();
                final (component, corner) = over;
                final size = widget.sizeOnScreen(component);
                return Stack(
                  children: [
                    Positioned(
                      left: corner.dx,
                      top: corner.dy,
                      width: size.width,
                      height: size.height,
                      child: _Preview(component, benchName: widget.benchName),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    ),
  );
}

class _Preview extends StatelessWidget {
  const _Preview(this.component, {required this.benchName});

  final ComponentDrag component;
  final String? benchName;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.small.copyWith(
      color: c.textSecondary,
      decoration: TextDecoration.none,
    );
    final place = component.folder.isEmpty
        ? 'na raiz da bancada'
        : 'em ${component.folder}';
    final name = EgeonType.monoMeta.copyWith(
      color: c.textPrimary,
      decoration: TextDecoration.none,
    );
    final template = benchName == null;
    return Stack(
      key: const ValueKey('component-drop-preview'),
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: c.accent.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(EgeonRadius.lg),
          ),
        ),
        DashedRing(
          color: c.accent.withValues(alpha: 0.7),
          radius: EgeonRadius.lg,
        ),
        // Afastado no zoom, o texto não cabe na moldura: some antes de estourar.
        LayoutBuilder(
          builder: (context, box) => template
              ? _onTemplate(box, style, name)
              : box.maxWidth < 260 || box.maxHeight < 180
              ? const SizedBox.shrink()
              : Padding(
                  // Embaixo da etiqueta, que cobre o topo da moldura.
                  padding: const EdgeInsets.fromLTRB(
                    EgeonSpace.s6,
                    100,
                    EgeonSpace.s6,
                    EgeonSpace.s4,
                  ),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'Soltar cria '),
                        TextSpan(
                          text: '$benchName/${component.nodeId}',
                          style: name,
                        ),
                        TextSpan(
                          text:
                              ' $place. Se o nome já existir, vira '
                              '${component.nodeId}-2.',
                        ),
                      ],
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
        ),
      ],
    );
  }

  /// O card do template é baixo: a frase vai no pé, sob a etiqueta.
  Widget _onTemplate(BoxConstraints box, TextStyle style, TextStyle name) =>
      box.maxWidth < 200 || box.maxHeight < 110
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.all(EgeonSpace.s3),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Soltar adiciona '),
                  TextSpan(text: component.nodeId, style: name),
                  const TextSpan(text: ' ao template'),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        );
}

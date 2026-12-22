import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/agent_avatar.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../core/domain/entities/workbench_node.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../canvas/domain/entities/component_drag.dart';
import '../../../node/agent/domain/entities/node_form_view.dart';
import '../../../node/agent/presentation/widgets/component_picker.dart';
import 'library_row.dart';

/// Um componente na barra. Não se clica: arrasta-se para o canvas de uma
/// bancada, e o resto está no menu.
class ComponentItem extends StatelessWidget {
  const ComponentItem({
    required this.component,
    required this.menu,
    this.fresh = false,
    this.project,
    super.key,
  });

  final ComponentInfo component;
  final List<MenuElement> menu;
  final bool fresh;

  /// O projeto aberto: a etiqueta dele vem primeiro e acesa.
  final String? project;

  static const _figure = 42.0;

  static double get textStart => LibraryRow.textStart(_figure);

  @override
  Widget build(BuildContext context) {
    final row = LibraryRow(
      name: component.name,
      figure: ComponentFigure(component, size: _figure),
      details: [
        _CliLine(component),
        if (componentAbout(component) case final about?)
          Text(
            about,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: libraryText(context),
          ),
        if (component.projects.isNotEmpty)
          _UsedIn(
            component.projects,
            here: project,
            key: ValueKey('used-in-${component.name}'),
          ),
      ],
      menu: menu,
      fresh: fresh,
    );
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Draggable<ComponentDrag>(
        data: ComponentDrag(
          name: component.name,
          nodeId: component.nodeId,
          kind: component.kind,
          folder: component.template.cwd ?? '',
        ),
        dragAnchorStrategy: (_, _, _) => _grip,
        feedback: _DragLabel(component),
        childWhenDragging: LibraryDragSlot(
          key: ValueKey('component-drag-slot-${component.name}'),
          child: row,
        ),
        child: row,
      ),
    );
  }

  /// Onde o ponteiro segura a etiqueta.
  static const _grip = Offset(24, 28);
}

/// O que o componente faz: a descrição dele, o comando do terminal comum ou o
/// começo do papel.
String? componentAbout(ComponentInfo component) {
  final template = component.template;
  final text =
      template.description ??
      (component.kind == NodeKind.shell
          ? template.cmd
          : template.byAgent[template.agent]?.prompt ?? component.prompt);
  final line = text?.trim().split('\n').first ?? '';
  return line.isEmpty ? null : line;
}

/// O retrato do agente, ou o `>_` do terminal comum.
class ComponentFigure extends StatelessWidget {
  const ComponentFigure(this.component, {required this.size, super.key});

  final ComponentInfo component;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    if (component.kind != NodeKind.shell) {
      return AgentPortrait(
        componentAvatar(component),
        size: size,
        color: componentIdentity(component).color(c),
      );
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.steel,
        borderRadius: BorderRadius.circular(size / 4),
      ),
      child: EgIcon(
        EgIcons.terminal,
        size: size * 0.45,
        color: c.textSecondary,
      ),
    );
  }
}

/// A pílula do CLI e o modelo que o componente fixa.
class _CliLine extends StatelessWidget {
  const _CliLine(this.component);

  final ComponentInfo component;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final template = component.template;
    final model = template.byAgent[template.agent]?.model ?? '';
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 2),
      child: Row(
        children: [
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: c.steel,
                borderRadius: BorderRadius.circular(EgeonRadius.sm),
              ),
              child: Text(
                component.kind == NodeKind.shell
                    ? 'Terminal comum'
                    : component.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: libraryMeta(context).copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: c.textSecondary,
                ),
              ),
            ),
          ),
          if (model.isNotEmpty) ...[
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                model,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: libraryMeta(context).copyWith(
                  fontFamily: EgeonType.mono,
                  fontFamilyFallback: EgeonType.monoFallback,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A etiqueta que segue o ponteiro.
class _DragLabel extends StatelessWidget {
  const _DragLabel(this.component);

  final ComponentInfo component;

  @override
  Widget build(BuildContext context) {
    final about = [
      if (component.kind == NodeKind.shell)
        'Terminal comum'
      else
        component.subtitle,
      ?componentAbout(component),
    ].join(' · ');
    return Transform.rotate(
      angle: -0.035,
      child: SizedBox(
        width: 300,
        child: GlassSurface(
          radius: EgeonRadius.lg,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              ComponentFigure(component, size: 42),
              const SizedBox(width: EgeonSpace.s3),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      component.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: EgeonType.label.copyWith(
                        fontWeight: FontWeight.w600,
                        color: context.eg.textPrimary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    Text(
                      about,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: libraryText(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Em que projetos o componente está: até duas etiquetas, o aberto primeiro e
/// aceso, e o resto num "+N".
class _UsedIn extends StatelessWidget {
  const _UsedIn(this.projects, {this.here, super.key});

  final List<String> projects;
  final String? here;

  static const _shown = 2;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final sorted = [
      ...projects.where((p) => p == here),
      ...projects.where((p) => p != here),
    ];
    final rest = sorted.length - _shown;
    Widget tag(String label, {bool lit = false, bool more = false}) {
      final teal = c.idTeal;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: lit
              ? teal.withValues(alpha: 0.12)
              : more
              ? null
              : c.carbon,
          borderRadius: BorderRadius.circular(EgeonRadius.full),
          border: more
              ? null
              : Border.all(
                  color: lit
                      ? teal.withValues(alpha: 0.4)
                      : EgeonColors.overlay6,
                ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: libraryMeta(context).copyWith(
            fontFamily: EgeonType.mono,
            fontFamilyFallback: EgeonType.monoFallback,
            fontSize: 10,
            height: 16 / 10,
            fontWeight: FontWeight.w500,
            color: lit
                ? Color.lerp(teal, c.textPrimary, 0.45)
                : more
                ? c.textMuted
                : c.textSecondary,
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Semantics(
        label: 'Projetos onde está em uso: ${sorted.join(', ')}',
        child: ExcludeSemantics(
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final b in sorted.take(_shown)) tag(b, lit: b == here),
              if (rest > 0) tag('+$rest', more: true),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/skill_items.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/toast.dart';
import '../../../../commons/widgets/library_row.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../cubit/skill_drag_cubit.dart';
import '../cubit/skills_cubit.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';

/// Uma skill no ar. O alvo debaixo do ponteiro diz em [target] o que soltar ali
/// faz, e a etiqueta que segue o ponteiro mostra.
class SkillDrag {
  SkillDrag(this.name, {required this.workbenchId});

  final String name;

  /// A bancada do painel de onde ela saiu: só os alvos dela aceitam.
  final String workbenchId;
  final ValueNotifier<String?> target = ValueNotifier(null);
}

/// A linha da biblioteca que se arrasta: a etiqueta com o item segue o
/// ponteiro, e no lugar da linha fica o tracejado dela. O [SkillDragCubit]
/// avisa a casca que há uma skill no ar.
class SkillDraggable extends StatelessWidget {
  const SkillDraggable({
    required this.name,
    required this.child,
    this.figure,
    super.key,
  });

  final String name;

  /// O item dela na etiqueta; nulo, o automático do nome.
  final SkillFigure? figure;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bench = context.read<SkillsCubit>().workbenchId;
    final drag = SkillDrag(name, workbenchId: bench);
    final cubit = context.read<SkillDragCubit>();
    return Draggable<SkillDrag>(
      data: drag,
      dragAnchorStrategy: SkillDragLabel.anchor,
      onDragStarted: () => cubit.start(name, workbenchId: bench),
      onDragEnd: (_) => cubit.end(),
      feedback: SkillDragLabel(
        name: name,
        figure: figure ?? autoSkillFigure(name),
        target: drag.target,
      ),
      childWhenDragging: LibraryDragSlot(
        key: ValueKey('skill-drag-slot-$name'),
        child: child,
      ),
      child: child,
    );
  }
}

/// A etiqueta que segue o ponteiro: o item, o nome e, sobre um alvo, o que
/// soltar ali faz.
class SkillDragLabel extends StatelessWidget {
  const SkillDragLabel({
    required this.name,
    required this.figure,
    required this.target,
    super.key,
  });

  final String name;
  final SkillFigure figure;
  final ValueListenable<String?> target;

  /// O ponteiro segura a etiqueta pelo item.
  static Offset anchor(Draggable<Object> _, BuildContext _, Offset _) =>
      const Offset(EgeonSpace.s8, EgeonSpace.s8);

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.eg.carbon,
      borderRadius: BorderRadius.circular(EgeonRadius.xl),
      border: Border.all(color: EgeonColors.overlay12),
      boxShadow: EgeonShadow.menu,
    ),
    padding: const EdgeInsets.fromLTRB(
      EgeonSpace.s2,
      EgeonSpace.s2,
      EgeonSpace.s3 + 2,
      EgeonSpace.s2,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: EgeonSpace.s3,
      children: [
        SkillItem(figure, size: 48),
        ValueListenableBuilder<String?>(
          valueListenable: target,
          builder: (context, target, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: EgeonType.label.copyWith(
                  fontWeight: FontWeight.w600,
                  color: context.eg.textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
              if (target != null)
                Text(
                  target,
                  style: libraryText(
                    context,
                  ).copyWith(color: context.eg.accent),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Onde soltar uma skill: num card, só aquele terminal ([node]); no canvas
/// ([node] nulo), a bancada inteira. Quem decide se o nó aceita é o core: o
/// shell recusa, e o aviso diz o que ele respondeu. [builder] desenha o alvo
/// com a skill em cima ou não.
class SkillDropTarget extends StatelessWidget {
  const SkillDropTarget({
    required this.label,
    required this.child,
    this.node,
    this.builder,
    super.key,
  });

  /// O destino como o aviso o diz (`deck/claude`, `bancada deck`).
  final String label;
  final String? node;
  final Widget child;
  final Widget Function(BuildContext context, bool over, Widget child)? builder;

  String get _hint => node == null
      ? 'Soltar: para todos os agentes'
      : 'Soltar: só para o $node';

  @override
  Widget build(BuildContext context) {
    return DragTarget<SkillDrag>(
      onWillAcceptWithDetails: (details) {
        // A outra divisão da janela dividida não recebe a skill desta.
        if (details.data.workbenchId !=
            context.read<SkillsCubit>().workbenchId) {
          return false;
        }
        details.data.target.value = _hint;
        return true;
      },
      onLeave: (drag) {
        if (drag?.target.value == _hint) drag?.target.value = null;
      },
      onAcceptWithDetails: (details) {
        details.data.target.value = null;
        unawaited(linkSkill(context, details.data.name, node: node, to: label));
      },
      builder: (context, candidates, _) =>
          builder?.call(context, candidates.isNotEmpty, child) ?? child,
    );
  }
}

/// Vincula pelo cubit do quadro e avisa: aceito, com o desfazer; recusado, o
/// aviso vem do ouvinte de falhas do cubit.
Future<void> linkSkill(
  BuildContext context,
  String name, {
  required String to,
  String? node,
}) async {
  final cubit = context.read<SkillsCubit>();
  final ok = await cubit.link(name, node: node);
  if (!ok || !context.mounted) return;
  showToast(
    context,
    tone: ToastTone.success,
    title: node == null ? '$name vinculada à $to' : '$name vinculada a $to',
    actions: (close) => [
      Button(
        label: 'Desfazer',
        kind: ButtonKind.ghost,
        size: ButtonSize.sm,
        onPressed: () {
          close();
          unawaited(cubit.unlink(name, node: node));
        },
      ),
    ],
  );
}

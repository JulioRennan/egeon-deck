import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../library/presentation/widgets/template_thumb.dart';
import '../../domain/entities/template_board.dart';
import '../cubit/template_cubit.dart';
import 'template_actions.dart';

/// A faixa do modo canvas do template: a miniatura, o nome e o que se faz com
/// ele. O fio areia embaixo diz que ali não é uma bancada.
class TemplateBar extends StatelessWidget {
  const TemplateBar(this.state, {super.key});

  final TemplateOnScreen state;

  static const height = 52.0;

  /// Abaixo desta largura some a miniatura, e o que tem ícone fica só com ele.
  static const _compact = 720.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final board = state.board;
    return Container(
      height: height,
      padding: const EdgeInsets.only(left: EgeonSpace.s5, right: EgeonSpace.s4),
      decoration: BoxDecoration(
        color: c.carbon,
        border: Border(
          bottom: BorderSide(color: c.idSand.withValues(alpha: 0.4)),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final compact = box.maxWidth < _compact;
          return Row(
            children: [
              if (!compact) ...[
                TemplateThumb(board.summary, size: const Size(56, 40)),
                const SizedBox(width: EgeonSpace.s3),
              ],
              Expanded(child: _title(context, board)),
              const SizedBox(width: EgeonSpace.s3),
              ...switch (state) {
                TemplateEditing() => _editing(context, board, compact: compact),
                TemplateReading() => _saved(context, board, compact: compact),
              },
            ],
          );
        },
      ),
    );
  }

  Widget _title(BuildContext context, TemplateBoard board) {
    final c = context.eg;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                board.name.isEmpty ? 'Template sem nome' : board.name,
                key: const ValueKey('template-name'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: EgeonType.label.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            const SizedBox(width: EgeonSpace.s2),
            Flexible(
              child: _ModeTag(
                state is TemplateEditing ? 'MODO TEMPLATE' : 'TEMPLATE',
              ),
            ),
          ],
        ),
        Text(
          board.name.isEmpty ? 'Dê um nome em "Nome"' : _count(board),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: EgeonType.caption.copyWith(
            color: c.textMuted,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );
  }

  static String _count(TemplateBoard board) {
    String many(int n, String one, String more) => '$n ${n == 1 ? one : more}';
    return [
      many(board.nodes.length, 'nó', 'nós'),
      if (board.links.isNotEmpty)
        many(board.links.length, 'ligação', 'ligações'),
    ].join(' · ');
  }

  List<Widget> _editing(
    BuildContext context,
    TemplateBoard board, {
    required bool compact,
  }) => [
    if (compact)
      IconButton(
        icon: EgIcons.edit,
        tooltip: 'Nome',
        compact: true,
        onPressed: () => unawaited(renameTemplate(context)),
      )
    else
      Button(
        label: 'Nome',
        icon: EgIcons.edit,
        kind: ButtonKind.ghost,
        size: ButtonSize.sm,
        onPressed: () => unawaited(renameTemplate(context)),
      ),
    const _Divider(),
    Button(
      label: 'Cancelar',
      kind: ButtonKind.ghost,
      size: ButtonSize.sm,
      onPressed: () => unawaited(leaveTemplate(context)),
    ),
    const SizedBox(width: EgeonSpace.s1),
    Button(
      label: board.origin == null ? 'Criar template' : 'Salvar template',
      kind: ButtonKind.primary,
      size: ButtonSize.sm,
      onPressed: board.nodes.isEmpty
          ? null
          : () => unawaited(saveTemplate(context)),
    ),
  ];

  List<Widget> _saved(
    BuildContext context,
    TemplateBoard board, {
    required bool compact,
  }) {
    final c = context.eg;
    final cubit = context.read<TemplateCubit>();
    return [
      // Excluído na lista com ele à vista, já não está salvo.
      if (board.origin != null) ...[
        Semantics(
          liveRegion: true,
          label: compact ? 'Template salvo' : null,
          child: Row(
            spacing: 6,
            children: [
              EgIcon(EgIcons.check, size: EgIconSize.sm, color: c.success),
              if (!compact)
                Text(
                  'Template salvo',
                  style: EgeonType.small.copyWith(
                    color: c.success,
                    decoration: TextDecoration.none,
                  ),
                ),
            ],
          ),
        ),
        const _Divider(),
      ],
      Button(
        label: 'Editar template',
        kind: ButtonKind.primary,
        size: ButtonSize.sm,
        onPressed: cubit.edit,
      ),
      const SizedBox(width: EgeonSpace.s1),
      IconButton(
        icon: EgIcons.x,
        tooltip: 'Fechar o template',
        compact: true,
        onPressed: cubit.leave,
      ),
    ];
  }
}

class _ModeTag extends StatelessWidget {
  const _ModeTag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final sand = context.eg.idSand;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: sand.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(EgeonRadius.full),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: EgeonType.caption.copyWith(
          fontSize: 10,
          height: 1.6,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
          color: sand,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
    child: SizedBox(
      width: 1,
      height: 22,
      child: ColoredBox(color: context.eg.line),
    ),
  );
}

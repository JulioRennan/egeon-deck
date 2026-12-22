import 'package:flutter/widgets.dart';

import '../../../../../commons/utils/agent_avatar.dart';
import '../../../../../commons/widgets/agent_avatar.dart';
import '../../../../../commons/widgets/eg/button.dart';
import '../../../../../commons/widgets/eg/framed_dialog.dart';
import '../../../../../commons/widgets/eg/pressable.dart';
import '../../../../../commons/widgets/form_dialog.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';

/// Os retratos para escolher um, a partir do [current]. Devolve o id do
/// escolhido, ou nulo se cancelou. [name] é de quem é o retrato e [color], a
/// cor dele.
Future<String?> showAvatarPicker(
  BuildContext context, {
  required String current,
  required String name,
  required Color color,
}) => showFormDialog<String>(
  context,
  builder: (_, close) =>
      _AvatarPicker(current: current, name: name, color: color, close: close),
);

class _AvatarPicker extends StatefulWidget {
  const _AvatarPicker({
    required this.current,
    required this.name,
    required this.color,
    required this.close,
  });

  final String current;
  final String name;
  final Color color;
  final void Function([String? sprite]) close;

  @override
  State<_AvatarPicker> createState() => _AvatarPickerState();
}

class _AvatarPickerState extends State<_AvatarPicker> {
  late String _chosen = widget.current;

  @override
  Widget build(BuildContext context) => FramedDialog(
    width: 560,
    title: 'Escolher avatar',
    subtitle: TextSpan(
      text:
          '${widget.name.isEmpty ? '' : '${widget.name} · '}'
          '${agentAvatars.length} opções em '
          '${agentAvatarGroups.length} personas',
    ),
    leading: AgentPortrait(_chosen, size: 80, color: widget.color),
    footer: agentAvatars[_chosen] ?? '',
    actions: [
      Button(
        label: 'Cancelar',
        kind: ButtonKind.ghost,
        onPressed: widget.close,
      ),
      Button(
        label: 'Usar este avatar',
        kind: ButtonKind.primary,
        onPressed: () => widget.close(_chosen),
      ),
    ],
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 440),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: EgeonSpace.s6,
          vertical: EgeonSpace.s4,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, group) in agentAvatarGroups.entries.indexed) ...[
              if (i > 0) const SizedBox(height: EgeonSpace.s4),
              _GroupTitle(group.key, count: group.value.length),
              const SizedBox(height: EgeonSpace.s2),
              Wrap(
                spacing: EgeonSpace.s2,
                runSpacing: EgeonSpace.s2,
                children: [
                  for (final sprite in group.value)
                    _Option(
                      key: ValueKey('avatar-$sprite'),
                      sprite: sprite,
                      on: sprite == _chosen,
                      onPressed: () => setState(() => _chosen = sprite),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title, {required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.caption.copyWith(
      letterSpacing: 0,
      color: c.textMuted,
      decoration: TextDecoration.none,
    );
    return Text.rich(
      TextSpan(
        text: title,
        style: style.copyWith(
          color: c.textSecondary,
          fontWeight: FontWeight.w600,
        ),
        children: [TextSpan(text: '  $count', style: style)],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.sprite,
    required this.on,
    required this.onPressed,
    super.key,
  });

  final String sprite;
  final bool on;
  final VoidCallback onPressed;

  static const _size = 56.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      selected: on,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: agentAvatars[sprite],
        builder: (context, state) => Container(
          width: _size,
          height: _size,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on
                ? c.accentSoft
                : state.hovered
                ? c.steel
                : c.carbon,
            border: Border.all(
              color: on
                  ? c.accent
                  : state.hovered
                  ? c.lineHover
                  : c.line,
              width: on ? EgeonBorder.focus : EgeonBorder.hairline,
            ),
          ),
          child: ClipOval(
            child: ExcludeSemantics(child: AgentAvatar(sprite, size: _size)),
          ),
        ),
      ),
    );
  }
}

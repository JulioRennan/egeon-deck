import 'package:flutter/widgets.dart';

import '../../../../../commons/utils/agent_avatar.dart';
import '../../../../../commons/widgets/agent_avatar.dart';
import '../../../../../commons/widgets/eg/button.dart';
import '../../../../../commons/widgets/eg/framed_dialog.dart';
import '../../../../../commons/widgets/eg/identity.dart';
import '../../../../../commons/widgets/eg/pressable.dart';
import '../../../../../commons/widgets/form_dialog.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';

/// O retrato e a cor de fundo escolhidos.
typedef AvatarChoice = ({String sprite, Identity color});

/// Os retratos e as cores para escolher, a partir do [current] e da [color].
/// Devolve a escolha, ou nulo se cancelou. [name] é de quem é o retrato.
Future<AvatarChoice?> showAvatarPicker(
  BuildContext context, {
  required String current,
  required String name,
  required Identity color,
}) => showFormDialog<AvatarChoice>(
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
  final Identity color;
  final void Function([AvatarChoice? choice]) close;

  @override
  State<_AvatarPicker> createState() => _AvatarPickerState();
}

class _AvatarPickerState extends State<_AvatarPicker> {
  late String _chosen = widget.current;
  late Identity _color = widget.color;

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
    leading: AgentPortrait(_chosen, size: 80, color: _color.color(context.eg)),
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
        onPressed: () => widget.close((sprite: _chosen, color: _color)),
      ),
    ],
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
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
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s6,
            EgeonSpace.s2,
            EgeonSpace.s6,
            EgeonSpace.s4,
          ),
          child: _Tints(
            chosen: _color,
            onPicked: (color) => setState(() => _color = color),
          ),
        ),
      ],
    ),
  );
}

/// "Cor do fundo": as 12 cores de identidade do DS. A escolhida vira a cor do
/// agente, no fundo do retrato e no nome.
class _Tints extends StatelessWidget {
  const _Tints({required this.chosen, required this.onPicked});

  final Identity chosen;
  final ValueChanged<Identity> onPicked;

  static const _size = 24.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Cor do fundo',
          style: EgeonType.caption.copyWith(
            letterSpacing: 0,
            color: c.textMuted,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: EgeonSpace.s2,
          runSpacing: EgeonSpace.s2,
          children: [
            for (final tint in Identity.values)
              Semantics(
                selected: tint == chosen,
                child: Pressable(
                  key: ValueKey('tint-${tint.name}'),
                  onPressed: () => onPicked(tint),
                  semanticLabel: tint.name,
                  builder: (context, state) => Container(
                    width: _size,
                    height: _size,
                    decoration: BoxDecoration(
                      color: tint.color(c),
                      shape: BoxShape.circle,
                      // O aro da escolhida se descola do disco por um vão na
                      // cor do diálogo, como no desenho.
                      boxShadow: tint == chosen
                          ? [
                              BoxShadow(color: tint.color(c), spreadRadius: 4),
                              BoxShadow(color: c.graphite, spreadRadius: 2),
                            ]
                          : state.hovered
                          ? [BoxShadow(color: c.lineHover, spreadRadius: 2)]
                          : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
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

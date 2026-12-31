import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../../commons/widgets/cli_logo.dart';
import '../../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../../commons/widgets/eg/pressable.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';

/// Os CLIs lado a lado, até quatro por fileira: o logo, o nome e o que roda.
class CliCards extends StatelessWidget {
  const CliCards({
    required this.clis,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<CliChoice> clis;
  final String? selected;

  /// Só quando muda.
  final ValueChanged<String> onSelected;

  static const _gap = EgeonSpace.s2;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = math.max(1, math.min(4, clis.length));
      final width = (box.maxWidth - _gap * (columns - 1)) / columns;
      return Wrap(
        spacing: _gap,
        runSpacing: _gap,
        children: [
          for (final cli in clis)
            SizedBox(
              // Para baixo: o arredondamento não pode derrubar o último.
              width: width.floorToDouble(),
              child: _CliCard(
                key: ValueKey('cli-${cli.key}'),
                cli: cli,
                on: cli.key == selected,
                onPressed: () {
                  if (cli.key != selected) onSelected(cli.key);
                },
              ),
            ),
        ],
      );
    },
  );
}

class _CliCard extends StatelessWidget {
  const _CliCard({
    required this.cli,
    required this.on,
    required this.onPressed,
    super.key,
  });

  final CliChoice cli;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      selected: on,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: cli.name,
        builder: (context, state) => Container(
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: on
                ? c.accentSoft
                : state.hovered
                ? c.graphite
                : c.obsidian,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: on ? c.accent : c.line,
              width: on ? EgeonBorder.focus : EgeonBorder.hairline,
            ),
          ),
          child: Row(
            children: [
              if (cliHasLogo(cli.key))
                CliLogo(cli.key, size: 26)
              else
                SizedBox.square(
                  dimension: 26,
                  child: EgIcon(
                    EgIcons.agent,
                    size: EgIconSize.lg,
                    color: c.textMuted,
                  ),
                ),
              const SizedBox(width: EgeonSpace.s2),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cli.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: EgeonType.small.copyWith(
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if (cli.command.isNotEmpty)
                      Text(
                        cli.command,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: EgeonType.monoMeta.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w400,
                          color: c.textMuted,
                          decoration: TextDecoration.none,
                        ),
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

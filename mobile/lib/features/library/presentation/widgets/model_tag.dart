import 'package:egeon_ds/commons/widgets/cli_logo.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';

/// O logo do CLI e o modelo: "✳ Sonnet 5.6".
class ModelTag extends StatelessWidget {
  const ModelTag({
    required this.cli,
    required this.model,
    this.style,
    this.logo = 14,
    super.key,
  });

  final String? cli;

  /// Nulo, o padrão do CLI.
  final String? model;
  final TextStyle? style;
  final double logo;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (cli case final cli? when cliHasLogo(cli)) ...[
        CliLogo(cli, size: logo),
        SizedBox(width: logo > 14 ? 5 : 6),
      ],
      Flexible(
        child: Text(
          model ?? 'padrão',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style:
              style ??
              TouchType.small.copyWith(color: context.eg.textSecondary),
        ),
      ),
    ],
  );
}

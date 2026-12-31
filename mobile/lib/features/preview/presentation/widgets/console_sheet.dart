import 'package:egeon_ds/commons/widgets/web_preview/web_page.dart';
import 'package:egeon_ds/commons/widgets/web_preview/web_preview_controller.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/sheet.dart';

/// "1 erro, 2 avisos".
String consoleCount(WebPreviewValue page) => [
  if (page.errors > 0) page.errors == 1 ? '1 erro' : '${page.errors} erros',
  if (page.warnings > 0)
    page.warnings == 1 ? '1 aviso' : '${page.warnings} avisos',
].join(', ');

/// O que a página escreveu no console, do mais novo ao mais antigo.
Future<void> showConsole(BuildContext context, List<ConsoleEntry> entries) =>
    showSheet<void>(context, (context) {
      final c = context.eg;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Console', style: TouchType.sheet),
          const SizedBox(height: 12),
          for (final (i, entry) in entries.reversed.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: i == 0 ? null : Border(top: BorderSide(color: c.line)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    entry.level == ConsoleLevel.error ? 'Erro' : 'Aviso',
                    style: TouchType.section.copyWith(
                      color: entry.level == ConsoleLevel.error
                          ? c.danger
                          : c.attention,
                    ),
                  ),
                  Text(entry.text, style: TouchType.code),
                ],
              ),
            ),
        ],
      );
    });

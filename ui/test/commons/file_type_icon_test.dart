import 'package:egeon_deck/commons/widgets/file_type_icon.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/eg_host.dart';

/// O ícone de arquivo (decisão 97): lê o manifesto dos assets e desenha o SVG
/// do tipo, no tamanho pedido.
void main() {
  testWidgets('desenha o SVG do tipo do arquivo e da pasta', (tester) async {
    await tester.runAsync(FileTypeIcon.load);
    await tester.pumpWidget(
      egHost(
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FileTypeIcon('src/main.rs'),
            FileTypeIcon('src', folder: true, open: true, size: 16),
            FileTypeIcon('sem-tipo'),
          ],
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('file-icon-rust')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('file-icon-folder-src-open')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('file-icon-file')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('file-icon-loading')),
      findsNothing,
      reason: 'os três SVG foram lidos e desenhados',
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('file-icon-rust'))),
      const Size(14, 14),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('file-icon-folder-src-open'))),
      const Size(16, 16),
    );
  });
}

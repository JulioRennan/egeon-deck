import 'dart:convert';
import 'dart:io';

import 'package:egeon_deck/commons/widgets/eg/info_pill.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_block_view.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/message_images.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/hand_cursor.dart';

/// Um PNG cinza de 200×200, para o visualizador ter onde clicar.
final _square = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAMgAAADICAIAAAAiOjnJAAABcUlEQVR42u3SMQ0AAAzDsEIv9KKYtMOGECWFA5EAY2EsjAXGwlgYC4yFsTAWGAtjYSwwFsbCWGAsjIWxwFgYC2OBsTAWxgJjYSyMBcbCWBgLjIWxMBYYC2NhLDAWxsJYYCyMhbHAWBgLY4GxMBbGAmNhLIwFxsJYGAuMhbEwFhgLY2EsMBbGwlhgLIyFscBYGAtjgbEwFsYCY2EsjAXGwlgYC4yFsTAWGAtjYSwwFsbCWBgLjIWxMBYYC2NhLDAWxsJYYCyMhbHAWBgLY4GxMBbGAmNhLIwFxsJYGAuMhbEwFhgLY2EsMBbGwlhgLIyFscBYGAtjgbEwFsYCY2EsjAXGwlgYC4yFsTAWGAtjYSwwFsbCWGAsjIWxwFgYC2OBsTAWxgJjYSyMBcbCWBgLjIWxMBYYC2NhLDAWxsJYYCyMhbEwFhgLY2EsMBbGwlhgLIyFscBYGAtjgbEwFsYCY2EsjAXGwlgYC4yFsTAWGItvBhZ8bbdMERnAAAAAAElFTkSuQmCC',
);

/// Um PNG de 1×1.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGD4DwABBAEAX+XDSwAAAABJRU5ErkJggg==',
);

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('egeon-imagens'));
  tearDown(() {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    dir.deleteSync(recursive: true);
  });

  String file(String name, [List<int>? bytes]) {
    final path = '${dir.path}/$name';
    File(path).writeAsBytesSync(bytes ?? _png);
    return path;
  }

  Map<String, Object?> prompt(
    List<String> paths, {
    int? images,
    String text = 'Veja isto',
    Map<String, Object?> extra = const {},
  }) => {
    'kind': 'prompt',
    'id': 'x',
    'messageKey': 'm',
    'first': true,
    'last': true,
    'to': {'id': 'front', 'address': 'deck/front', 'isAgent': true},
    'text': text,
    'images': images ?? paths.length,
    'attachments': [
      for (final path in paths) {'path': path, 'kind': 'image'},
    ],
    'at': '2026-12-04T22:40:00',
    ...extra,
  };

  Future<void> show(WidgetTester tester, Map<String, Object?> block) =>
      tester.pumpWidget(
        egHost(
          SizedBox(
            width: 900,
            child: ChatBlockView(
              block: ChatBlock.fromMap(block),
              actions: ChatRowActions(
                onToggleStep: (_) {},
                onCycleGroup: (_) {},
                onQuote: (_) {},
              ),
            ),
          ),
          size: const Size(1000, 800),
        ),
      );

  Finder thumb(int i) => find.byKey(ValueKey('message-image-$i'));
  final viewer = find.byKey(const ValueKey('image-viewer'));

  test('o prompt lê os anexos; o que não é imagem fica de fora', () {
    final block = ChatBlock.fromMap(
      prompt(
        const [],
        images: 1,
        extra: {
          'attachments': [
            {'path': '/tmp/a.png', 'kind': 'image'},
            {'path': '/tmp/b.mp3', 'kind': 'audio'},
          ],
        },
      ),
    ) as PromptBlock;
    expect(block.attachments, hasLength(2));
    expect(block.imagePaths, ['/tmp/a.png']);
    expect(block.imagesLabel, 'imagem');
  });

  testEg('uma imagem ocupa a largura do balão, acima do texto', (tester) async {
    await show(tester, prompt([file('a.png')]));
    expect(thumb(0), findsOneWidget);
    expect(find.byType(InfoPill), findsNothing);
    final size = tester.getSize(thumb(0));
    expect(size.width, 492);
    expect(size.height, MessageImages.singleHeight);
    expect(
      tester.getBottomLeft(thumb(0)).dy,
      lessThan(tester.getTopLeft(find.text('Veja isto')).dy),
    );
    final image = tester.widget<Image>(
      find.descendant(of: thumb(0), matching: find.byType(Image)),
    );
    expect((image.image as ResizeImage).width, isNotNull);
    expectHandOnEveryClickable(tester);
  });

  testEg('três imagens vão em grade: uma na linha toda, duas lado a lado', (
    tester,
  ) async {
    await show(tester, prompt([file('a.png'), file('b.png'), file('c.png')]));
    for (var i = 0; i < 3; i++) {
      expect(thumb(i), findsOneWidget);
    }
    expect(tester.getSize(thumb(0)).width, 492);
    expect(tester.getSize(thumb(1)).width, 244);
    expect(tester.getTopLeft(thumb(1)).dy, tester.getTopLeft(thumb(2)).dy);
    expect(
      tester.getTopLeft(thumb(1)).dy,
      greaterThan(tester.getBottomLeft(thumb(0)).dy),
    );
    expect(find.byType(InfoPill), findsNothing);
  });

  testEg('a mesma imagem duas vezes são duas miniaturas', (tester) async {
    final a = file('a.png');
    await show(tester, prompt([a, a]));
    expect(thumb(0), findsOneWidget);
    expect(thumb(1), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testEg('arquivo que sumiu volta para a pastilha', (tester) async {
    await show(tester, prompt(['${dir.path}/sumiu.png'], text: ''));
    expect(find.byType(Image), findsNothing);
    expect(find.text('imagem'), findsOneWidget);
  });

  testEg('a pastilha conta só as que não dá para mostrar', (tester) async {
    await show(
      tester,
      prompt([file('a.png'), '${dir.path}/sumiu.png'], images: 3),
    );
    expect(thumb(0), findsOneWidget);
    expect(thumb(1), findsNothing);
    expect(find.text('2 imagens'), findsOneWidget);
  });

  testEg('arquivo que não decodifica também cai na pastilha', (tester) async {
    await show(tester, prompt([file('ruim.png', utf8.encode('nada'))]));
    // A leitura é de verdade e as continuações dela, do relógio falso: os
    // dois andam alternados até a falha chegar.
    for (var i = 0; i < 50 && thumb(0).evaluate().isNotEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(thumb(0), findsNothing);
    expect(find.text('imagem'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testEg('entre agentes fica só a pastilha', (tester) async {
    await show(
      tester,
      prompt([file('a.png')], extra: {'from': 'maestro', 'open': true}),
    );
    expect(thumb(0), findsNothing);
    expect(find.byType(InfoPill), findsOneWidget);
  });

  group('visualizador', () {
    Future<void> open(WidgetTester tester, {List<int>? bytes}) async {
      await show(tester, prompt([file('a.png'), file('b.png', bytes)]));
      expect(viewer, findsNothing);
      await tester.tap(thumb(1));
      await tester.pumpAndSettle();
      final image = tester.widget<Image>(viewer);
      final source = (image.image as ResizeImage).imageProvider as FileImage;
      expect(source.file.path, '${dir.path}/b.png');
    }

    testEg('o clique abre e o Esc fecha', (tester) async {
      await open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(viewer, findsNothing);
    });

    testEg('o ✕ fecha', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('image-viewer-close')));
      await tester.pumpAndSettle();
      expect(viewer, findsNothing);
    });

    testEg('o clique na imagem não fecha', (tester) async {
      await open(tester, bytes: _square);
      for (var i = 0; i < 50 && tester.getSize(viewer).isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(tester.getSize(viewer).isEmpty, isFalse);
      await tester.tapAt(tester.getCenter(viewer));
      await tester.pumpAndSettle();
      expect(viewer, findsOneWidget);
    });

    testEg('o clique fora da imagem fecha', (tester) async {
      await open(tester);
      await tester.tapAt(const Offset(10, 790));
      await tester.pumpAndSettle();
      expect(viewer, findsNothing);
    });
  });
}

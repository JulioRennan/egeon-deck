import 'package:egeon_deck/features/chat/presentation/widgets/chat_face.dart';
import 'package:egeon_deck/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_deck/commons/widgets/eg/icon_button.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/domain/entities/permission_request.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_composer.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/permission_tray.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';

const front = ChatParticipantInfo(
  id: 'front',
  address: 'deck/front',
  isAgent: true,
);
const back = ChatParticipantInfo(
  id: 'back',
  address: 'deck/back',
  isAgent: true,
);

Future<List<String>> mount(
  WidgetTester tester, {
  ChatParticipantInfo? target = front,
  List<Widget> above = const [],
  ValueChanged<String>? onPick,
  double width = 1000,
  Widget? traits,
}) async {
  tester.view
    ..physicalSize = Size(width, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final sent = <String>[];
  await tester.pumpWidget(
    egHost(
      fill: true,
      ChatComposer(
        target: target,
        participants: const [front, back],
        onPickTarget: onPick,
        onSend: sent.add,
        above: above,
        traits: traits,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return sent;
}

void main() {
  testWidgets('arrastar o mouse no campo seleciona, e a seleção aparece', (
    tester,
  ) async {
    await mount(tester);
    await tester.enterText(find.byType(EditableText), 'uma mensagem comprida');
    await tester.pump();
    final box = tester.getRect(find.byType(EditableText));
    final mouse = await tester.startGesture(
      box.centerLeft + const Offset(1, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await mouse.moveBy(const Offset(60, 0));
    await tester.pump();
    await mouse.moveBy(const Offset(60, 0));
    await mouse.up();
    await tester.pumpAndSettle();

    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.controller.selection.isCollapsed, isFalse);
    expect(
      field.selectionColor,
      tester.element(find.byType(ChatComposer)).eg.termSelection,
    );
  });

  testWidgets('o modelo e o esforço aparecem em qualquer largura', (
    tester,
  ) async {
    const traits = Text('Opus 5.5 · médio', key: ValueKey('traits'));
    await mount(tester, traits: traits);
    expect(find.byKey(const ValueKey('traits')), findsOneWidget);
    // O chat dividido com o canvas, o painel no mínimo e o mini chat.
    for (final width in [460.0, 400.0, 360.0]) {
      await mount(tester, traits: traits, width: width);
      expect(find.byKey(const ValueKey('traits')), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('o rosto do campo tem o estado do agente, sem o selo', (
    tester,
  ) async {
    const working = ChatParticipantInfo(
      id: 'front',
      address: 'deck/front',
      isAgent: true,
      activity: 'working',
    );
    await mount(tester, target: working);
    final face = tester.widget<ChatFace>(find.byType(ChatFace));
    expect((face.activity, face.badged), ('working', false));
  });

  testWidgets('na janela mínima o rosto sai e nada estoura', (tester) async {
    await mount(tester, width: 300);
    expect(find.byType(ChatFace), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('o composer é um cartão sólido de 720, com o convite', (
    tester,
  ) async {
    await mount(tester, onPick: (_) {});
    final card = find.byKey(const ValueKey('composer-card'));
    expect(
      (tester.widget<DecoratedBox>(card).decoration as BoxDecoration).color,
      EgeonColors.dark.carbon,
    );
    expect(tester.getSize(card).width, lessThanOrEqualTo(720));
    expect(find.textContaining('Mensagem para '), findsOneWidget);
    expect(find.text('para'), findsOneWidget);
    expect(find.byKey(const ValueKey('composer-target')), findsOneWidget);
  });

  testWidgets('a pílula do enviar é cinza sem texto e azul com ele', (
    tester,
  ) async {
    final sent = await mount(tester);
    Color pill() => tester
        .widget<ColoredBox>(find.byKey(const ValueKey('composer-send-pill')))
        .color;
    expect(pill(), EgeonColors.dark.steel);
    expect(
      find.byWidgetPredicate((w) => w is EgIcon && w.icon == EgIcons.sendPlane),
      findsOneWidget,
      reason: 'o aviãozinho é o ícone de enviar',
    );
    await tester.enterText(find.byType(EditableText), 'oi');
    await tester.pump();
    expect(pill(), EgeonColors.dark.primary);
    await tester.tap(find.byKey(const ValueKey('composer-send')));
    await tester.pump();
    expect(sent, ['oi']);
  });

  testWidgets('comandos e menção, no +, digitam o caractere no campo', (
    tester,
  ) async {
    await mount(tester);
    Future<void> pick(String label) async {
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is IconButton && w.icon == EgIcons.plus,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.text('Anexar arquivo'),
        findsNothing,
        reason: 'sem quem anexe, não oferece',
      );
      await tester.tap(find.text(label));
      await tester.pump(const Duration(milliseconds: 300));
    }

    await pick('Comando ou skill');
    await pick('Mencionar agente');
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      '/@',
    );
  });

  testWidgets('o destinatário abre a lista e escolher foca o agente', (
    tester,
  ) async {
    final picked = <String>[];
    await mount(tester, onPick: picked.add);
    await tester.tap(find.byKey(const ValueKey('composer-target')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('back'));
    await tester.pump();
    expect(picked, ['back']);
  });

  testWidgets('sem ninguém na conversa, não manda e avisa', (tester) async {
    await mount(tester, target: null);
    expect(find.text('Nenhum agente na conversa ainda'), findsOneWidget);
    expect(find.text('para'), findsNothing);
  });

  group('permissão acima do campo, dentro do composer', () {
    Widget tray(PermissionRequest r, List<String> log) => PermissionTray(
      request: r,
      agentName: 'revisor',
      onAnswer: (id, a) => log.add('$id:$a'),
      onChoose: (id, c) => log.add('$id:$c'),
      onAnswerAll: (id, a) => log.add('$id:$a'),
    );

    testWidgets('Permitir · Sempre · Negar, sem caixa própria', (tester) async {
      final log = <String>[];
      await mount(
        tester,
        above: [
          tray(
            const PermissionRequest(
              id: 'p1',
              tool: 'Edit',
              summary: 'lib/canvas/toolbar.dart',
              canAlwaysAllow: true,
            ),
            log,
          ),
        ],
      );
      expect(find.text('Permitir'), findsOneWidget);
      expect(find.text('Sempre'), findsOneWidget);
      expect(find.text('Negar'), findsOneWidget);
      expect(find.textContaining('quer editar'), findsOneWidget);
      expect(
        find.textContaining('lib/canvas/toolbar.dart', findRichText: true),
        findsOneWidget,
      );
      final box =
          tester
                  .widget<DecoratedBox>(
                    find.byKey(const ValueKey('permission-tray')),
                  )
                  .decoration
              as BoxDecoration;
      expect(box.color, isNull, reason: 'é o topo do campo, não um aviso');
      await tester.tap(find.text('Sempre'));
      await tester.tap(find.text('Negar'));
      await tester.tap(find.text('Permitir'));
      expect(log, ['p1:always', 'p1:deny', 'p1:allow']);
    });

    testWidgets('sem sugestão de regra, não há "Sempre"', (tester) async {
      await mount(
        tester,
        above: [
          tray(const PermissionRequest(id: 'p', tool: 'Bash'), <String>[]),
        ],
      );
      expect(find.text('Sempre'), findsNothing);
    });
  });
}

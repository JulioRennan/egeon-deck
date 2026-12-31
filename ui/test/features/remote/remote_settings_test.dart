import 'package:egeon_deck/features/remote/domain/entities/remote_access.dart';
import 'package:egeon_deck/features/remote/presentation/cubit/remote_cubit.dart';
import 'package:egeon_deck/features/remote/presentation/widgets/qr_code.dart';
import 'package:egeon_deck/features/remote/presentation/widgets/remote_presence.dart';
import 'package:egeon_deck/features/remote/presentation/widgets/remote_settings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_remote_repository.dart';

const _phone = RemoteDevice(id: 'd1', name: 'iPhone', online: true);
const _on = RemoteAccess(
  enabled: true,
  link: RemoteLink.online,
  relay: 'wss://relay.teste',
  defaultRelay: 'wss://padrao.teste',
  devices: [_phone],
);

void main() {
  late FakeRemoteRepository remote;
  late RemoteCubit cubit;

  setUp(() => remote = FakeRemoteRepository());

  Future<void> show(WidgetTester tester, RemoteAccess access) async {
    remote.access.add(access);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  // O cubit nasce no relógio do teste: fora dele o stream não anda com o pump.
  Future<void> open(WidgetTester tester, Widget child) {
    cubit = RemoteCubit(remote);
    addTearDown(cubit.close);
    return tester.pumpWidget(
      egHost(fill: true, BlocProvider.value(value: cubit, child: child)),
    );
  }

  Future<void> tap(WidgetTester tester, String what) async {
    final key = find.byKey(ValueKey(what));
    await tester.tap(key.evaluate().isEmpty ? find.text(what) : key);
    await tester.pump(const Duration(milliseconds: 300));
  }

  Widget settings() => const SingleChildScrollView(child: RemoteSettings());

  testWidgets('recusado sem a chave, colar a chave e salvar a manda ao core', (
    tester,
  ) async {
    await open(tester, settings());
    await show(
      tester,
      const RemoteAccess(
        enabled: true,
        link: RemoteLink.failed,
        problem: 'este relay pede uma chave de acesso',
        relay: 'wss://relay.teste',
      ),
    );
    final field = find.descendant(
      of: find.byKey(const ValueKey('relay-key')),
      matching: find.byType(EditableText),
    );
    await tester.enterText(field, 'abre');
    await tester.pump();
    await tap(tester, 'relay-save');
    expect(remote.log.single, contains('chave=abre'));
  });

  testWidgets('desligado, só oferece ligar e o relay', (tester) async {
    await open(tester, settings());
    await show(tester, const RemoteAccess());
    expect(find.text('Parear celular'), findsNothing);
    expect(find.textContaining('o relay não as lê'), findsOneWidget);
    await tap(tester, 'remote-enabled');
    expect(remote.log, ['ligado=true']);
  });

  testWidgets(
    'avisa que o relay de dentro do computador não serve ao celular',
    (tester) async {
      await open(tester, settings());
      await show(tester, _on);
      expect(find.textContaining('só existe neste computador'), findsNothing);
      await show(
        tester,
        const RemoteAccess(
          enabled: true,
          link: RemoteLink.online,
          relay: 'ws://127.0.0.1:18787',
        ),
      );
      expect(find.textContaining('só existe neste computador'), findsOneWidget);
    },
  );

  testWidgets('mostra o código com o tempo que falta e o cancela', (
    tester,
  ) async {
    await open(tester, settings());
    await show(tester, _on);
    await tap(tester, 'remote-pair');
    await show(
      tester,
      RemoteAccess(
        enabled: true,
        link: RemoteLink.online,
        pairing: RemotePairing(
          qr: const ['101', '010', '111'],
          link: 'egeon://pair?v=1',
          expiresAt: DateTime.now().add(const Duration(seconds: 90)),
        ),
      ),
    );
    expect(find.byType(QrCode), findsOneWidget);
    expect(find.textContaining('Vale por 1:'), findsOneWidget);
    await tap(tester, 'remote-pair');
    expect(remote.log, ['parear=true', 'parear=false']);
  });

  testWidgets('sem conexão com o relay não há o que parear', (tester) async {
    await open(tester, settings());
    await show(
      tester,
      const RemoteAccess(
        enabled: true,
        link: RemoteLink.failed,
        problem: 'falta o endereço do relay',
      ),
    );
    expect(find.text('Sem conexão com o relay'), findsOneWidget);
    expect(find.text('falta o endereço do relay'), findsOneWidget);
    await tap(tester, 'remote-pair');
    expect(remote.log, isEmpty);
  });

  testWidgets('revogar pede o segundo clique', (tester) async {
    await open(tester, settings());
    await show(tester, _on);
    await tap(tester, 'revoke-d1');
    expect(remote.log, isEmpty);
    await tap(tester, 'revoke-d1');
    expect(remote.log, ['revoga=d1']);
  });

  testWidgets('a conexão ganha um nome, e cancelar não muda nada', (
    tester,
  ) async {
    await open(tester, settings());
    await show(tester, _on);
    await tap(tester, 'rename-d1');
    await tester.enterText(find.byType(EditableText).first, 'Meu iPhone');
    await tap(tester, 'Cancelar');
    expect(remote.log, isEmpty);
    await tap(tester, 'rename-d1');
    await tester.enterText(find.byType(EditableText).first, ' Meu iPhone ');
    await tap(tester, 'device-name-save');
    expect(remote.log, ['renomeia=d1:Meu iPhone']);
    expect(find.byKey(const ValueKey('device-name')), findsNothing);
  });

  testWidgets('testa e troca o relay, e conta a recusa', (tester) async {
    await open(tester, settings());
    await show(tester, _on);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('relay-address')),
        matching: find.byType(EditableText),
      ),
      'wss://meu.teste',
    );
    await tester.pump();
    remote.refusal = 'o relay não respondeu';
    await tap(tester, 'relay-test');
    expect(find.text('o relay não respondeu'), findsOneWidget);
    await tap(tester, 'relay-save');
    await tap(tester, 'Voltar ao padrão');
    expect(remote.log, [
      'teste=wss://meu.teste',
      'relay=wss://meu.teste',
      'relay=',
    ]);
  });

  testWidgets('o pedido recusado aparece no alto', (tester) async {
    await open(tester, settings());
    await show(tester, _on);
    remote.refusal = 'o Keychain negou';
    await tap(tester, 'remote-enabled');
    expect(find.text('o Keychain negou'), findsOneWidget);
  });

  testWidgets('o celular conectado aparece no cabeçalho e se desconecta', (
    tester,
  ) async {
    await open(tester, const Center(child: RemotePresence()));
    await show(tester, const RemoteAccess(enabled: true));
    expect(find.byKey(const ValueKey('remote-presence')), findsNothing);
    await show(tester, _on);
    await tap(tester, 'remote-presence');
    await tap(tester, 'Desconectar iPhone');
    expect(remote.log, ['desconecta=d1']);
  });

  testWidgets('quem leu o código só entra com um sim', (tester) async {
    await open(tester, const RemoteDoor(child: SizedBox.expand()));
    const asking = RemoteAccess(
      enabled: true,
      pairing: RemotePairing(asking: 'iPhone'),
    );
    await show(tester, asking);
    expect(find.text('Parear com iPhone?'), findsOneWidget);
    await tap(tester, 'remote-accept');
    expect(remote.log, ['aceito=true']);
    await show(tester, _on);
    expect(find.text('Parear com iPhone?'), findsNothing);
  });

  testWidgets('o mesmo celular de novo avisa que troca a conexão', (
    tester,
  ) async {
    await open(tester, const RemoteDoor(child: SizedBox.expand()));
    await show(
      tester,
      const RemoteAccess(
        enabled: true,
        pairing: RemotePairing(asking: 'iPhone', replaces: 'Meu iPhone'),
      ),
    );
    expect(find.textContaining('já está pareado como “Meu iPhone”'), findsOne);
  });

  testWidgets('o pedido que venceu leva a pergunta e não responde', (
    tester,
  ) async {
    await open(tester, const RemoteDoor(child: SizedBox.expand()));
    await show(
      tester,
      const RemoteAccess(enabled: true, pairing: RemotePairing(asking: 'X')),
    );
    await show(tester, _on);
    expect(find.text('Parear com X?'), findsNothing);
    expect(remote.log, isEmpty);
  });
}

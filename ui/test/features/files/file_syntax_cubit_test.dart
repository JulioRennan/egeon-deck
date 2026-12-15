import 'dart:async';

import 'package:egeon_deck/core/adapters/injector.dart' show inject;
import 'package:egeon_deck/features/files/domain/entities/file_document.dart';
import 'package:egeon_deck/features/files/presentation/cubit/file_syntax_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_files_repository.dart';
import '../../support/inject_fakes.dart';
import '../../support/pump.dart';

/// As cores pelo tree-sitter (decisão 96): o disco vem colorido no tópico, o
/// texto da aba é pedido com `file_syntax` depois da pausa, e a resposta de
/// uma versão velha da aba não pinta nada.
void main() {
  const path = 'src/a.rs';
  final pause = FileSyntaxCubit.pause + const Duration(milliseconds: 30);
  late FakeFilesRepository repo;

  FileDocument disk(String text, List<int>? syntax) =>
      FileDocument(path: path, text: text, version: '1', syntax: syntax);

  FileSyntaxCubit open() =>
      inject<FileSyntaxCubit>((workbenchId: 'w', path: path));

  setUp(() {
    repo = FakeFilesRepository()..syntaxOf = (text) => [1, 0, text.length, 1];
    injectFakes(files: repo);
  });

  test('o texto do disco pinta na hora, sem pedir nada', () async {
    final cubit = open();
    cubit.show(disk('fn a', [1, 0, 2, 1]), 'fn a');
    final painted = cubit.state as FileSyntaxPainted;
    expect(painted.highlights.lines, ['fn a']);
    expect(painted.highlights.runs(0).single.length, 2);
    await Future<void>.delayed(pause);
    expect(repo.syntaxAsked, isEmpty);
    await cubit.close();
  });

  test('sem gramática fica o realce local e não pede nada', () async {
    final cubit = open();
    cubit.show(disk('x', null), 'xy');
    await Future<void>.delayed(pause);
    expect(cubit.state, isA<FileSyntaxLocal>());
    expect(repo.syntaxAsked, isEmpty);
    await cubit.close();
  });

  test('a aba editada pede depois da pausa, só o último texto', () async {
    final cubit = open();
    final document = disk('fn a', [1, 0, 2, 1]);
    cubit.show(document, 'fn a');
    cubit.show(document, 'fn ab');
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(repo.syntaxAsked, isEmpty, reason: 'ainda na pausa');
    cubit.show(document, 'fn abc');
    await Future<void>.delayed(pause);
    expect(repo.syntaxAsked.map((a) => a.text), ['fn abc']);
    expect(repo.syntaxAsked.single.path, path);
    final painted = cubit.state as FileSyntaxPainted;
    expect(painted.highlights.lines, ['fn abc']);
    expect(painted.highlights.runs(0).single.length, 6);
    await cubit.close();
  });

  test('a resposta de uma versão velha da aba é descartada', () async {
    final cubit = open();
    final document = disk('fn a', [1, 0, 2, 1]);
    cubit.show(document, 'fn a');
    final hold = repo.holdSyntax = Completer<void>();
    final seen = <FileSyntaxState>[];
    final listening = cubit.stream.listen(seen.add);

    cubit.show(document, 'fn ab');
    await Future<void>.delayed(pause);
    cubit.show(document, 'fn abc');
    await Future<void>.delayed(pause);
    final [old, latest] = repo.syntaxAsked;
    expect(latest.rev, greaterThan(old.rev));

    hold.complete();
    await pump();
    expect(seen, hasLength(1), reason: 'só a resposta da versão atual pinta');
    expect(seen.single.highlights!.lines, ['fn abc']);
    await listening.cancel();
    await cubit.close();
  });

  test('voltar ao texto do disco cancela o pedido em curso', () async {
    final cubit = open();
    final document = disk('fn a', [1, 0, 2, 1]);
    cubit.show(document, 'fn a');
    final hold = repo.holdSyntax = Completer<void>();
    cubit.show(document, 'fn ab');
    await Future<void>.delayed(pause);
    cubit.show(document, 'fn a');
    hold.complete();
    await pump();
    expect(cubit.state.highlights!.lines, ['fn a']);
    expect(cubit.state.highlights!.runs(0).single.length, 2);
    await cubit.close();
  });

  test(
    'o arquivo que a própria UI gravou não usa as cores do texto anterior',
    () async {
      final cubit = open();
      final document = disk('fn a', [1, 0, 2, 1]);
      cubit.show(document, 'fn a');
      final hold = repo.holdSyntax = Completer<void>();
      cubit.show(document, 'fn ab');
      // Gravou antes de a resposta chegar: o documento novo traz os trechos de
      // 'fn a'.
      final saved = document.saved('fn ab', '2');
      cubit.show(saved, 'fn ab');
      expect(cubit.state.highlights!.lines, [
        'fn a',
      ], reason: 'nada novo ainda');
      hold.complete();
      await Future<void>.delayed(pause);
      expect(repo.syntaxAsked.last.text, 'fn ab');
      expect(cubit.state.highlights!.lines, ['fn ab']);
      await cubit.close();
    },
  );

  test(
    'aberto com edição de antes: as cores do disco valem até responder',
    () async {
      final cubit = open();
      cubit.show(disk('fn a\nfn b', [1, 0, 2, 1, 2, 0, 2, 1]), 'fn a\nfn b!');
      expect(cubit.state.highlights!.lines, ['fn a', 'fn b']);
      await Future<void>.delayed(pause);
      expect(repo.syntaxAsked.single.text, 'fn a\nfn b!');
      await cubit.close();
    },
  );

  test('a resposta sem gramática volta ao realce local', () async {
    repo.syntaxOf = (_) => null;
    final cubit = open();
    final document = disk('fn a', [1, 0, 2, 1]);
    cubit.show(document, 'fn ab');
    await Future<void>.delayed(pause);
    expect(cubit.state, isA<FileSyntaxLocal>());
    await cubit.close();
  });
}

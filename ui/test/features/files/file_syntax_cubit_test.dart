import 'dart:async';

import 'package:egeon_deck/commons/utils/code_highlights.dart';
import 'package:egeon_deck/commons/utils/text_edit.dart';
import 'package:egeon_deck/core/adapters/injector.dart' show inject;
import 'package:egeon_deck/features/files/domain/entities/file_document.dart';
import 'package:egeon_deck/features/files/presentation/cubit/file_syntax_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_files_repository.dart';
import '../../support/inject_fakes.dart';
import '../../support/pump.dart';

/// As cores pelo tree-sitter (decisão 96) e o `file_syntax` incremental
/// (rodada de desempenho): o disco vem colorido no tópico; a aba manda o
/// texto inteiro na primeira vez e depois só as trocas desde a versão que o
/// core tem, e a resposta remenda só as linhas que ele refez.
void main() {
  const path = 'src/a.rs';
  final pause = FileSyntaxCubit.pause + const Duration(milliseconds: 30);
  late FakeFilesRepository repo;

  /// Uma palavra-chave por linha, do tamanho da primeira palavra.
  List<int> keywords(String text) {
    final lines = text.split('\n');
    return [
      for (var i = 0; i < lines.length; i++)
        if (lines[i].isNotEmpty) ...[
          i + 1,
          0,
          lines[i].split(' ').first.length,
          1,
        ],
    ];
  }

  FileDocument disk(String text, List<int>? syntax) =>
      FileDocument(path: path, text: text, version: '1', syntax: syntax);

  setUp(() {
    repo = FakeFilesRepository()..syntaxOf = keywords;
    injectFakes(files: repo);
  });

  /// A aba: o texto, as linhas e cada troca, como o editor dá ao cubit.
  ({FileSyntaxCubit cubit, void Function(String) type}) open(
    FileDocument document,
  ) {
    final cubit = inject<FileSyntaxCubit>((workbenchId: 'w', path: path));
    var lines = document.text!.split('\n');
    cubit.show(document, document.text!, clean: true, lines: lines);
    void type(String text) {
      final next = text.split('\n');
      final edit = lineEdit(lines, next, '\n');
      lines = next;
      cubit.show(
        document,
        text,
        clean: text == document.text,
        edits: [?edit],
        lines: next,
      );
    }

    return (cubit: cubit, type: type);
  }

  List<int> lengths(CodeHighlights h) => [
    for (var i = 0; i < h.lines.length; i++)
      h.runs(i).isEmpty ? 0 : h.runs(i).single.length,
  ];

  test('o texto do disco pinta na hora, sem pedir nada', () async {
    final tab = open(disk('fn a', [1, 0, 2, 1]));
    final painted = tab.cubit.state as FileSyntaxPainted;
    expect(painted.highlights.lines, ['fn a']);
    expect(painted.highlights.runs(0).single.length, 2);
    await Future<void>.delayed(pause);
    expect(repo.syntaxAsked, isEmpty);
    await tab.cubit.close();
    expect(repo.syntaxClosed, isEmpty, reason: 'o core não tinha cópia');
  });

  test('sem gramática fica o realce local e não pede nada', () async {
    final tab = open(disk('x', null));
    tab.type('xy');
    await Future<void>.delayed(pause);
    expect(tab.cubit.state, isA<FileSyntaxLocal>());
    expect(repo.syntaxAsked, isEmpty);
    await tab.cubit.close();
  });

  test('a primeira vez vai o texto inteiro; depois, só as trocas', () async {
    final tab = open(
      disk('fn a\nlet b\nuse c', keywords('fn a\nlet b\nuse c')),
    );
    tab.type('fn a\nlet bb\nuse c');
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(repo.syntaxAsked, isEmpty, reason: 'ainda na pausa');
    tab.type('fn a\nlet bbb\nuse c');
    await Future<void>.delayed(pause);
    final first = repo.syntaxAsked.single;
    expect((first.text, first.base), ('fn a\nlet bbb\nuse c', null));

    tab.type('fn a\nlet bbb\nuse c\nmod d');
    await Future<void>.delayed(pause);
    final second = repo.syntaxAsked.last;
    expect(second.text, isNull, reason: 'não manda o texto de novo');
    expect(second.base, first.rev);
    expect(second.rev, greaterThan(first.rev));
    expect(second.edits.single.text, '\nmod d');
    final painted = tab.cubit.state as FileSyntaxPainted;
    expect(painted.highlights.lines, ['fn a', 'let bbb', 'use c', 'mod d']);
    expect(lengths(painted.highlights), [2, 3, 3, 3]);
    await tab.cubit.close();
    expect(repo.syntaxClosed, [path], reason: 'fechar a aba solta a cópia');
  });

  test('a resposta troca só as linhas from..to; as outras ficam', () async {
    final tab = open(
      disk('fn a\nlet b\nuse c', keywords('fn a\nlet b\nuse c')),
    );
    tab.type('fn a\nlet b\nuse cc');
    await Future<void>.delayed(pause);
    // O core muda de ideia sobre todas as linhas, mas só manda a editada.
    repo.syntaxOf = (text) => [
      for (final (i, n) in keywords(text).indexed) i % 4 == 2 ? n + 10 : n,
    ];
    tab.type('fn a\nlet b\nuse ccc');
    await Future<void>.delayed(pause);
    final h = tab.cubit.state.highlights!;
    expect(lengths(h), [2, 3, 13], reason: 'só a linha 3 veio de novo');
    await tab.cubit.close();
  });

  test('um pedido por vez: o próximo parte da versão confirmada', () async {
    final tab = open(disk('fn a', [1, 0, 2, 1]));
    final hold = repo.holdSyntax = Completer<void>();
    tab.type('fn ab');
    await Future<void>.delayed(pause);
    tab.type('fn abc');
    await Future<void>.delayed(pause);
    expect(repo.syntaxAsked, hasLength(1), reason: 'espera o primeiro');
    hold.complete();
    await pump();
    await pump();
    final [first, second] = repo.syntaxAsked;
    expect(second.base, first.rev);
    expect(second.edits.single.text, 'fn abc');
    expect(tab.cubit.state.highlights!.lines, ['fn abc']);
    await tab.cubit.close();
  });

  test('base que o core não tem: manda o texto inteiro de novo', () async {
    final tab = open(disk('fn a', [1, 0, 2, 1]));
    tab.type('fn ab');
    await Future<void>.delayed(pause);
    repo.copies.clear();
    tab.type('fn abc');
    await Future<void>.delayed(pause);
    await pump();
    final asked = repo.syntaxAsked;
    expect(asked, hasLength(3));
    expect(asked[1].base, isNotNull);
    expect(asked[2].text, 'fn abc', reason: 'resync');
    expect(tab.cubit.state.highlights!.lines, ['fn abc']);
    await tab.cubit.close();
  });

  test(
    'voltar ao texto do disco durante o pedido fica com as cores do disco',
    () async {
      final tab = open(disk('fn a', [1, 0, 2, 1]));
      final hold = repo.holdSyntax = Completer<void>();
      tab.type('fn ab');
      await Future<void>.delayed(pause);
      tab.type('fn a');
      hold.complete();
      await pump();
      expect(tab.cubit.state.highlights!.lines, ['fn a']);
      expect(tab.cubit.state.highlights!.runs(0).single.length, 2);
      await tab.cubit.close();
    },
  );

  test(
    'o arquivo que a própria UI gravou não usa as cores do texto anterior',
    () async {
      final document = disk('fn a', [1, 0, 2, 1]);
      final tab = open(document);
      tab.type('fn ab');
      // Gravou antes da pausa: o documento novo traz os trechos de 'fn a'.
      final saved = document.saved('fn ab', '2');
      tab.cubit.show(saved, 'fn ab', clean: true, lines: const ['fn ab']);
      await Future<void>.delayed(pause);
      expect(repo.syntaxAsked.last.text, 'fn ab');
      expect(tab.cubit.state.highlights!.lines, ['fn ab']);
      expect(tab.cubit.state.highlights!.runs(0).single.length, 2);
      await tab.cubit.close();
    },
  );

  test(
    'aberto com edição de antes: as cores do disco valem até responder',
    () async {
      final cubit = inject<FileSyntaxCubit>((workbenchId: 'w', path: path));
      cubit.show(
        disk('fn a\nfn b', [1, 0, 2, 1, 2, 0, 2, 1]),
        'fn a\nfn b!',
        clean: false,
      );
      expect(cubit.state.highlights!.lines, ['fn a', 'fn b']);
      await Future<void>.delayed(pause);
      expect(repo.syntaxAsked.single.text, 'fn a\nfn b!');
      await cubit.close();
    },
  );

  test('a resposta sem gramática volta ao realce local', () async {
    repo.syntaxOf = (_) => null;
    final tab = open(disk('fn a', [1, 0, 2, 1]));
    tab.type('fn ab');
    await Future<void>.delayed(pause);
    expect(tab.cubit.state, isA<FileSyntaxLocal>());
    await tab.cubit.close();
  });
}

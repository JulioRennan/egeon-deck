import 'dart:async';

import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/features/files/domain/entities/editor_layout.dart';
import 'package:egeon_deck/features/files/domain/entities/file_document.dart';
import 'package:egeon_deck/features/files/domain/entities/file_queries.dart';
import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/files/presentation/cubit/file_cubit.dart';
import 'package:egeon_deck/features/files/presentation/cubit/files_cubit.dart';
import 'package:egeon_deck/features/files/presentation/cubit/files_palette_cubit.dart';
import 'package:egeon_deck/features/files/presentation/cubit/files_session.dart';
import 'package:egeon_deck/features/files/presentation/cubit/files_tree_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_files_repository.dart';
import '../../support/files_fixtures.dart';
import '../../support/inject_fakes.dart';
import '../../support/pump.dart';

import 'package:egeon_deck/features/files/domain/errors/files_error.dart';

FileDocument cart({
  String version = '1',
  String text = cartText,
  String? lockedBy,
}) => FileDocument.fromMap(
  contractFileEvent(version: version, text: text, lockedBy: lockedBy)
    ..remove('topic'),
);

const path = 'src/checkout/cart.ts';

void main() {
  group('EditorLayout', () {
    test('abrir põe a aba no grupo com foco e abre o painel', () {
      final l = const EditorLayout().opening('a.ts').opening('b.ts');
      expect(l.side, isTrue);
      expect(l.groups.single.tabs, ['a.ts', 'b.ts']);
      expect(l.activePath, 'b.ts');
      expect(l.opening('a.ts').groups.single.tabs, ['a.ts', 'b.ts']);
    });

    test('⌘-clique abre no outro grupo, criando a divisão', () {
      final l = const EditorLayout()
          .opening('a.ts')
          .opening('b.ts', beside: true);
      expect(l.split, isTrue);
      expect(l.focused, 1);
      expect(l.groups.last.tabs, ['b.ts']);
      final back = l.opening('c.ts', beside: true);
      expect(back.focused, 0);
      expect(back.groups.first.tabs, ['a.ts', 'c.ts']);
    });

    test(
      'fechar a última aba de um grupo que não é o único tira a divisão',
      () {
        final l = const EditorLayout()
            .opening('a.ts')
            .opening('b.ts', beside: true);
        final closed = l.closing(1, 'b.ts');
        expect(closed.split, isFalse);
        expect(closed.focused, 0);
        final single = const EditorLayout().opening('a.ts').closing(0, 'a.ts');
        expect(single.groups.single.tabs, isEmpty);
        expect(single.activePath, isNull);
      },
    );

    test('fechar a ativa ativa a vizinha', () {
      final l = const EditorLayout()
          .opening('a.ts')
          .opening('b.ts')
          .opening('c.ts')
          .activating(0, 'b.ts');
      expect(l.closing(0, 'b.ts').activePath, 'c.ts');
      expect(l.closing(0, 'a.ts').activePath, 'b.ts');
    });

    test('⌘\\ divide com a aba ativa e, dividido, junta tudo', () {
      final l = const EditorLayout().opening('a.ts').opening('b.ts');
      final split = l.toggledSplit();
      expect(split.groups.map((g) => g.tabs), [
        ['a.ts', 'b.ts'],
        ['b.ts'],
      ]);
      expect(split.toggledSplit().groups.single.tabs, ['a.ts', 'b.ts']);
    });
  });

  group('FilesCubit', () {
    test('o layout muda na hora e vai inteiro ao core', () async {
      final repo = FakeFilesRepository(
        board: FilesBoard.fromMap(contractFilesEvent()..remove('topic')),
      );
      injectFakes(files: repo);
      final cubit = inject<FilesCubit>('7f3c2a');
      await pump();
      cubit.open('README.md', beside: true);
      expect(cubit.layout.focused, 1);
      expect(cubit.layout.groups.last.tabs, [
        'src/checkout/types.ts',
        'preview:docs/frete.md',
        'http://localhost:5173/checkout',
        'README.md',
      ]);
      await pump();
      expect(repo.layouts.single.toMap(), cubit.layout.toMap());
      for (final tab in [...cubit.layout.groups.last.tabs]) {
        cubit.closeTab(1, tab);
      }
      expect(cubit.layout.split, isFalse);
      cubit.toggleSide();
      expect(cubit.layout.side, isFalse);
      await cubit.close();
    });

    test(
      'evento com o layout de antes, já a caminho, não desfaz o clique',
      () async {
        final before = FilesBoard.fromMap(
          contractFilesEvent()..remove('topic'),
        );
        final repo = FakeFilesRepository(board: before);
        injectFakes(files: repo);
        final cubit = inject<FilesCubit>('7f3c2a');
        await pump();
        repo.holdLayout = Completer();
        cubit.open('README.md', beside: true);
        repo.push(before);
        await pump();
        expect(cubit.layout.groups.last.tabs, contains('README.md'));
        cubit.toggleHistory();
        repo.push(before);
        await pump();
        expect(cubit.layout.groups.last.tabs, contains('README.md'));
        expect(cubit.layout.history, !before.layout.history);

        repo.holdLayout!.complete();
        await pump();
        expect(repo.layouts, hasLength(2));
        expect(cubit.layout.toMap(), repo.layouts.last.toMap());

        repo
          ..holdLayout = null
          ..refuseLayout = const FilesRefused('não deu');
        cubit.toggleSplit();
        await pump();
        expect(repo.layouts, hasLength(3));
        expect(
          cubit.layout.toMap(),
          repo.layouts[1].toMap(),
          reason: 'recusado, volta o do core',
        );
        await cubit.close();
      },
    );
  });

  test('files/ só fica assinado com o editor na tela', () async {
    final closed = FilesBoard.fromMap(
      contractFilesEvent()..remove('topic'),
    ).withLayout(const EditorLayout());
    final repo = FakeFilesRepository(board: closed);
    injectFakes(files: repo);
    final cubit = inject<FilesCubit>('7f3c2a');
    await pump();
    expect(repo.boardWatchers, 0, reason: 'painel fechado no canvas');
    expect(cubit.state, isA<FilesHidden>());
    expect(cubit.state.root, closed.root, reason: 'a pasta vem do workspaces');

    cubit.showFull(true);
    await pump();
    expect(repo.boardWatchers, 1, reason: 'modo Arquivos');
    expect(cubit.state.board?.changes, closed.changes);
    cubit.showFull(false);
    await pump();
    expect(repo.boardWatchers, 0);
    expect(cubit.state, isA<FilesHidden>());

    cubit.open('README.md');
    expect(cubit.layout.side, isTrue, reason: 'abre na hora');
    await pump();
    expect(repo.boardWatchers, 1, reason: 'painel ao lado aberto');
    expect(cubit.layout.activePath, 'README.md');
    expect(cubit.state.board?.changes, closed.changes);

    cubit.toggleSide();
    await pump();
    expect(repo.boardWatchers, 0, reason: 'fechou o painel');
    expect(cubit.layout.side, isFalse);
    expect(cubit.layout.activePath, 'README.md', reason: 'as abas ficam');
    await cubit.close();
  });

  test('pasta nova fora do git numa chave só marca tudo dentro', () {
    final board = FilesBoard.fromMap({
      'status': {'src/a.ts': 'M', 'target/': 'A', 'target/x/keep.ts': 'M'},
    });
    expect(board.markOf('src/a.ts'), GitMark.modified);
    expect(board.markOf('src/b.ts'), isNull);
    expect(board.markOf('src'), isNull, reason: 'pasta sem chave');
    expect(board.markOf('target'), GitMark.added, reason: 'a própria pasta');
    expect(board.markOf('target/x'), GitMark.added);
    expect(board.markOf('target/x/y/z.rs'), GitMark.added);
    expect(board.markOf('target/x/keep.ts'), GitMark.modified);
    expect(board.markOf('targets/a'), isNull, reason: 'só pela barra');
  });

  group('FileCubit', () {
    late FakeFilesRepository repo;
    FileCubit open() => inject<FileCubit>((workbenchId: 'w', path: path));

    setUp(() {
      repo = FakeFilesRepository(files: {path: cart()});
      injectFakes(files: repo);
    });

    test(
      'o evento da própria gravação chega antes da resposta: sem conflito',
      () async {
        repo.echoWrites = true;
        final cubit = open();
        await pump();
        final seen = <FileState>[];
        final listening = cubit.stream.listen(seen.add);
        cubit.edit('a');
        repo.beforeReply = () async => cubit.edit('ab');
        await cubit.save();
        await pump();
        expect(seen.whereType<FileConflicted>(), isEmpty);
        expect(cubit.state, isA<FileDirty>());
        expect(cubit.state.text, 'ab');
        expect(cubit.state.document?.version, '100');

        repo.beforeReply = null;
        await cubit.save();
        await pump();
        expect(seen.whereType<FileConflicted>(), isEmpty);
        expect(cubit.state, isA<FileClean>());
        expect(repo.writes.last.version, '100', reason: 'grava sobre a nova');
        await listening.cancel();
        await cubit.close();
      },
    );

    test('gravação que falha mantém o que se digitou durante ela (e o Manter o '
        'meu grava esse texto)', () async {
      final cubit = open();
      await pump();
      cubit.edit('a');
      repo
        ..conflictNext = true
        ..beforeReply = () async => cubit.edit('ab');
      await cubit.save();
      expect(cubit.state, isA<FileConflicted>());
      expect(cubit.state.text, 'ab');
      cubit.keepMine();
      repo.beforeReply = null;
      await cubit.save();
      expect(repo.writes.last.text, 'ab');

      cubit.edit('abc');
      repo
        ..refuseNext = const FilesRefused('disco cheio')
        ..beforeReply = () async => cubit.edit('abcd');
      final failures = <FilesError>[];
      final listening = cubit.failures.listen(failures.add);
      await cubit.save();
      await pump();
      expect(cubit.state, isA<FileDirty>());
      expect(cubit.state.text, 'abcd');
      expect(failures.single, isA<FilesRefused>());
      await listening.cancel();
      await cubit.close();
    });

    test('⌘S durante a gravação grava depois, sobre a versão nova', () async {
      final cubit = open();
      await pump();
      cubit.edit('a');
      Future<void>? second;
      repo.beforeReply = () async {
        repo.beforeReply = null;
        cubit.edit('ab');
        second = cubit.save();
      };
      await cubit.save();
      await second;
      expect(repo.writes.map((w) => w.text), ['a', 'ab']);
      expect(repo.writes.last.version, '100', reason: 'a que a 1ª devolveu');
      expect(cubit.state, isA<FileClean>());
      expect(cubit.state.text, 'ab');
      await cubit.close();
    });

    test(
      'o mesmo arquivo nos dois grupos: um segue o que o outro digita',
      () async {
        repo.echoWrites = true;
        final left = open();
        final right = open();
        await pump();
        left.edit('da esquerda');
        expect(right.state, isA<FileDirty>());
        expect(right.state.text, 'da esquerda');
        right.edit('da esquerda e da direita');
        expect(left.state.text, 'da esquerda e da direita');

        final seen = <FileState>[];
        final listening = right.stream.listen(seen.add);
        repo.beforeReply = () async => left.edit('mais');
        await left.save();
        await pump();
        expect(seen.whereType<FileConflicted>(), isEmpty);
        expect(right.state, isA<FileDirty>());
        expect(right.state.text, 'mais');
        repo.beforeReply = null;
        await right.save();
        await pump();
        expect(left.state, isA<FileClean>());
        expect(left.state.text, 'mais');
        expect(seen.whereType<FileConflicted>(), isEmpty);
        await listening.cancel();
        await left.close();
        await right.close();
      },
    );

    test('mudou no disco sem edição local: recarrega sozinho', () async {
      final cubit = open();
      await pump();
      expect(cubit.state, isA<FileClean>());
      repo.pushFile(cart(version: '2', text: 'novo'));
      await pump();
      expect(cubit.state, isA<FileClean>());
      expect(cubit.state.text, 'novo');
      await cubit.close();
    });

    test('com edição local: conflito; Recarregar descarta o meu', () async {
      final cubit = open();
      await pump();
      cubit.edit('meu');
      expect(cubit.state, isA<FileDirty>());
      expect(cubit.state.unsaved, isTrue);
      repo.pushFile(cart(version: '2', text: 'deles'));
      await pump();
      expect(cubit.state, isA<FileConflicted>());
      expect(cubit.state.text, 'meu');
      cubit.reload();
      expect(cubit.state, isA<FileClean>());
      expect(cubit.state.text, 'deles');
      expect(inject<FilesSession>().buffer('w', path), isNull);
      await cubit.close();
    });

    test('Manter o meu grava por cima da versão nova no próximo ⌘S', () async {
      final cubit = open();
      await pump();
      cubit.edit('meu');
      repo.pushFile(cart(version: '2', text: 'deles'));
      await pump();
      cubit.keepMine();
      expect(cubit.state, isA<FileDirty>());
      await cubit.save();
      expect(repo.writes.single.version, '2');
      expect(repo.writes.single.text, 'meu');
      expect(cubit.state, isA<FileClean>());
      await cubit.close();
    });

    test(
      '⌘S grava com a versão da tela; conflito ao gravar vira a faixa',
      () async {
        final cubit = open();
        await pump();
        cubit.edit('meu');
        repo.conflictNext = true;
        await cubit.save();
        expect(repo.writes.single.version, '1');
        expect(cubit.state, isA<FileConflicted>());
        await cubit.close();
      },
    );

    test('o buffer não salvo sobrevive ao cubit (a troca de modo)', () async {
      final first = open();
      await pump();
      first.edit('rascunho');
      await first.close();
      final second = open();
      await pump();
      expect(second.state, isA<FileDirty>());
      expect(second.state.text, 'rascunho');
      expect(inject<FilesSession>().dirty('w'), {path});
      await second.close();
    });

    test('voltar ao texto do disco limpa o ponto', () async {
      final cubit = open();
      await pump();
      cubit.edit('x');
      cubit.edit(cartText);
      expect(cubit.state, isA<FileClean>());
      await cubit.close();
    });

    test('travado por um agente no meio do turno: não aceita edição', () async {
      repo.files[path] = cart(lockedBy: 'claude');
      final cubit = open();
      await pump();
      expect(cubit.state.locked, isTrue);
      cubit.edit('x');
      expect(cubit.state, isA<FileClean>());
      await cubit.close();
    });

    test('apagado no disco vira FileMissing', () async {
      repo.files[path] = FileDocument.fromMap({'path': path, 'exists': false});
      final cubit = open();
      await pump();
      expect(cubit.state, isA<FileMissing>());
      await cubit.close();
    });
  });

  group('FilesTreeCubit', () {
    test('lê a raiz, abre pastas e revela um arquivo', () async {
      final repo = FakeFilesRepository(
        dirs: {
          '': const [
            FileEntry(name: 'src', dir: true),
            FileEntry(name: 'README.md', dir: false),
          ],
          'src': const [FileEntry(name: 'checkout', dir: true)],
          'src/checkout': const [FileEntry(name: 'cart.ts', dir: false)],
        },
      );
      injectFakes(files: repo);
      final cubit = inject<FilesTreeCubit>('w');
      await pump();
      expect((cubit.state as FilesTreeShown).rows().map((r) => r.path), [
        'src',
        'README.md',
      ]);
      await cubit.reveal(path);
      final rows = (cubit.state as FilesTreeShown).rows();
      expect(rows.map((r) => (r.path, r.depth)), [
        ('src', 0),
        ('src/checkout', 1),
        (path, 2),
        ('README.md', 0),
      ]);
      await cubit.toggle('src');
      expect((cubit.state as FilesTreeShown).rows().length, 2);
      await cubit.close();
    });
  });

  group('FilesPaletteCubit', () {
    test('arquivos pelo nome, # símbolos do ativo e > comandos', () async {
      final repo = FakeFilesRepository(
        found: const [
          FoundFile(path: path, hits: [13, 14, 15]),
        ],
        symbolList: const [
          FileSymbol(name: 'subtotal', kind: SymbolKind.function, line: 4),
          FileSymbol(name: 'shipping', kind: SymbolKind.function, line: 14),
        ],
      );
      injectFakes(files: repo);
      final cubit = inject<FilesPaletteCubit>((
        workbenchId: 'w',
        activePath: path,
      ));
      await cubit.search('car');
      expect((cubit.state as PaletteFiles).items.single.path, path);
      await cubit.search('#ship');
      expect((cubit.state as PaletteSymbols).symbols.single.line, 14);
      await cubit.search('>divid');
      expect((cubit.state as PaletteCommands).commands, [PaletteCommand.split]);

      // A prévia web só existe onde há página nativa (o macOS).
      Future<List<PaletteCommand>> previews(TargetPlatform platform) async {
        debugDefaultTargetPlatformOverride = platform;
        await cubit.search('>prévia');
        debugDefaultTargetPlatformOverride = null;
        return (cubit.state as PaletteCommands).commands;
      }

      expect(await previews(TargetPlatform.macOS), [
        PaletteCommand.preview,
        PaletteCommand.web,
      ]);
      expect(await previews(TargetPlatform.linux), [PaletteCommand.preview]);
      await cubit.close();
    });
  });
}

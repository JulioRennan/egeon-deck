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
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_files_repository.dart';
import '../../support/files_fixtures.dart';
import '../../support/inject_fakes.dart';
import '../../support/pump.dart';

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
        'README.md',
      ]);
      await pump();
      expect(repo.layouts.single.toMap(), cubit.layout.toMap());
      cubit.closeTab(1, 'src/checkout/types.ts');
      cubit.closeTab(1, 'README.md');
      expect(cubit.layout.split, isFalse);
      cubit.toggleSide();
      expect(cubit.layout.side, isFalse);
      await cubit.close();
    });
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
      await cubit.close();
    });
  });
}

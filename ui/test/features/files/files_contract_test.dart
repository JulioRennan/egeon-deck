import 'package:egeon_deck/commons/utils/code_highlights.dart';
import 'package:egeon_deck/features/files/domain/entities/editor_layout.dart';
import 'package:egeon_deck/features/files/domain/entities/file_document.dart';
import 'package:egeon_deck/core/domain/entities/message_quote.dart';
import 'package:egeon_deck/core/domain/repository/preview_reviews.dart';
import 'package:egeon_deck/features/preview/domain/errors/preview_error.dart';
import 'package:egeon_deck/features/preview/domain/repository/socket_preview_repository.dart';
import 'package:egeon_deck/features/preview/domain/usecase/review_preview.dart';
import 'package:egeon_deck/features/files/domain/entities/file_queries.dart';
import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/files/domain/errors/files_error.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/core/adapters/organization_feed.dart';
import 'package:egeon_deck/features/files/presentation/cubit/files_cubit.dart';
import 'package:egeon_deck/features/files/domain/repository/socket_files_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/files_fixtures.dart';
import '../../support/inject_fakes.dart';
import '../../support/protocol_fixtures.dart';
import '../../support/pump.dart';
import '../../support/socket_fixture_harness.dart';

/// O contrato dos arquivos (decisão 94, docs/migracao/contrato-arquivos.md):
/// os dois tópicos e os comandos `files_*`/`file_*`, como a UI os lê e
/// escreve.
void main() {
  late SocketHarness harness;
  late SocketFilesRepository repository;
  late SocketPreviewRepository preview;

  setUp(() async {
    harness = await SocketHarness.start();
    repository = SocketFilesRepository(
      harness.client,
      OrganizationFeed(harness.client),
      home: '/Users/x',
    );
    preview = SocketPreviewRepository(harness.client);
  });
  tearDown(() => harness.dispose());

  test('assina files/<bancada> e lê o quadro do exemplo', () async {
    final first = repository.watchBoard('7f3c2a').first;
    await pump();
    expect(harness.connection.sent.single['topic'], 'files/7f3c2a');
    harness.connection.say(contractFilesEvent());
    final board = await first;

    expect(board.root, '/Users/x/loja/deck');
    expect(board.branch, 'deck-frete');
    expect(board.status['src/checkout/cart.ts'], GitMark.modified);
    expect(board.status['src/checkout/cart.test.ts'], GitMark.added);
    expect(board.status['src/old.ts'], GitMark.deleted);
    expect(board.changes.map((c) => c.node), ['claude', 'codex']);
    final cart = board.changes.first.files.first;
    expect(
      (cart.path, cart.added, cart.removed),
      ('src/checkout/cart.ts', 3, 1),
    );
    expect(cart.at, DateTime.utc(2026, 12, 14, 14, 2, 11));
    expect(board.changeCount, 4);
    expect(
      board.markOf('src/frete/calc.ts'),
      GitMark.added,
      reason: 'dentro de pasta nova, a letra é a da pasta',
    );
    expect(board.readOnly.single.node, 'revisor');
    expect(board.readOnly.single.files.first, 'src/checkout/types.ts');
    expect(board.touched['src/checkout/cart.ts'], ['claude', 'revisor']);
    expect(board.touchedBy('README.md', 'codex'), isTrue);
    expect(board.changeOf('README.md')?.node, 'codex');

    final layout = board.layout;
    expect(layout.side, isTrue);
    expect(layout.sideWidth, 940);
    expect(layout.split, isTrue);
    expect(layout.activePath, 'src/checkout/cart.ts');
    // As três espécies de aba (decisão 98): arquivo, prévia e endereço.
    expect(layout.groups.last.tabs, [
      'src/checkout/types.ts',
      'preview:docs/frete.md',
      'http://localhost:5173/checkout',
    ]);
    expect(
      [for (final t in layout.groups.last.tabs) EditorTab.of(t)],
      [isA<FileTab>(), isA<PreviewTab>(), isA<WebTab>()],
    );
    expect(EditorTab.of(layout.groups.last.tabs[1]).filePath, 'docs/frete.md');
    expect(
      EditorTab.of(layout.groups.last.tabs[2]).title,
      'localhost:5173/checkout',
    );
  });

  test('fora do git: status vazio e branch nula; sem editor, o padrão', () {
    final board = FilesBoard.fromMap({
      'root': '/x',
      'branch': null,
      'status': <String, Object?>{},
      'changes': <Object?>[],
      'read_only': <Object?>[],
      'touched': <String, Object?>{},
      'layout': {
        'side': false,
        'side_width': 760,
        'focused': 0,
        'history': false,
        'groups': [
          {'tabs': <String>[], 'active': null},
        ],
      },
    });
    expect(board.branch, isNull);
    expect(board.status, isEmpty);
    expect(board.layout.toMap(), const EditorLayout().toMap());
  });

  test('o quadro e o arquivo vão e voltam pelo toMap sem perder nada', () {
    final board = FilesBoard.fromMap(contractFilesEvent()..remove('topic'));
    expect(FilesBoard.fromMap(board.toMap()).toMap(), board.toMap());
    final file = FileDocument.fromMap(contractFileEvent()..remove('topic'));
    expect(FileDocument.fromMap(file.toMap()).toMap(), file.toMap());
  });

  test('files/<bancada>.agents: os agentes da bancada, na ordem do canvas', () {
    final events = loadProtocolFixture('events');
    final board = FilesBoard.fromMap(events['files']!);
    expect(board.agents, ['claude', 'codex', 'revisor']);
    expect(FilesBoard.fromMap(board.toMap()).agents, board.agents);
    expect(FilesBoard.fromMap(events['files_fora_do_git']!).agents, isEmpty);
  });

  test('assina file/<bancada>/<caminho> com o caminho num segmento', () async {
    final first = repository
        .watchDocument('7f3c2a', 'src/checkout/cart.ts')
        .first;
    await pump();
    expect(
      harness.connection.sent.single['topic'],
      'file/7f3c2a/src%2Fcheckout%2Fcart.ts',
    );
    harness.connection.say(contractFileEvent());
    final file = await first;

    expect(file.path, 'src/checkout/cart.ts');
    expect(file.text, startsWith("import { Money }"));
    expect(file.version, '1797297477123-812');
    expect(file.language, 'typescript');
    expect(file.lines.map((l) => (l.from, l.to, l.node)), [
      (11, 12, 'claude'),
      (14, 16, 'claude'),
      (19, 20, 'revisor'),
    ]);
    expect(file.authorOf(15), 'claude');
    expect(file.authorOf(13), isNull);
    expect(file.authorOf(20), 'revisor');
    expect(file.last?.node, 'claude');
    expect(file.last?.kind, TouchKind.edit);
    expect(file.lockedBy, isNull);
    final [edit, read, commit] = file.history;
    expect(edit, isA<FileEdit>());
    expect((edit as FileEdit).from, 11);
    expect(edit.message, 'r|u9');
    expect((read as FileRead).node, 'revisor');
    expect((commit as FileCommit).sha, 'a41f9c2');
    expect(commit.mine, isTrue);
    expect(commit.subject, 'carrinho: subtotal em Money');
  });

  test('arquivo apagado, binário e grande demais vêm sem texto', () {
    final gone = FileDocument.fromMap({'path': 'a.ts', 'exists': false});
    expect((gone.exists, gone.text), (false, null));
    expect(
      FileDocument.fromMap({'path': 'a.png', 'binary': true}).binary,
      isTrue,
    );
    expect(
      FileDocument.fromMap({'path': 'a.log', 'too_large': true}).tooLarge,
      isTrue,
    );
  });

  test('files_list, files_find e files_search', () async {
    late List<FileEntry> entries;
    expect(
      await harness.sent(
        () async => entries = await repository.list('7f3c2a', 'src'),
        reply: {
          'entries': [
            {'name': 'checkout', 'dir': true},
            {'name': 'main.ts', 'dir': false},
          ],
        },
      ),
      {'cmd': 'files_list', 'workbench': '7f3c2a', 'dir': 'src'},
    );
    expect(entries.map((e) => (e.name, e.dir)), [
      ('checkout', true),
      ('main.ts', false),
    ]);

    late List<FoundFile> found;
    expect(
      await harness.sent(
        () async => found = await repository.find('7f3c2a', 'cart'),
        reply: {
          'items': [
            {
              'path': 'src/checkout/cart.ts',
              'hits': [13, 14, 15, 16],
            },
          ],
        },
      ),
      {'cmd': 'files_find', 'workbench': '7f3c2a', 'query': 'cart'},
    );
    expect(found.single.hits, [13, 14, 15, 16]);

    late SearchResults results;
    expect(
      await harness.sent(
        () async => results = await repository.search(
          '7f3c2a',
          'FREE_',
          caseSensitive: true,
        ),
        reply: {
          'matches': [
            {
              'path': 'src/checkout/cart.ts',
              'line': 12,
              'column': 14,
              'text': 'export const FREE_SHIPPING = Money.of(299);',
            },
          ],
          'truncated': false,
        },
      ),
      {
        'cmd': 'files_search',
        'workbench': '7f3c2a',
        'query': 'FREE_',
        'case_sensitive': true,
      },
    );
    expect(results.matches.single.line, 12);
    expect(results.truncated, isFalse);
  });

  test(
    'file_write manda a versão e devolve a nova; force só quando pedido',
    () async {
      late String version;
      expect(
        await harness.sent(
          () async => version = await repository.write(
            '7f3c2a',
            'src/checkout/cart.ts',
            text: 'x',
            version: '1-1',
          ),
          reply: {'version': '2-1'},
        ),
        {
          'cmd': 'file_write',
          'workbench': '7f3c2a',
          'path': 'src/checkout/cart.ts',
          'text': 'x',
          'version': '1-1',
        },
      );
      expect(version, '2-1');
      expect(
        (await harness.sent(
          () => repository.write(
            '7f3c2a',
            'a',
            text: '',
            version: '1',
            force: true,
          ),
          reply: {'version': '3'},
        ))['force'],
        isTrue,
      );
    },
  );

  test('conflict: true vira FilesConflict; o resto, FilesRefused', () async {
    Future<Object?> attempt(String error, {bool conflict = false}) async {
      try {
        await harness.sent(
          () => repository.write('7f3c2a', 'a', text: '', version: '1'),
          ok: false,
          reply: {'error': error, if (conflict) 'conflict': true},
        );
      } on FilesError catch (e) {
        return e;
      }
      return null;
    }

    const changed = 'o arquivo mudou no disco desde que você abriu';
    final conflict = await attempt(changed, conflict: true);
    expect(conflict, isA<FilesConflict>());
    expect('$conflict', changed);
    expect(
      await attempt(changed),
      isA<FilesRefused>(),
      reason: 'é o campo conflict que decide, não o texto',
    );
    final other = await attempt('o arquivo está fora da pasta da bancada');
    expect(other, isA<FilesRefused>());
    expect('$other', 'o arquivo está fora da pasta da bancada');
  });

  test('files/<bancada>.webProfile: o perfil logado da prévia; sem ele, '
      'nulo', () {
    const id = '0A9E8F21-4C3B-4D6E-9F10-2B7C5D8E1A34';
    final board = FilesBoard.fromMap({
      'root': '/r',
      'web_profile': {'name': 'pessoal', 'id': id},
    });
    expect((board.webProfile?.name, board.webProfile?.id), ('pessoal', id));
    expect(
      FilesBoard.fromMap(board.toMap()).webProfile?.id,
      id,
      reason: 'ida e volta',
    );
    expect(
      board.withLayout(const EditorLayout()).webProfile?.id,
      id,
      reason: 'o layout novo não perde o perfil',
    );
    expect(FilesBoard.fromMap(const {'root': '/r'}).webProfile, isNull);
  });

  test('file_symbols e files_layout', () async {
    late List<FileSymbol> symbols;
    expect(
      await harness.sent(
        () async => symbols = await repository.symbols('7f3c2a', 'a.ts'),
        reply: {
          'symbols': [
            {'name': 'subtotal', 'kind': 'function', 'line': 4},
            {'name': 'Cart', 'kind': 'class', 'line': 20},
            {'name': 'FREE_SHIPPING', 'kind': 'const', 'line': 12},
          ],
        },
      ),
      {'cmd': 'file_symbols', 'workbench': '7f3c2a', 'path': 'a.ts'},
    );
    expect(symbols.map((s) => s.kindWire), ['function', 'class', 'const']);

    final layout = const EditorLayout().opening('a.ts');
    expect(await harness.sent(() => repository.setLayout('7f3c2a', layout)), {
      'cmd': 'files_layout',
      'workbench': '7f3c2a',
      'layout': {
        'side': true,
        'side_width': 760.0,
        'focused': 0,
        'history': false,
        'groups': [
          {
            'tabs': ['a.ts'],
            'active': 'a.ts',
          },
        ],
        'pane': 'editor',
        'preview_width': 560.0,
        'preview': {'tabs': <String>[], 'active': null},
      },
    });
  });

  test('as cores do tópico e o file_syntax (decisão 96)', () async {
    final colored = FileDocument.fromMap({
      'path': 'a.ts',
      'text': 'import x',
      'syntax': {
        'spans': [1, 0, 6, 1, 1, 9, 5, 7, 1, 18, 2, 1, 1, 26, 15, 2],
      },
    });
    expect(colored.syntax, [1, 0, 6, 1, 1, 9, 5, 7, 1, 18, 2, 1, 1, 26, 15, 2]);
    expect(FileDocument.fromMap(colored.toMap()).syntax, colored.syntax);
    final plain = FileDocument.fromMap({
      'path': 'a',
      'text': '',
      'syntax': null,
    });
    expect(plain.syntax, isNull);
    expect(FileDocument.fromMap({'path': 'a', 'text': ''}).syntax, isNull);

    late FileSyntax reply;
    expect(
      await harness.sent(
        () async => reply = await repository.syntax(
          '7f3c2a',
          'src/checkout/cart.ts',
          text: 'import …',
          rev: 17,
        ),
        reply: {
          'rev': 17,
          'spans': [1, 0, 6, 1],
        },
      ),
      {
        'cmd': 'file_syntax',
        'workbench': '7f3c2a',
        'path': 'src/checkout/cart.ts',
        'text': 'import …',
        'rev': 17,
      },
    );
    expect(reply.rev, 17);
    expect(reply.spans, [1, 0, 6, 1]);

    await harness.sent(
      () async =>
          reply = await repository.syntax('7f3c2a', 'a.txt', text: '', rev: 2),
      reply: {'rev': 2, 'spans': null},
    );
    expect((reply.rev, reply.spans), (2, null));

    Object? error;
    try {
      await harness.sent(
        () => repository.syntax('7f3c2a', '../fora', text: '', rev: 3),
        ok: false,
        reply: {'error': 'fora da pasta da bancada'},
      );
    } on FilesError catch (e) {
      error = e;
    }
    expect(error, isA<FilesRefused>());
  });

  test(
    'file_syntax incremental, resync e file_syntax_close (desempenho)',
    () async {
      late FileSyntax reply;
      expect(
        await harness.sent(
          () async => reply = await repository.syntax(
            '7f3c2a',
            'src/checkout/cart.ts',
            rev: 18,
            base: 17,
            edits: const [
              (
                fromLine: 3,
                fromColumn: 13,
                toLine: 3,
                toColumn: 22,
                text: 'LIMITE',
              ),
            ],
          ),
          reply: {
            'rev': 18,
            'from': 3,
            'to': 3,
            'spans': [3, 0, 6, 1, 3, 7, 5, 1, 3, 13, 6, 5],
          },
        ),
        {
          'cmd': 'file_syntax',
          'workbench': '7f3c2a',
          'path': 'src/checkout/cart.ts',
          'base': 17,
          'rev': 18,
          'edits': [
            {
              'from': [3, 13],
              'to': [3, 22],
              'text': 'LIMITE',
            },
          ],
        },
      );
      expect((reply.rev, reply.from, reply.to), (18, 3, 3));
      expect(reply.spans, hasLength(12));

      Object? error;
      try {
        await harness.sent(
          () => repository.syntax('7f3c2a', 'a.ts', rev: 19, base: 4),
          ok: false,
          reply: {'resync': true},
        );
      } on FilesError catch (e) {
        error = e;
      }
      expect(error, isA<FilesResync>());

      expect(
        await harness.sent(() => repository.closeSyntax('7f3c2a', 'a.ts')),
        {'cmd': 'file_syntax_close', 'workbench': '7f3c2a', 'path': 'a.ts'},
      );
    },
  );

  group('as fixtures do core', () {
    final events = loadProtocolFixture('events');
    final replies = loadProtocolFixture('replies');
    final commands = loadProtocolFixture('commands');

    /// A resposta da fixture sem o envelope (`re`/`ok`), que o harness põe.
    Map<String, Object?> body(String name) => {...replies[name]!}
      ..remove('re')
      ..remove('ok');

    test('files e files_fora_do_git', () async {
      final first = repository.watchBoard('7f3c2a').first;
      await pump();
      expect(
        withoutId(harness.connection.sent.single),
        withoutId(commands['subscribe_files']!),
      );
      harness.connection.say(events['files']!);
      final board = await first;
      expect(board.branch, 'deck-frete');
      expect(board.changeCount, 4);
      expect(board.layout.sideWidth, 940);
      expect(board.layout.split, isTrue);
      expect(
        (board.webProfile?.name, board.webProfile?.id),
        ('pessoal', '6F1C2A9E-3B7D-4E21-9C58-0A4B7D2E91F3'),
        reason: 'o perfil logado da prévia (decisão 99)',
      );

      final outside = FilesBoard.fromMap(events['files_fora_do_git']!);
      expect(outside.branch, isNull);
      expect(outside.status, isEmpty);
      expect(outside.layout.toMap(), const EditorLayout().toMap());
      expect(outside.webProfile?.id, board.webProfile?.id);
    });

    test('a janela de prévia no layout (decisão 101): pane e preview no '
        'files e de volta no files_layout', () async {
      final layout = FilesBoard.fromMap(events['files']!).layout;
      expect(layout.pane, SidePane.preview);
      expect(layout.showsPreview, isTrue);
      expect(layout.preview.tabs, [
        'preview:docs/plano.md',
        'http://localhost:4173/',
      ]);
      expect(layout.preview.active, 'preview:docs/plano.md');
      expect(layout.openerOf('preview:docs/plano.md'), 'revisor');
      expect(layout.openerOf('http://localhost:4173/'), 'claude');
      expect(
        layout.groups[1].active,
        'preview:docs/frete.md',
        reason: 'o editor fica como estava',
      );

      final sent = await harness.sent(
        () => repository.setLayout('7f3c2a', layout),
      );
      expect(withoutId(sent), withoutId(commands['files_layout']!));

      final missing = EditorLayout.fromMap(const {'side': true});
      expect(missing.pane, SidePane.editor);
      expect(missing.preview.tabs, isEmpty);
    });

    test('file, file_apagado, file_binario e file_travado', () async {
      final first = repository
          .watchDocument('7f3c2a', 'src/checkout/cart.ts')
          .first;
      await pump();
      expect(
        withoutId(harness.connection.sent.single),
        withoutId(commands['subscribe_file']!),
      );
      harness.connection.say(events['file']!);
      final file = await first;
      expect(file.version, '1797297477123-812');
      expect(file.authorOf(15), 'claude');
      expect(file.history.map((e) => e.runtimeType), [
        FileEdit,
        FileRead,
        FileCommit,
      ]);

      final gone = FileDocument.fromMap(events['file_apagado']!);
      expect((gone.exists, gone.text), (false, null));
      expect(FileDocument.fromMap(events['file_binario']!).binary, isTrue);
      final locked = FileDocument.fromMap(events['file_travado']!);
      expect(locked.lockedBy, 'claude');
      expect(locked.authorOf(1), 'claude');
    });

    test('files_list, files_find, files_search e file_symbols', () async {
      late List<FileEntry> entries;
      await harness.sent(
        () async => entries = await repository.list('7f3c2a', 'src/checkout'),
        reply: body('files_list'),
      );
      expect(entries.first.dir, isTrue);
      expect(entries.map((e) => e.name), contains('cart.ts'));

      late List<FoundFile> found;
      await harness.sent(
        () async => found = await repository.find('7f3c2a', 'cart'),
        reply: body('files_find'),
      );
      expect(found.first.hits, [13, 14, 15, 16]);

      late SearchResults results;
      expect(
        await harness.sent(
          () async => results = await repository.search(
            '7f3c2a',
            'subtotal',
            caseSensitive: true,
            limit: 500,
          ),
          reply: body('files_search'),
        ),
        withoutId(commands['files_search']!),
      );
      expect(results.matches.first.line, 14);

      late List<FileSymbol> symbols;
      await harness.sent(
        () async => symbols = await repository.symbols('7f3c2a', 'a.ts'),
        reply: body('file_symbols'),
      );
      expect(symbols.map((s) => s.kind), [
        SymbolKind.class_,
        SymbolKind.method,
        SymbolKind.type,
        SymbolKind.function,
        SymbolKind.const_,
      ]);
    });

    test('file_write (com force) e o conflito', () async {
      final force = commands['file_write_force']!;
      late String version;
      expect(
        await harness.sent(
          () async => version = await repository.write(
            '7f3c2a',
            force['path']! as String,
            text: force['text']! as String,
            version: force['version']! as String,
            force: true,
          ),
          reply: body('file_write'),
        ),
        withoutId(force),
      );
      expect(version, '1797297490001-838');

      Object? error;
      try {
        await harness.sent(
          () => repository.write('7f3c2a', 'a', text: '', version: '1'),
          ok: false,
          reply: body('file_erro_conflito'),
        );
      } on FilesError catch (e) {
        error = e;
      }
      expect(error, isA<FilesConflict>());
      for (final name in [
        'file_erro_binario',
        'file_erro_fora',
        'file_erro_grande',
        'file_erro_nao_existe',
      ]) {
        Object? refused;
        try {
          await harness.sent(
            () => repository.write('7f3c2a', 'a', text: '', version: '1'),
            ok: false,
            reply: body(name),
          );
        } on FilesError catch (e) {
          refused = e;
        }
        expect(refused, isA<FilesRefused>(), reason: name);
        expect('$refused', replies[name]!['error'], reason: name);
      }
    });

    test('file_serve, file_serve_fora e file_serve_nao_existe', () async {
      final serve = commands['file_serve']!;
      late String url;
      expect(
        await harness.sent(
          () async =>
              url = await preview.serveFile('7f3c2a', serve['path']! as String),
          reply: body('file_serve'),
        ),
        withoutId(serve),
      );
      expect(url, replies['file_serve']!['url']);
      for (final name in ['file_serve_fora', 'file_serve_nao_existe']) {
        Object? refused;
        try {
          await harness.sent(
            () => preview.serveFile('7f3c2a', 'x.html'),
            ok: false,
            reply: body(name),
          );
        } on PreviewError catch (e) {
          refused = e;
        }
        expect(refused, isA<PreviewRefused>(), reason: name);
        expect('$refused', replies[name]!['error'], reason: name);
      }
    });

    test(
      'file_write, files_list, files_find e file_symbols como gravados',
      () async {
        final write = commands['file_write']!;
        expect(
          await harness.sent(
            () => repository.write(
              '7f3c2a',
              write['path']! as String,
              text: write['text']! as String,
              version: write['version']! as String,
            ),
            reply: body('file_write'),
          ),
          withoutId(write),
        );
        expect(
          await harness.sent(
            () => repository.list('7f3c2a', 'src/checkout'),
            reply: body('files_list'),
          ),
          withoutId(commands['files_list']!),
        );
        expect(
          await harness.sent(
            () => repository.find('7f3c2a', 'cart', limit: 50),
            reply: body('files_find'),
          ),
          withoutId(commands['files_find']!),
        );
        expect(
          await harness.sent(
            () => repository.symbols('7f3c2a', 'src/checkout/cart.ts'),
            reply: body('file_symbols'),
          ),
          withoutId(commands['file_symbols']!),
        );
      },
    );

    test(
      'file_syntax e o tópico com cores, como gravados (decisão 96)',
      skip: commands.containsKey('file_syntax')
          ? false
          : 'o core ainda não gravou as fixtures do file_syntax',
      () async {
        final command = commands['file_syntax']!;
        late FileSyntax reply;
        expect(
          await harness.sent(
            () async => reply = await repository.syntax(
              '7f3c2a',
              command['path']! as String,
              text: command['text']! as String,
              rev: (command['rev']! as num).toInt(),
            ),
            reply: body('file_syntax'),
          ),
          withoutId(command),
        );
        expect(reply.rev, command['rev']);
        expect(reply.spans, isNotEmpty);
        expect(reply.spans!.length % 4, 0);

        final file = FileDocument.fromMap(events['file']!);
        expect(file.syntax, isNotEmpty);
        final colors = CodeHighlights.fromSpans(file.syntax!, file.text!);
        expect(
          [for (var i = 0; i < colors.lines.length; i++) ...colors.runs(i)],
          hasLength(file.syntax!.length ~/ 4),
          reason: 'todo trecho cai numa linha do texto e num tipo da tabela',
        );
      },
    );

    test(
      'file_syntax incremental, resync e close como gravados (desempenho)',
      () async {
        final command = commands['file_syntax_edits']!;
        final edits = [
          for (final e in command['edits']! as List<Object?>)
            switch (e) {
              {
                'from': [final int fl, final int fc],
                'to': [final int tl, final int tc],
                'text': final String text,
              } =>
                (
                  fromLine: fl,
                  fromColumn: fc,
                  toLine: tl,
                  toColumn: tc,
                  text: text,
                ),
              _ => throw StateError('troca fora do contrato: $e'),
            },
        ];
        late FileSyntax reply;
        expect(
          await harness.sent(
            () async => reply = await repository.syntax(
              '7f3c2a',
              command['path']! as String,
              rev: (command['rev']! as num).toInt(),
              base: (command['base']! as num).toInt(),
              edits: edits,
            ),
            reply: body('file_syntax_edits'),
          ),
          withoutId(command),
        );
        expect(reply.from, isNotNull);
        expect(reply.to, greaterThanOrEqualTo(reply.from!));

        Object? error;
        try {
          await harness.sent(
            () => repository.syntax('7f3c2a', 'a.ts', rev: 2, base: 1),
            ok: false,
            reply: body('file_syntax_resync'),
          );
        } on FilesError catch (e) {
          error = e;
        }
        expect(error, isA<FilesResync>());

        final close = commands['file_syntax_close']!;
        expect(
          await harness.sent(
            () => repository.closeSyntax('7f3c2a', close['path']! as String),
            reply: body('file_syntax_close'),
          ),
          withoutId(close),
        );
      },
    );

    test('o editor da bancada no workspaces, como gravado', () async {
      final saved = (events['workspaces']!['workbenches']! as List<Object?>)
          .cast<Map<String, Object?>>()
          .firstWhere((b) => b['editor'] != null);
      final id = saved['id']! as String;
      final other = (events['workspaces']!['workbenches']! as List<Object?>)
          .cast<Map<String, Object?>>()
          .firstWhere((b) => b['editor'] == null);
      final editors = <BenchEditor>[];
      final defaults = <BenchEditor>[];
      final watching = repository.watchEditor(id).listen(editors.add);
      final watchingOther = repository
          .watchEditor(other['id']! as String)
          .listen(defaults.add);
      await pump();
      expect(harness.connection.sent.last['topic'], 'workspaces');
      harness.connection.say(events['workspaces']!);
      await pump();
      final editor = editors.single;
      expect(
        editor.layout.toMap(),
        EditorLayout.fromMap(saved['editor']! as Map<String, Object?>).toMap(),
      );
      expect(editor.layout.side, isTrue);
      expect(editor.layout.sideWidth, 940);
      expect(editor.layout.groups, hasLength(2));
      expect(
        editor.root,
        '/Users/x/Documents/agro/deck',
        reason: 'o ~ expandido',
      );
      expect(
        defaults.single.layout.toMap(),
        const EditorLayout().toMap(),
        reason: 'ausente, o padrão',
      );

      // A mesma organização de novo, sem o layout mudar: nada a reler.
      harness.connection.say(events['workspaces']!);
      await pump();
      expect(editors, hasLength(1));
      await watching.cancel();
      await watchingOther.cancel();
    });

    test('painel deixado aberto reabre sozinho ao abrir a bancada', () async {
      final saved = (events['workspaces']!['workbenches']! as List<Object?>)
          .cast<Map<String, Object?>>()
          .firstWhere((b) => b['editor'] != null);
      injectFakes(files: repository);
      addTearDown(Injector.reset);
      final cubit = inject<FilesCubit>(saved['id']! as String);
      await pump();
      expect(
        harness.connection.sent.map((m) => m['topic']),
        isNot(contains(startsWith('files/'))),
        reason: 'antes do workspaces, nada assinado',
      );
      harness.connection.say(events['workspaces']!);
      await pump();
      expect(
        harness.connection.sent.map((m) => m['topic']),
        contains('files/${saved['id']}'),
        reason: 'side: true no workspaces assina o quadro',
      );
      expect(cubit.layout.side, isTrue);
      expect(cubit.layout.groups.first.active, 'src/checkout/cart.ts');
      await cubit.close();
    });

    test('pasta não versionada numa chave só, como gravada', () {
      final folders = [
        for (final e in events.entries)
          if (e.value case {
            'topic': final String topic,
          } when topic.startsWith('files/'))
            for (final key
                in ((e.value['status'] as Map<String, Object?>?) ?? const {})
                    .keys)
              if (key.endsWith('/')) (e.key, key),
      ];
      if (folders.isEmpty) {
        markTestSkipped('o core ainda não gravou status com pasta ("x/")');
        return;
      }
      for (final (name, key) in folders) {
        final board = FilesBoard.fromMap({...events[name]!});
        final mark = board.status[key];
        expect(mark, isNotNull);
        expect(board.markOf('${key}dentro/arquivo.rs'), mark);
        expect(board.markOf(key.substring(0, key.length - 1)), mark);
      }
    });

    test('files_layout manda o layout inteiro', () async {
      final command = commands['files_layout']!;
      final layout = EditorLayout.fromMap(
        command['layout']! as Map<String, Object?>,
      );
      expect(
        await harness.sent(
          () => repository.setLayout('7f3c2a', layout),
          reply: body('files_layout'),
        ),
        withoutId(command),
      );
    });

    test('chat_send_quotes_comentario: a revisão intercala trecho e '
        'comentário (decisão 98)', () async {
      final command = commands['chat_send_quotes_comentario']!;
      final quotes = [
        for (final q in command['quotes']! as List<Object?>)
          MessageQuote.fromMap(q! as Map<String, Object?>),
      ];
      expect(
        await harness.sent(
          () => preview.sendReview('7f3c2a', to: 'claude', quotes: quotes),
        ),
        withoutId(command),
      );
      expect(
        reviewQuote(
          'docs/spec-checkout.md',
          ReviewComment(
            section: 'Regras de frete',
            from: 7,
            to: 9,
            excerpt: '',
            text: ' acima de R\$ 200 não é grátis? ',
          ),
        ),
        quotes.first,
        reason: 'o que a prévia manda é o primeiro da fixture',
      );
      expect(quotes[1].chip, 'button.pagar · html');
      expect(
        const MessageQuote(path: 'a/b.ts', from: 3, to: 5).chip,
        'b.ts:3–5',
      );
    });
  });

  test('a citação vira o chip cart.ts:14–16', () {
    expect(
      const MessageQuote(path: 'src/checkout/cart.ts', from: 14, to: 16).chip,
      'cart.ts:14–16',
    );
    expect(const MessageQuote(path: 'a.ts', from: 3, to: 3).chip, 'a.ts:3');
  });
}

import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';

/// O exemplo do tópico `skills/<bancada>` do contrato
/// (docs/migracao/contrato-skills.md), como o core o manda.
Map<String, Object?> contractSkillsEvent() => {
  'topic': 'skills/1a2b3c4d',
  'library': [
    {
      'name': 'revisao-de-pr',
      'description': 'Revisa diffs antes de abrir PR…',
      'source': 'egeon',
      'global': false,
      'files': ['SKILL.md', 'checklist.md'],
    },
    {
      'name': 'escrever-testes',
      'description': 'Testes primeiro…',
      'source': 'imported',
      'global': true,
      'config': '/Users/x/.claude-personal',
      'files': ['SKILL.md'],
    },
    {
      'name': 'rust-ffi',
      'description': '…',
      'source': 'repo',
      'global': false,
      'files': ['SKILL.md'],
    },
  ],
  'workbench': {
    'linked': ['flutter-widgets-egeon'],
    'off': ['docs-pt-br'],
  },
  'nodes': [
    {
      'node': 'claude',
      'linked': ['revisao-de-pr'],
      'off': ['escrever-testes'],
      'delivery': 'live',
      'effective': [
        {'name': 'revisao-de-pr', 'from': 'node'},
        {'name': 'flutter-widgets-egeon', 'from': 'workbench'},
        {'name': 'commits-convencionais', 'from': 'global'},
        {'name': 'rust-ffi', 'from': 'repo'},
        {'name': 'escrever-testes', 'from': 'imported'},
      ],
      'conflicts': <String>[],
    },
  ],
};

/// Um quadro de bancada mais cheio, para as telas: as seções do design. Com
/// [restarting], o claude desligou a importada escrever-testes e religou a
/// rust-ffi depois da subida: as duas só pegam quando o terminal reiniciar.
SkillsBoard sampleBoard({
  bool restarting = false,
  List<String> benchOff = const [],
}) => SkillsBoard.fromMap({
  'library': [
    {
      'name': 'revisao-de-pr',
      'description': 'Revisa diffs antes de abrir PR: riscos e testes.',
      'source': 'egeon',
      'global': false,
      'files': ['SKILL.md'],
      'elsewhere': ['loja/revisor', 'site'],
    },
    {
      'name': 'flutter-widgets-egeon',
      'description': 'Widgets com context.eg e os tokens do tema.',
      'source': 'egeon',
    },
    {
      'name': 'commits-convencionais',
      'description': 'Mensagens feat/fix/chore em pt-BR.',
      'source': 'egeon',
      'global': true,
    },
    {
      'name': 'docs-pt-br',
      'description': 'Documentação em português.',
      'source': 'egeon',
      'global': true,
    },
    {
      'name': 'release-macos',
      'description': 'Assinar, notarizar e publicar o .dmg.',
      'source': 'egeon',
    },
    {
      'name': 'migracoes-postgres',
      'description': 'Migrações reversíveis, uma por mudança.',
      'source': 'egeon',
      'elsewhere': ['loja/infra'],
    },
    {
      'name': 'escrever-testes',
      'description': 'Testes primeiro, um caso por comportamento.',
      'source': 'imported',
      'global': true,
      'config': '~/.claude',
    },
    {
      'name': 'rust-ffi',
      'description': 'Bindings entre Rust e C.',
      'source': 'repo',
    },
  ],
  'workbench': {
    'linked': ['flutter-widgets-egeon'],
    'off': ['docs-pt-br', ...benchOff],
  },
  'nodes': [
    {
      'node': 'claude',
      'linked': ['revisao-de-pr'],
      'off': ['commits-convencionais', if (restarting) 'escrever-testes'],
      'delivery': 'live',
      'effective': [
        {'name': 'revisao-de-pr', 'from': 'node'},
        {'name': 'flutter-widgets-egeon', 'from': 'workbench'},
        {'name': 'rust-ffi', 'from': 'repo'},
        if (!restarting) {'name': 'escrever-testes', 'from': 'imported'},
      ],
      'used': ['revisao-de-pr'],
      // Religada depois da subida: já no que vale, e também espera reiniciar.
      'restart': [
        if (restarting) ...['escrever-testes', 'rust-ffi'],
      ],
    },
    {
      'node': 'codex',
      'delivery': 'index',
      'off': ['rust-ffi'],
      'effective': [
        {'name': 'flutter-widgets-egeon', 'from': 'workbench'},
        {'name': 'commits-convencionais', 'from': 'global'},
      ],
      'pending': ['commits-convencionais'],
    },
    {'node': 'sh1', 'kind': 'shell', 'delivery': 'none'},
  ],
});

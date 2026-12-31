/// O verbo de uma ferramenta, para "revisor quer editar lib/a.dart": o que o
/// pedido diz em português. Ferramenta que não se conhece fica "usar X".
String toolVerb(String tool) => switch (tool) {
  'Edit' || 'MultiEdit' || 'NotebookEdit' || 'edit_file' => 'editar',
  'Write' || 'write_file' => 'escrever',
  'Read' => 'ler',
  'Bash' || 'BashOutput' || 'run_command' => 'rodar',
  'Glob' || 'Grep' || 'LS' => 'buscar em',
  'WebFetch' => 'abrir',
  'WebSearch' => 'pesquisar',
  'Task' => 'delegar',
  _ => 'usar $tool',
};

/// O que se pede, dito inteiro: o comando ou o arquivo vai na linha de baixo.
String toolAsk(String tool) => switch (tool) {
  'Edit' || 'MultiEdit' || 'NotebookEdit' || 'edit_file' => 'editar um arquivo',
  'Write' || 'write_file' => 'escrever um arquivo',
  'Read' => 'ler um arquivo',
  'Bash' || 'BashOutput' || 'run_command' => 'rodar um comando',
  'Glob' || 'Grep' || 'LS' => 'buscar em arquivos',
  'WebFetch' => 'abrir uma página',
  'WebSearch' => 'pesquisar na web',
  'Task' => 'delegar uma tarefa',
  _ => toolVerb(tool),
};

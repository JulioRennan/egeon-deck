/// O pedido de uma ferramenta, em primeira linha: "Quer executar".
String wants(String tool) => 'Quer ${toolAction(tool)}';

/// O que a ferramenta faz, num verbo. O que ela mexe vem logo embaixo.
String toolAction(String tool) => switch (tool) {
  'Bash' || 'BashOutput' || 'run_command' => 'executar',
  'Edit' || 'MultiEdit' || 'NotebookEdit' || 'edit_file' => 'editar',
  'Write' || 'write_file' => 'escrever',
  'Read' => 'ler',
  'Glob' || 'Grep' || 'LS' => 'buscar',
  'WebFetch' => 'abrir',
  'WebSearch' => 'pesquisar',
  'Task' => 'delegar',
  _ => 'usar $tool',
};

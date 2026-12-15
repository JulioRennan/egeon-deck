import 'package:flutter/widgets.dart';

/// Os botões da bancada na barra do canvas (`CanvasToolbar` do Swift): salvar
/// o canvas como template, atualizar o template de origem e abrir uma bancada
/// numa worktree desta. Quem abre os diálogos é a casca.
class CanvasBenchActions {
  const CanvasBenchActions({
    required this.onSaveTemplate,
    required this.onNewWorktree,
    this.originTemplate,
    this.onUpdateTemplate,
    this.onOpenInEditor,
    this.skills,
    this.files,
  });

  final VoidCallback onSaveTemplate;
  final VoidCallback onNewWorktree;

  /// De qual template a bancada nasceu. Sem ele, o botão de atualizar some: um
  /// "atualizar" sem alvo não tem o que fazer.
  final String? originTemplate;
  final VoidCallback? onUpdateTemplate;

  /// A raiz da bancada no VS Code (decisão 89).
  final VoidCallback? onOpenInEditor;

  /// O botão das skills (decisão 93): quem compõe a tela o monta, para o
  /// canvas não conhecer a feature.
  final Widget? skills;

  /// "Arquivos ao lado" (decisão 94), antes do enquadrar.
  final Widget? files;
}

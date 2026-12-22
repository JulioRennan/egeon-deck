import 'dart:ui';

import '../entities/form_name.dart';
import '../entities/node_form_submit.dart';
import '../entities/node_form_view.dart';
import '../entities/node_screen.dart';
import '../entities/node_template.dart';
import '../errors/agent_error.dart';

/// O formulário de terminal falando com o core Rust: quem decide o que a tela
/// mostra e o que se grava é ele. Falha como [AgentError].
abstract interface class NodeFormRepository {
  /// Abre o formulário: sem [nodeId], de terminal novo; com, do nó.
  Future<NodeFormView> open(String workbenchId, {String? nodeId});

  /// Abre o formulário de um componente, sem bancada: sem [name], de um novo.
  Future<NodeFormView> openComponent(String? name);

  /// A tela para [cli], depois de guardar o que estava nela ([shown]).
  /// [config] é a escolhida agora no + do campo. Sem [workbenchId], a do
  /// formulário de um componente.
  Future<NodeScreen> screen(
    String? workbenchId, {
    required NodeTemplate template,
    String? nodeId,
    ShownFields? shown,
    String? cli,
    String? config,
  });

  /// O + da pasta: como o nó grava [path].
  Future<FolderOption> folder(String workbenchId, String path);

  /// O nome e o endereço do terminal com o que está no formulário agora.
  Future<FormName> name(
    String workbenchId,
    FormFields fields, {
    String? nodeId,
  });

  /// O nome com que o componente fica; o [component] em edição pode ficar com
  /// o que já tem.
  Future<FormName> componentName(FormFields fields, {String? component});

  /// Cria o terminal; sem [frame], no primeiro lugar livre do que está à
  /// vista ([visible], no espaço do canvas). Devolve o id.
  Future<String> create(
    String workbenchId,
    NodeFormSubmit form, {
    Rect? frame,
    Rect? visible,
  });

  /// Aplica ao nó; devolve o id final (o nome pode ter mudado).
  Future<String> apply(String workbenchId, String nodeId, NodeFormSubmit form);

  /// Grava no componente [name] ou, sem ele, cria outro; devolve o nome que
  /// ficou.
  Future<String> saveComponent(NodeFormSubmit form, {String? name});

  /// Os componentes salvos, para o menu do botão Terminal.
  Future<List<ComponentInfo>> components();
}

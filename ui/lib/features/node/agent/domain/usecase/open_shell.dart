import '../../../../../core/domain/entities/workbench_node.dart';
import '../entities/node_form_submit.dart';
import '../repository/node_form_repository.dart';

/// Um terminal comum na raiz da bancada, sem formulário: o "+" do painel do
/// editor. O nome é o que o core der. Devolve o id.
class OpenShell {
  const OpenShell(this._forms);

  final NodeFormRepository _forms;

  Future<String> call(String workbenchId) async {
    final form = await _forms.open(workbenchId);
    return _forms.create(
      workbenchId,
      NodeFormSubmit(
        template: form.screen.template,
        fields: const FormFields(name: '', kind: NodeKind.shell),
      ),
    );
  }
}

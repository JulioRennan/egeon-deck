import 'package:flutter/widgets.dart';

/// O pedido de prévia de quem não é dono dela (a aba de prévia do editor):
/// a bancada, a aba e o que fazer com os pedidos da prévia.
typedef PreviewRequest = ({
  String workbenchId,
  String tab,
  String? opener,
  ValueChanged<String>? onNavigate,
  VoidCallback? onMissing,
  void Function(String path, int? line)? onOpenFile,
});

/// Onde uma feature põe a prévia, que é de outra (`features/preview`): quem
/// a monta é a casca, como o terminal embaixo do editor. Sem o slot (um
/// teste do editor sozinho), não há prévia.
class PreviewSlot extends InheritedWidget {
  const PreviewSlot({required this.builder, required super.child, super.key});

  final Widget Function(PreviewRequest request) builder;

  static Widget build(BuildContext context, PreviewRequest request) {
    final slot = context.getInheritedWidgetOfExactType<PreviewSlot>();
    return slot?.builder(request) ?? const SizedBox.shrink();
  }

  @override
  bool updateShouldNotify(PreviewSlot old) => false;
}

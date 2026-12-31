import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../touch_type.dart';
import 'screen.dart';

/// O rodapé preso de uma tela: o que ela faz, sempre à mão.
class Footer extends StatelessWidget {
  const Footer({required this.child, this.note, this.ruled = false, super.key});

  final Widget child;

  /// O que a ação provoca, em cima do botão.
  final String? note;
  final bool ruled;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        ruled && note != null ? 12 : 10,
        16,
        footerInset(context),
      ),
      decoration: ruled
          ? BoxDecoration(
              border: Border(top: BorderSide(color: c.line)),
            )
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (note case final note?) ...[
            Text(note, style: TouchType.small.copyWith(color: c.textSecondary)),
            const SizedBox(height: 10),
          ],
          child,
        ],
      ),
    );
  }
}

import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import 'screen.dart';

/// O que sobe de baixo e deixa o resto da tela à mão: o que fazer com o que se
/// escolheu nela. A gaveta (`showSheet`) toma a tela; isto não.
class RisingPanel extends StatelessWidget {
  const RisingPanel({required this.label, required this.children, super.key});

  /// Para o leitor de tela.
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: Container(
        padding: EdgeInsets.fromLTRB(16, 6, 16, footerInset(context)),
        decoration: BoxDecoration(
          color: c.carbon,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(EgeonRadius.xl),
          ),
          border: Border(top: BorderSide(color: c.lineStrong)),
          boxShadow: EgeonShadow.glass,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

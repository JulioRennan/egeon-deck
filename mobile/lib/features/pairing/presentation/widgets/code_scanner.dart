import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_zxing/scanner.dart';

import '../../../../commons/touch_type.dart';

/// A câmera atrás do código. Única peça que conhece o leitor.
class CodeScanner extends StatefulWidget {
  const CodeScanner({required this.onCode, required this.aim, super.key});

  final ValueChanged<String> onCode;

  /// A mira, por cima da imagem enquanto há câmera.
  final Widget aim;

  @override
  State<CodeScanner> createState() => _CodeScannerState();
}

class _CodeScannerState extends State<CodeScanner> {
  // O padrão do leitor é só ler um quadrado no meio da imagem, e a mira não
  // fica no meio: quem mirasse nela não seria lido.
  final _controller = ScannerController(
    formats: const {BarcodeFormat.qrCode},
    scanWindow: const ScanWindow.full(),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // Sem estes dois construtores o leitor desenha a mira dele, o véu em volta e
  // o contorno do código, por cima da nossa.
  @override
  Widget build(BuildContext context) => BarcodeScanner(
    controller: _controller,
    onDetect: (capture) => widget.onCode(capture.barcode.text),
    overlayBuilder: (_, _) => IgnorePointer(child: widget.aim),
    placeholderBuilder: (_) => widget.aim,
    errorBuilder: (context, error) => Align(
      alignment: const Alignment(0, -0.4),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'A câmera não abriu. Libere-a nos Ajustes do celular ou digite o '
          'código.',
          textAlign: TextAlign.center,
          style: TouchType.body.copyWith(color: context.eg.textSecondary),
        ),
      ),
    ),
  );
}

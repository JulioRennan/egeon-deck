import 'package:egeon_client/core/domain/entities/message_quote.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/touch_field.dart';

/// O campo de escrever: em cima dele, na mesma caixa, o pedido em aberto; ao
/// lado, enviar e as opções de envio.
class Composer extends StatefulWidget {
  const Composer({
    required this.placeholder,
    required this.onSend,
    this.onOptions,
    this.options = true,
    this.ask,
    this.draft,
    this.quotes = const [],
    this.onUncite,
    super.key,
  });

  final String placeholder;

  /// Falso se não foi: o texto volta para o campo. Nulo, ninguém para receber.
  final Future<bool> Function(String text)? onSend;
  final VoidCallback? onOptions;

  /// Falso onde só há uma pessoa para receber: fica só o avião.
  final bool options;
  final Widget? ask;

  /// Onde o texto fica quando ele tem de sobreviver a este campo.
  final TextEditingController? draft;

  /// O que vai junto da mensagem: basta isso para poder enviar.
  final List<MessageQuote> quotes;
  final ValueChanged<MessageQuote>? onUncite;

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  late final _text = widget.draft ?? TextEditingController();
  var _sending = false;

  @override
  void dispose() {
    if (widget.draft == null) _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final sent = _text.text.trim();
    if (_sending || sent.isEmpty && widget.quotes.isEmpty) return;
    setState(() => _sending = true);
    _text.clear();
    final went = await widget.onSend!(sent);
    if (!mounted) return;
    setState(() => _sending = false);
    // Voltou: entra antes do que se escreveu enquanto isso.
    if (!went) {
      _text.text = [sent, _text.text].where((t) => t.isNotEmpty).join('\n');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 8, 12, footerInset(context, less: 4)),
      child: Container(
        decoration: BoxDecoration(
          color: c.carbon,
          borderRadius: BorderRadius.circular(EgeonRadius.window),
          border: Border.all(
            color: widget.ask == null
                ? c.lineStrong
                : c.attention.withValues(alpha: 0.4),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?widget.ask,
            if (widget.quotes.isNotEmpty) _Quotes(widget),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TouchField(
                      key: const ValueKey('composer'),
                      controller: _text,
                      placeholder: widget.placeholder,
                      maxLines: 6,
                      plain: true,
                    ),
                  ),
                  const SizedBox(width: 4),
                  _pill(c),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(EgeonColors c) => ClipRRect(
    borderRadius: BorderRadius.circular(EgeonRadius.full),
    child: ColoredBox(
      color: c.primary,
      child: SizedBox(
        height: touchTarget,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _half(
              key: 'send',
              label: 'Enviar',
              icon: EgIcons.sendPlane,
              size: 18,
              width: 46,
              // O avião pende para a esquerda; o vão o põe no meio.
              nudge: widget.options ? 6 : 2,
              onPressed: widget.onSend == null ? null : _send,
            ),
            if (widget.options) ...[
              Container(width: 1, color: c.onPrimary.withValues(alpha: 0.2)),
              _half(
                key: 'send-options',
                label: 'Para quem e como enviar',
                icon: EgIcons.chevronDown,
                size: 14,
                width: 44,
                onPressed: widget.onOptions,
              ),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _half({
    required String key,
    required String label,
    required EgIconData icon,
    required double size,
    required double width,
    double nudge = 0,
    required VoidCallback? onPressed,
  }) => Pressable(
    key: ValueKey(key),
    semanticLabel: label,
    onPressed: onPressed,
    builder: (context, s) => Container(
      width: width,
      height: touchTarget,
      padding: EdgeInsets.only(left: nudge),
      alignment: Alignment.center,
      color: s.pressed ? context.eg.primaryPressed : EgeonColors.clear,
      child: EgIcon.scaled(
        icon,
        dimension: size,
        color: context.eg.onPrimary.withValues(
          alpha: onPressed == null ? 0.5 : 1,
        ),
      ),
    ),
  );
}

/// O que se citou, com o × de cada um.
class _Quotes extends StatelessWidget {
  const _Quotes(this.composer);

  final Composer composer;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final quote in composer.quotes)
            // Dois trechos da mesma seção têm o mesmo nome.
            KeyedSubtree(
              key: ValueKey(quote),
              child: Container(
                key: ValueKey('quote-${quote.chip}'),
                height: 36,
                padding: const EdgeInsets.only(left: 10),
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(EgeonRadius.md),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    EgIcon(
                      quote.path == null ? EgIcons.crosshair : EgIcons.file,
                      color: c.accent,
                    ),
                    Flexible(
                      child: Text(
                        quote.chip,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TouchType.code.copyWith(color: c.accent),
                      ),
                    ),
                    Pressable(
                      key: ValueKey('uncite-${quote.chip}'),
                      semanticLabel: 'Tirar a citação ${quote.chip}',
                      onPressed: () => composer.onUncite?.call(quote),
                      builder: (context, s) => SizedBox(
                        width: touchTarget,
                        height: 36,
                        child: Center(
                          child: EgIcon.scaled(
                            EgIcons.x,
                            dimension: 14,
                            color: s.pressed ? c.textPrimary : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

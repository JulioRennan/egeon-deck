import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../chat/presentation/widgets/people.dart';
import '../cubit/preview_cubit.dart';

/// As prévias abertas, uma aba para cada, com o risco na cor de quem a abriu.
class PreviewTabs extends StatelessWidget {
  const PreviewTabs({
    required this.tabs,
    required this.shown,
    required this.onPick,
    required this.onClose,
    super.key,
  });

  final List<PreviewItem> tabs;
  final PreviewItem shown;
  final ValueChanged<PreviewItem> onPick;
  final ValueChanged<PreviewItem> onClose;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: 'Prévias abertas',
    child: Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.eg.lineSubtle)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final item in tabs)
              _Tab(
                item,
                key: ValueKey(item.tab),
                on: item.tab == shown.tab,
                onPressed: () => onPick(item),
                onClose: () => onClose(item),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Tab extends StatefulWidget {
  const _Tab(
    this.item, {
    required this.on,
    required this.onPressed,
    required this.onClose,
    super.key,
  });

  final PreviewItem item;
  final bool on;
  final VoidCallback onPressed;
  final VoidCallback onClose;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  static const _widest = 264.0;

  @override
  void initState() {
    super.initState();
    if (widget.on) _reveal();
  }

  @override
  void didUpdateWidget(_Tab old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on) _reveal();
  }

  /// A aba que o agente acabou de abrir pode estar fora da faixa.
  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) Scrollable.ensureVisible(context, alignment: 0.5);
  });

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final opener = widget.item.opener;
    return Container(
      constraints: const BoxConstraints(maxWidth: _widest),
      color: widget.on ? c.graphite : null,
      foregroundDecoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            width: 2,
            color: !widget.on
                ? EgeonColors.clear
                : opener == null
                ? c.textSecondary
                : People.colorOf(context, opener),
          ),
          right: BorderSide(color: c.lineSubtle),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Semantics(selected: widget.on, child: _name(c)),
          ),
          Pressable(
            key: ValueKey('close-${widget.item.tab}'),
            semanticLabel: 'Fechar ${widget.item.title}',
            onPressed: widget.onClose,
            builder: (context, s) => Container(
              width: touchTarget,
              height: touchTarget,
              alignment: Alignment.center,
              color: s.pressed ? c.steelActive : EgeonColors.clear,
              child: EgIcon(
                EgIcons.x,
                color: s.pressed ? c.textPrimary : c.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _name(EgeonColors c) => Pressable(
    key: ValueKey('preview-${widget.item.tab}'),
    onPressed: widget.onPressed,
    builder: (context, s) => Container(
      height: touchTarget,
      padding: const EdgeInsets.only(left: 14),
      color: s.pressed ? c.steelActive : EgeonColors.clear,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          EgIcon(
            widget.item.path == null ? EgIcons.globe : EgIcons.eye,
            color: c.textSecondary,
          ),
          Flexible(
            child: Text(
              widget.item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TouchType.label.copyWith(
                color: widget.on ? c.textPrimary : c.textSecondary,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

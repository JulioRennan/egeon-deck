part of 'markdown_reader.dart';

/// Conta quando o dedo acabou de escolher o trecho: soltou a palavra segurada,
/// ou uma das alças.
class _Settle extends StatefulWidget {
  const _Settle({required this.onSettled, required this.child});

  final VoidCallback onSettled;
  final Widget child;

  @override
  State<_Settle> createState() => _SettleState();
}

class _SettleState extends State<_Settle> {
  ValueListenable<SelectableRegionSelectionStatus>? _status;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final status = SelectableRegionSelectionStatusScope.maybeOf(context);
    if (identical(status, _status)) return;
    _status?.removeListener(_changed);
    _status = status?..addListener(_changed);
  }

  @override
  void dispose() {
    _status?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (_status?.value == SelectableRegionSelectionStatus.finalized) {
      widget.onSettled();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

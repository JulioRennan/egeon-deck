import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../commons/widgets/touch_field.dart';
import '../cubit/page_cubit.dart';

/// Troca o endereço que a aba mostra neste celular.
Future<void> showAddress(BuildContext context, PageCubit page) =>
    showSheet<void>(context, (context) => _Address(page));

class _Address extends StatefulWidget {
  const _Address(this.page);

  final PageCubit page;

  @override
  State<_Address> createState() => _AddressState();
}

class _AddressState extends State<_Address> {
  late final _text = TextEditingController(text: widget.page.address);

  @override
  void initState() {
    super.initState();
    _text.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _text.text.length,
    );
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (await widget.page.go(_text.text) && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Endereço', style: TouchType.sheet),
      const SizedBox(height: 12),
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: TouchField(
              key: const ValueKey('page-address'),
              controller: _text,
              placeholder: 'localhost:5173',
              mono: true,
              autofocus: true,
              action: TextInputAction.go,
              onSubmitted: (_) => unawaited(_go()),
            ),
          ),
          TouchButton(
            key: const ValueKey('page-go'),
            label: 'Abrir',
            kind: TouchKind.primary,
            onPressed: () => unawaited(_go()),
          ),
        ],
      ),
    ],
  );
}

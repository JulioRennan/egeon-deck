import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/toast.dart';
import '../../domain/errors/chat_error.dart';
import '../cubit/chat_composer_cubit.dart';
import '../cubit/chat_file_quotes_cubit.dart';

/// A mensagem que o core recusou não some calada: os chips de arquivo voltam
/// ao composer (o texto volta pelo `returned` do campo) e o aviso diz o
/// porquê, com o texto do core.
class ComposerRefusals extends StatefulWidget {
  const ComposerRefusals({required this.child, super.key});

  final Widget child;

  @override
  State<ComposerRefusals> createState() => _ComposerRefusalsState();
}

class _ComposerRefusalsState extends State<ComposerRefusals> {
  StreamSubscription<ComposerRefusal>? _refusals;

  @override
  void initState() {
    super.initState();
    _refusals = context.read<ChatComposerCubit>().refusals.listen((refusal) {
      if (!mounted) return;
      context.read<ChatFileQuotesCubit>().restore(refusal.quotes);
      showToast(
        context,
        tone: ToastTone.attention,
        title: 'A mensagem não foi enviada',
        description: switch (refusal.error) {
          ChatRefused(:final message) => message,
          ChatOffline() => 'O app perdeu a conexão com o core.',
        },
      );
    });
  }

  @override
  void dispose() {
    unawaited(_refusals?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/toast.dart';
import '../../domain/errors/preview_error.dart';

/// O aviso do envio recusado, igual na prévia, no editor e no diff.
void showReviewFailure(BuildContext context, PreviewError error) => showToast(
  context,
  tone: ToastTone.danger,
  title: 'A revisão não foi',
  description: switch (error) {
    PreviewRefused(:final message) => message,
    PreviewOffline() => 'O app perdeu a conexão com o core.',
  },
);

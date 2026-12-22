import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/failure_toasts.dart';
import '../../domain/errors/template_error.dart';
import '../cubit/template_cubit.dart';

/// Avisa cada comando do template que o core recusou. Fica na casca: abrir
/// pode falhar com o modo canvas ainda fechado.
class TemplateFailures extends StatelessWidget {
  const TemplateFailures({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => FailureToasts<TemplateError>(
    failures: context.read<TemplateCubit>().failures,
    refusal: (error) => switch (error) {
      TemplateRefused(:final message) => message,
      TemplateOffline() => null,
    },
    child: child,
  );
}

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/adapters/injector.dart';
import '../../../canvas/presentation/cubit/canvas_commands.dart';
import '../../../canvas/presentation/cubit/canvas_cubit.dart';
import '../cubit/template_canvas_cubit.dart';
import '../cubit/template_cubit.dart';
import '../widgets/template_surface.dart';

/// O modo canvas de um template (decisão 117): a planta de uma bancada, onde
/// nada roda. Ocupa o lugar das bancadas; o que está aberto é do
/// [TemplateCubit] da casca.
class TemplatePage extends StatelessWidget {
  const TemplatePage({required this.draft, this.commands, super.key});

  /// O id do template aberto.
  final String draft;

  /// Os atalhos de zoom da casca.
  final CanvasCommands? commands;

  @override
  Widget build(BuildContext context) => BlocProvider<CanvasCubit>(
    create: (_) => inject<TemplateCanvasCubit>(draft),
    child: BlocBuilder<TemplateCubit, TemplateState>(
      builder: (context, state) => switch (state) {
        final TemplateOnScreen on => TemplateSurface(on, commands: commands),
        TemplateClosed() || TemplateOpening() => const SizedBox.shrink(),
      },
    ),
  );
}

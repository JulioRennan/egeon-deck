import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/adapters/injector.dart';
import '../cubit/skills_cubit.dart';
import '../widgets/skills_failures.dart';

/// O quadro de skills de uma bancada para o que vier embaixo (o canvas, o
/// chat), com o aviso das recusas do core.
class SkillsScope extends StatelessWidget {
  const SkillsScope({
    required this.workbenchId,
    required this.child,
    super.key,
  });

  final String workbenchId;
  final Widget child;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey(workbenchId),
    create: (_) => inject<SkillsCubit>(workbenchId),
    child: SkillsFailures(child: child),
  );
}

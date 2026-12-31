import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_tokens.dart';
import '../cubit/duos_cubit.dart';
import 'duo_face.dart';

/// O rosto do Duo que trabalha na bancada, na linha dela em "Workspaces"; nas
/// suas, nada.
class DuoBenchFace extends StatelessWidget {
  const DuoBenchFace(this.workbench, {super.key});

  final String workbench;

  static const size = 18.0;

  @override
  Widget build(BuildContext context) {
    final found = context.watch<DuosCubit>().state.board.ofBench(workbench);
    if (found == null) return const SizedBox.shrink();
    final (duo, _) = found;
    return Padding(
      padding: const EdgeInsets.only(right: EgeonSpace.s2),
      child: Tooltip(
        message: '${duo.name} trabalha aqui',
        child: DuoFace(duo, size: size),
      ),
    );
  }
}

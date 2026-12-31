import 'package:egeon_client/features/duo/domain/entities/duo.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_client/features/duo/domain/repository/duo_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../commons/widgets/attempt.dart';
import '../../../commons/widgets/sheet.dart';
import '../../../core/adapters/injector.dart';
import '../../access/presentation/cubit/guard_cubit.dart';

/// Fala com o Duo; se o computador recusar, conta por quê. Falso se não deu.
Future<bool> askDuo(
  BuildContext context,
  Future<void> Function(DuoRepository duos) ask,
) => attempt(context, () => ask(inject<DuoRepository>()));

/// Decide numa tarefa. O que muda a principal ou apaga trabalho passa antes pela
/// biometria, se ela estiver ligada.
Future<bool> moveJob(
  BuildContext context,
  Duo duo,
  DuoJob job,
  DuoMove move,
) async {
  if (move == DuoMove.merge || move == DuoMove.clear) {
    if (!await context.read<GuardCubit>().lets('allow')) return false;
    if (!context.mounted) return false;
  }
  return askDuo(context, (duos) => duos.move(duo.id, job.id, move));
}

/// Encerrar joga fora o trabalho que não entrou: pergunta antes.
Future<void> dropJob(BuildContext context, Duo duo, DuoJob job) async {
  final sure = await confirm(
    context,
    title: 'Encerrar “${job.title}”?',
    text: job.workbench == null
        ? 'A tarefa sai da fila.'
        : '${duo.name} para de mexer nela e o merge não acontece. A bancada e '
              'a branch ficam com você.',
    action: 'Encerrar',
  );
  if (sure && context.mounted) await moveJob(context, duo, job, DuoMove.drop);
}

/// Apagar a bancada que ficou leva junto o que só existe nela: pergunta antes.
Future<void> clearKept(BuildContext context, Duo duo, DuoJob job) async {
  final sure = await confirm(
    context,
    title: 'Apagar a bancada de “${job.title}”?',
    text: 'Some o que só existe nela: ${job.kept}. Não dá para desfazer.',
    action: 'Apagar',
  );
  if (sure && context.mounted) await moveJob(context, duo, job, DuoMove.clear);
}

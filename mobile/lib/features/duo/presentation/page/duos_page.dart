import 'dart:async';

import 'package:egeon_client/features/duo/domain/duo_order.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_board.dart';
import 'package:egeon_ds/commons/widgets/duo_emblem.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/navigation.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../core/cubits/duos_cubit.dart';
import '../../../connection/presentation/widgets/lost_computer.dart';
import '../widgets/duo_card.dart';
import 'duo_page.dart';

/// Todos os Duos, um cartão para cada.
class DuosPage extends StatelessWidget {
  const DuosPage({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<DuosCubit, DuoBoard?>(
    builder: (context, board) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TabHeader(title: 'Duos'),
        Expanded(
          child: board == null
              ? const LostComputer(orElse: Center(child: Spinner(size: 24)))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  children: [
                    const LostComputer(),
                    if (board.duos.isEmpty)
                      const EmptyNote(
                        title: 'Nenhum Duo ainda',
                        text:
                            'Um Duo cuida de várias bancadas por você. Crie o '
                            'primeiro no computador.',
                        child: DuoEmblem.egg(size: 96),
                      ),
                    for (final duo in duosInOrder(board.duos))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: DuoCard(
                          key: ValueKey('duo-${duo.id}'),
                          duo: duo,
                          board: board,
                          onOpen: () =>
                              unawaited(push(context, DuoPage(duo.id))),
                          onJob: (job) => unawaited(
                            push(
                              context,
                              DuoPage(duo.id, side: DuoSide.jobs, job: job.id),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    ),
  );
}

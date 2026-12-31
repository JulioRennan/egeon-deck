import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_line.dart';
import '../cubit/duos_cubit.dart';
import 'duo_jobs.dart';
import 'duo_parts.dart';
import 'duo_words.dart';

/// O que ficou combinado com ele. Nasce na conversa; aqui se confere e se
/// apaga.
class DuoMemory extends StatelessWidget {
  const DuoMemory(this.duo, {super.key});

  final Duo duo;

  @override
  Widget build(BuildContext context) {
    if (duo.memory.isEmpty) {
      return DuoEmpty(
        'O que você combinar com ${duo.name} na conversa fica guardado aqui, '
        'e vale para toda tarefa e rotina.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      children: [
        DuoBox(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Combinados', style: duoText(context, strong: true)),
              for (final fact in duo.memory.reversed)
                _Fact(
                  fact,
                  key: ValueKey('duo-fact-${fact.number}'),
                  onForget: () => unawaited(
                    context.read<DuosCubit>().forget(duo.id, fact.number),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.fact, {required this.onForget, super.key});

  final DuoFact fact;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: EgeonSpace.s2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: EgeonSpace.s2,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(fact.text, style: duoText(context)),
              Text(
                'Você disse, em ${dayText(fact.at)}',
                style: duoSmall(context),
              ),
            ],
          ),
        ),
        IconButton(
          icon: EgIcons.trash,
          tooltip: 'Apagar este combinado',
          compact: true,
          onPressed: onForget,
        ),
      ],
    ),
  );
}

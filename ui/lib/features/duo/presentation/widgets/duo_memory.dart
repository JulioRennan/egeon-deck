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

/// A aba da memória: o que você disse na conversa e ele segue sempre. Nasce
/// falando; aqui se confere e se apaga.
class DuoMemory extends StatelessWidget {
  const DuoMemory(this.duo, {super.key});

  final Duo duo;

  @override
  Widget build(BuildContext context) => duo.memory.isEmpty
      ? DuoEmpty(
          'O que você disser a ${duo.name} e valer para sempre fica guardado '
          'aqui. Ele segue em toda tarefa e rotina.',
        )
      : ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          children: [
            DuoBox(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 10),
              child: DuoMemoryList(duo),
            ),
          ],
        );
}

/// As frases da memória, a mais nova primeiro. A mesma lista na aba e na
/// configuração.
class DuoMemoryList extends StatelessWidget {
  const DuoMemoryList(this.duo, {super.key});

  final Duo duo;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final fact in duo.memory.reversed)
        _Fact(
          fact,
          key: ValueKey('duo-fact-${fact.number}'),
          onForget: () =>
              unawaited(context.read<DuosCubit>().forget(duo.id, fact.number)),
        ),
    ],
  );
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
                'Você disse em ${dayText(fact.at)}',
                style: duoSmall(context),
              ),
            ],
          ),
        ),
        IconButton(
          key: ValueKey('duo-forget-${fact.number}'),
          icon: EgIcons.x,
          tooltip: 'Apagar da memória',
          compact: true,
          onPressed: onForget,
        ),
      ],
    ),
  );
}

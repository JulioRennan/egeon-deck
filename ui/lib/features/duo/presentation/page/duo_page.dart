import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../cubit/duo_screen_cubit.dart';
import '../cubit/duos_cubit.dart';
import '../widgets/duo_face.dart';
import '../widgets/duo_form.dart';
import '../widgets/duo_in_view.dart';
import '../widgets/duo_parts.dart';
import '../widgets/duo_side.dart';
import '../widgets/duo_talk.dart';
import '../widgets/duo_voice.dart';
import '../widgets/duo_words.dart';

/// A tela do Duo, no lugar da bancada: a conversa e, ao lado, as tarefas, as
/// rotinas e a memória dele.
class DuoPage extends StatelessWidget {
  const DuoPage({required this.onBench, this.voice, super.key});

  /// Ir a uma bancada em que ele trabalha.
  final ValueChanged<String> onBench;

  /// A voz da conversa; nulo, só se escreve.
  final DuoVoiceBuilder? voice;

  @override
  Widget build(BuildContext context) {
    final screen = context.watch<DuoScreenCubit>();
    final board = context.watch<DuosCubit>().state.board;
    final open = screen.state;
    final duo = open is DuoScreenOpen ? board.duo(open.duo) : null;
    if (duo == null || open is! DuoScreenOpen) return const SizedBox.shrink();
    return Column(
      children: [
        _Header(duo),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final talk = DuoInView(
                key: ValueKey('duo-in-view-${duo.id}'),
                duo: duo.id,
                child: DuoTalk(
                  key: ValueKey('duo-talk-${duo.id}'),
                  duo: duo,
                  board: board,
                  onBench: onBench,
                  voice: voice,
                ),
              );
              final wide = box.maxWidth >= DuoTabBody.sideBySide;
              final tab = wide && open.tab == DuoTab.talk
                  ? DuoTab.jobs
                  : open.tab;
              final tabs = DuoTabs(
                duo: duo,
                value: tab,
                withTalk: !wide,
                onChanged: screen.showTab,
              );
              final body = DuoTabBody(
                duo: duo,
                board: board,
                tab: tab,
                job: open.job,
                onBench: onBench,
              );
              if (!wide) {
                return Column(
                  children: [
                    tabs,
                    Expanded(child: tab == DuoTab.talk ? talk : body),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: talk),
                  Container(
                    width: DuoTabBody.width,
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(color: context.eg.lineSubtle),
                      ),
                    ),
                    child: Column(
                      children: [
                        tabs,
                        Expanded(child: body),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.duo);

  final Duo duo;

  static const height = 52.0;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    padding: const EdgeInsets.only(left: 20, right: EgeonSpace.s4),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: context.eg.lineSubtle)),
    ),
    child: Row(
      spacing: EgeonSpace.s3,
      children: [
        DuoFace(duo),
        Text(duo.name, style: duoText(context, strong: true)),
        Expanded(
          child: Text(
            duoSummary(duo),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: duoSmall(context),
          ),
        ),
        IconButton(
          key: const ValueKey('duo-settings'),
          icon: EgIcons.settings,
          tooltip: 'Configurar ${duo.name}',
          onPressed: () => unawaited(showDuoForm(context, duo: duo)),
        ),
      ],
    ),
  );
}

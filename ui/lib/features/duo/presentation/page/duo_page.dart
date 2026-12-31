import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/square_button.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../cubit/duo_form_cubit.dart';
import '../cubit/duo_screen_cubit.dart';
import '../cubit/duos_cubit.dart';
import '../widgets/duo_all.dart';
import '../widgets/duo_face.dart';
import '../widgets/duo_in_view.dart';
import '../widgets/duo_parts.dart';
import '../widgets/duo_result.dart';
import '../widgets/duo_settings.dart';
import '../widgets/duo_side.dart';
import '../widgets/duo_talk.dart';
import '../widgets/duo_voice.dart';
import '../widgets/duo_words.dart';

/// O que fica no lugar da bancada: um Duo (a conversa e, ao lado, as tarefas,
/// as bancadas, as rotinas e a memória), a configuração dele ou todos eles.
class DuoPage extends StatelessWidget {
  const DuoPage({
    required this.onBench,
    required this.onCreate,
    this.onRemoveBench,
    this.voice,
    super.key,
  });

  /// Ir a uma bancada.
  final ValueChanged<String> onBench;
  final VoidCallback onCreate;

  /// Perguntar se remove a bancada, como no menu.
  final void Function(String id, String name)? onRemoveBench;

  /// A voz da conversa; nulo, só se escreve.
  final DuoVoiceBuilder? voice;

  @override
  Widget build(BuildContext context) {
    final screen = context.watch<DuoScreenCubit>();
    final board = context.watch<DuosCubit>().state.board;
    final state = screen.state;
    if (state is DuoScreenAll) {
      return DuoAll(
        board: board,
        onOpen: screen.show,
        onConfigure: screen.configure,
        onCreate: onCreate,
      );
    }
    final duo = board.duo(state.duo);
    if (duo == null) return const SizedBox.shrink();
    return Column(
      children: [
        _Header(duo, configuring: state is DuoScreenSettings),
        Expanded(
          child: switch (state) {
            DuoScreenSettings() => BlocProvider(
              key: ValueKey('duo-settings-${duo.id}'),
              create: (_) => inject<DuoFormCubit>(),
              child: DuoSettings(duo: duo, board: board),
            ),
            DuoScreenOpen() => _Open(
              duo: duo,
              board: board,
              open: state,
              onBench: onBench,
              onRemoveBench: onRemoveBench,
              voice: voice,
            ),
            DuoScreenClosed() || DuoScreenAll() => const SizedBox.shrink(),
          },
        ),
      ],
    );
  }
}

class _Open extends StatelessWidget {
  const _Open({
    required this.duo,
    required this.board,
    required this.open,
    required this.onBench,
    required this.onRemoveBench,
    required this.voice,
  });

  final Duo duo;
  final DuoBoard board;
  final DuoScreenOpen open;
  final ValueChanged<String> onBench;
  final void Function(String id, String name)? onRemoveBench;
  final DuoVoiceBuilder? voice;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= DuoTabBody.sideBySide;
      final shown = shownJob(duo);
      final result = shown == null
          ? null
          : DuoResultPane(
              key: ValueKey('duo-result-pane-${shown.id}'),
              duo: duo,
              board: board,
              job: shown,
            );
      // Estreita, o resultado toma a tela; fechá-lo devolve a conversa.
      if (!wide && result != null) return result;
      final talk = DuoInView(
        key: ValueKey('duo-in-view-${duo.id}'),
        duo: duo.id,
        child: DuoTalk(
          key: ValueKey('duo-talk-${duo.id}'),
          duo: duo,
          board: board,
          onBench: onBench,
          onRemoveBench: onRemoveBench,
          voice: voice,
          beside: result != null,
        ),
      );
      final tab = wide && open.tab == DuoTab.talk ? DuoTab.jobs : open.tab;
      final tabs = DuoTabs(
        duo: duo,
        value: tab,
        withTalk: !wide,
        onChanged: context.read<DuoScreenCubit>().showTab,
      );
      final body = DuoTabBody(
        duo: duo,
        board: board,
        tab: tab,
        onBench: onBench,
        job: open.job,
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
            width: result == null
                ? DuoTabBody.width
                : (box.maxWidth * 0.64).floorToDouble(),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: context.eg.lineSubtle)),
            ),
            child:
                result ??
                Column(
                  children: [
                    tabs,
                    Expanded(child: body),
                  ],
                ),
          ),
        ],
      );
    },
  );
}

class _Header extends StatelessWidget {
  const _Header(this.duo, {required this.configuring});

  final Duo duo;
  final bool configuring;

  static const height = 52.0;

  @override
  Widget build(BuildContext context) {
    final screen = context.read<DuoScreenCubit>();
    return Container(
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
          if (configuring)
            Button(
              key: const ValueKey('duo-settings-back'),
              label: 'Voltar à conversa',
              size: ButtonSize.sm,
              onPressed: () => screen.show(duo.id),
            ),
          SquareButton(
            key: const ValueKey('duo-settings'),
            icon: EgIcons.settings,
            tooltip: 'Configurar ${duo.name}',
            selected: configuring,
            onPressed: () =>
                configuring ? screen.show(duo.id) : screen.configure(duo.id),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/preview_slot.dart';
import '../../../../core/adapters/injector.dart';
import '../../../canvas/presentation/cubit/canvas_commands.dart';
import '../../../duo/presentation/cubit/duo_screen_cubit.dart';
import '../../../duo/presentation/page/duo_page.dart';
import '../../../template/presentation/cubit/template_cubit.dart';
import '../../../template/presentation/page/template_page.dart';
import '../../../template/presentation/widgets/template_actions.dart';
import '../forms/form_request.dart';
import '../widgets/bench_preview.dart';
import '../widgets/duo_voice_host.dart';
import 'shell_actions.dart';

/// O que toma o lugar da bancada, que continua rodando atrás: o editor de
/// template ou a tela dos Duos. Outra tela dessas entra aqui, e a casca não
/// precisa saber dela.
class ShellCover {
  /// A pergunta de sair do template, enquanto está na tela: um segundo pedido
  /// não abre outra.
  Future<bool>? _leaving;

  static bool isUp(BuildContext context) =>
      context.read<TemplateCubit>().state is TemplateOnScreen ||
      context.read<DuoScreenCubit>().state.isOpen;

  /// O mesmo que [isUp], mas refaz quem pergunta quando muda.
  static bool watch(BuildContext context) {
    final template = context.select<TemplateCubit, bool>(
      (t) => t.state is TemplateOnScreen,
    );
    final duo = context.select<DuoScreenCubit, bool>((d) => d.state.isOpen);
    return template || duo;
  }

  /// Sai o que estiver na tela. Falso, a pessoa preferiu ficar.
  Future<bool> leave(BuildContext context) async {
    final duo = context.read<DuoScreenCubit>();
    if (!await closeTemplate(context)) return false;
    duo.hide();
    return true;
  }

  /// Só o template pergunta antes de sair.
  Future<bool> closeTemplate(BuildContext context) {
    if (context.read<TemplateCubit>().state is TemplateClosed) {
      return Future.value(true);
    }
    return _leaving ??= leaveTemplate(context)
        .whenComplete(() => _leaving = null);
  }
}

/// O conteúdo de quem cobre a bancada; sem ninguém, [bench].
class ShellCoverView extends StatelessWidget {
  const ShellCoverView({
    required this.actions,
    required this.duoTalk,
    required this.frame,
    required this.bench,
    super.key,
  });

  final ShellActions actions;

  /// O Duo cuja conversa está à vista: a esfera da voz fica nela.
  final ValueNotifier<String?> duoTalk;

  /// A moldura de sempre, em volta de quem cobre.
  final Widget Function(Widget child) frame;
  final WidgetBuilder bench;

  @override
  Widget build(BuildContext context) {
    final template = context.select<TemplateCubit, String?>(
      (t) => switch (t.state) {
        TemplateOnScreen(:final draft) => draft,
        TemplateClosed() || TemplateOpening() => null,
      },
    );
    if (template != null) {
      return frame(
        TemplatePage(
          key: ValueKey(template),
          draft: template,
          commands: inject<CanvasCommands>(),
        ),
      );
    }
    if (context.select<DuoScreenCubit, bool>((d) => d.state.isOpen)) {
      return frame(
        PreviewSlot(
          builder: benchPreviewView,
          child: DuoPage(
            voice: (duo, builder) =>
                DuoVoiceHost(duo: duo, shown: duoTalk, builder: builder),
            onCreate: actions.createDuo,
            onRemoveBench: (id, name) => actions.ask(RemoveBench(id, name)),
            onBench: actions.openBench,
          ),
        ),
      );
    }
    return bench(context);
  }
}

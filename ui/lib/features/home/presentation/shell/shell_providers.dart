import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/adapters/injector.dart';
import '../../../duo/presentation/cubit/duo_presence_cubit.dart';
import '../../../duo/presentation/cubit/duo_screen_cubit.dart';
import '../../../duo/presentation/cubit/duos_cubit.dart';
import '../../../library/presentation/cubit/library_panel_cubit.dart';
import '../../../remote/presentation/cubit/remote_cubit.dart';
import '../../../sidebar/presentation/cubit/sidebar_cubit.dart';
import '../../../skills/presentation/cubit/skill_drag_cubit.dart';
import '../../../skills/presentation/cubit/skills_panel_cubit.dart';
import '../../../tabs/presentation/cubit/tabs_cubit.dart';
import '../../../template/presentation/cubit/template_cubit.dart';
import '../../../voice/presentation/cubit/voice_cubit.dart';
import '../cubit/navigation_cubit.dart';
import '../cubit/panel_drag_cubit.dart';
import '../cubit/panel_reveal_cubit.dart';
import '../cubit/shell_cubit.dart';
import '../cubit/ui_request_cubit.dart';

/// Os cubits que valem na casca inteira. Os de `lazy: false` nascem com ela,
/// não quando alguém os lê: as assinaturas e os pedidos de tela do core
/// precisam estar abertos desde o começo.
class ShellProviders extends StatelessWidget {
  const ShellProviders({
    required this.uiRequests,
    required this.child,
    super.key,
  });

  /// Atende os pedidos de tela do core; lê os cubits de cima.
  final UiRequestCubit Function(BuildContext context) uiRequests;
  final Widget child;

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(lazy: false, create: (_) => inject<ShellCubit>()),
      BlocProvider(lazy: false, create: (_) => inject<TabsCubit>()),
      BlocProvider(lazy: false, create: (_) => inject<SidebarCubit>()),
      BlocProvider(lazy: false, create: (_) => inject<NavigationCubit>()),
      BlocProvider(lazy: false, create: (_) => inject<VoiceCubit>()),
      BlocProvider(create: (_) => PanelDragCubit()),
      BlocProvider(create: (_) => PanelRevealCubit()),
      // O painel de skills e o arrasto de uma skill são um só: o botão da
      // barra, o painel e os cards os leem (decisão 93).
      BlocProvider(create: (_) => inject<SkillsPanelCubit>()),
      BlocProvider(create: (_) => inject<SkillDragCubit>()),
      BlocProvider(create: (_) => inject<LibraryPanelCubit>()),
      BlocProvider(create: (_) => inject<TemplateCubit>()),
      BlocProvider(lazy: false, create: (_) => inject<DuosCubit>()),
      BlocProvider(create: (_) => inject<DuoScreenCubit>()),
      BlocProvider(create: (_) => inject<DuoPresenceCubit>()),
      BlocProvider(lazy: false, create: (_) => inject<RemoteCubit>()),
      BlocProvider(lazy: false, create: uiRequests),
    ],
    child: child,
  );
}

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/layer.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../cubit/goto_cubit.dart';
import '../widgets/goto_palette.dart';

/// Abre a paleta "Ir para…" sobre o véu. Precisa de um `Overlay` acima de
/// [context]. Esc, o clique fora e o próprio atalho fecham; [onClosed] avisa
/// quem a abriu, e [onPicked] que se foi para uma bancada, mesmo a que já
/// estava à frente.
Layer showGotoPalette(
  BuildContext context, {
  VoidCallback? onPicked,
  VoidCallback? onClosed,
}) => showLayer(
  context,
  barrierColor: context.eg.scrim,
  onClosed: onClosed,
  builder: (context, layer) => BlocProvider(
    create: (_) => inject<GotoCubit>(),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        EgeonSpace.s4,
        GotoPalette.top,
        EgeonSpace.s4,
        EgeonSpace.s4,
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: LayerEntrance(
          offset: const Offset(0, -4),
          child: GotoPalette(onClose: layer.close, onPicked: onPicked),
        ),
      ),
    ),
  ),
);

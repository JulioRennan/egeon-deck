import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/adapters/injector.dart';
import '../cubit/library_cubit.dart';
import '../cubit/library_panel_cubit.dart';
import '../widgets/library_failures.dart';
import '../widgets/library_panel.dart';

/// O painel da biblioteca, na coluna à esquerda das bancadas. Vale com ou sem
/// bancada aberta; a assinatura vive enquanto ele está à vista.
class LibraryPanelPage extends StatelessWidget {
  const LibraryPanelPage({required this.onTemplate, this.project, super.key});

  /// O nome do projeto aberto: a etiqueta dele vem primeiro e acesa.
  final String? project;

  /// Abre um template no modo canvas; nulo, um novo.
  final ValueChanged<String?> onTemplate;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => inject<LibraryCubit>(),
    child: LibraryFailures(
      child: BlocBuilder<LibraryPanelCubit, LibraryPanelState>(
        builder: (context, panel) => switch (panel) {
          LibraryPanelClosed() => const SizedBox.shrink(),
          LibraryPanelOpen(:final section, :final highlight) => LibraryPanel(
            // A busca de uma parte não passa para a outra.
            key: ValueKey(section),
            section: section,
            highlight: highlight,
            project: project,
            onTemplate: onTemplate,
          ),
        },
      ),
    ),
  );
}

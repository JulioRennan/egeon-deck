import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/layer.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/domain/entities/bench_panels.dart';
import '../../../canvas/presentation/cubit/canvas_commands.dart';
import '../../../duo/presentation/cubit/duo_screen_cubit.dart';
import '../../../duo/presentation/cubit/duos_cubit.dart';
import '../../../duo/presentation/widgets/duo_form.dart';
import '../../../goto/presentation/page/goto_page.dart';
import '../../../processes/presentation/widgets/processes_panel.dart';
import '../../../remote/presentation/cubit/remote_cubit.dart';
import '../../../sidebar/presentation/cubit/sidebar_cubit.dart';
import '../../../tabs/presentation/cubit/tabs_cubit.dart';
import '../../../update/presentation/cubit/update_cubit.dart';
import '../../../voice/presentation/cubit/voice_cubit.dart';
import '../cubit/navigation_cubit.dart';
import '../cubit/shell_cubit.dart';
import '../forms/form_request.dart';
import '../widgets/app_menu.dart';
import '../widgets/settings_dialog.dart';
import 'shell_cover.dart';

/// O que dá para pedir à casca, de onde quer que venha: a barra lateral, o
/// trilho, um atalho, o menu ou o core. Uma por casca.
class ShellActions {
  ShellActions({required this.title, required this.onForm});

  /// O nome do flavor, no título da janela Processos.
  final String title;
  final void Function(BuildContext context, FormRequest request) onForm;

  /// Abaixo do `Overlay`: é onde as janelas se abrem. Nulo até a casca montar.
  BuildContext? _overlay;

  /// O cubit do app nasce abaixo do contexto que abre as janelas.
  UpdateCubit? _updates;

  Layer? _goto;
  bool _settingsOpen = false;
  final _cover = ShellCover();

  BuildContext get _context => _overlay!;
  ShellCubit get _shell => _context.read();
  TabsCubit get _tabs => _context.read();

  /// As abas pulam as bancadas dos Duos, que moram na seção deles.
  Set<String> get _duoBenches => _context.read<DuosCubit>().state.board.benches;

  void attach(BuildContext overlay) => _overlay = overlay;

  void useUpdates(UpdateCubit updates) => _updates = updates;

  void dispose() => _goto?.close();

  void ask(FormRequest request) => onForm(_context, request);

  // ── A bancada ────────────────────────────────────────────────────────────

  /// Uma bancada vai à frente: o que estava no lugar dela sai antes. Falso, a
  /// pessoa preferiu ficar.
  Future<bool> toFront() => _cover.leave(_context);

  /// Troca de bancada com [go], depois de tirar o que a cobre.
  Future<void> toBench(VoidCallback go) async {
    if (await toFront()) go();
  }

  void openBench(String id) =>
      unawaited(toBench(() => _context.read<SidebarCubit>().select(id)));

  void pickTab(String id) => unawaited(toBench(() => _tabs.select(id)));

  void closeTab() =>
      ShellCover.isUp(_context) ? unawaited(toFront()) : _tabs.closeActive();

  /// Coberta, a bancada de trás não responde.
  void togglePanel(PanelKind panel) {
    if (!ShellCover.isUp(_context)) _shell.togglePanel(panel);
  }

  /// ⌘J: a próxima das suas bancadas que espera você, a partir da da frente;
  /// sem nenhuma, o Duo que espera. Nas dele quem chama é ele.
  void nextWaiting() {
    final inView = !ShellCover.isUp(_context);
    final board = _context.read<DuosCubit>().state.board;
    final list = _tabs.state.tabs;
    final at = list.indexWhere((t) => t.isActive);
    for (var k = 1; k <= list.length; k++) {
      final t = list[(at + k) % list.length];
      // A que já se está vendo não é a próxima: prenderia o atalho nela.
      if (inView && t.isActive) continue;
      if (t.summary.attention > 0 && !board.benches.contains(t.id)) {
        return openBench(t.id);
      }
    }
    final duo = board.duos.where((d) => d.waiting > 0).firstOrNull;
    if (duo != null) openDuo(duo.id);
  }

  // ── Os Duos ──────────────────────────────────────────────────────────────

  /// O Duo toma o lugar da bancada, que continua rodando atrás.
  void openDuo(String duo, {String? job}) =>
      unawaited(_showDuo((screen) => screen.show(duo, job: job)));

  void showDuos() => unawaited(_showDuo((screen) => screen.showAll()));

  Future<void> _showDuo(void Function(DuoScreenCubit screen) show) async {
    final screen = _context.read<DuoScreenCubit>();
    if (await _cover.closeTemplate(_context)) show(screen);
  }

  /// O clique na notificação de um Duo. O que foi dispensado nesse meio-tempo
  /// não deixa uma tela vazia.
  void openCalledDuo(String duo) {
    if (!(_overlay?.mounted ?? false)) return;
    if (_context.read<DuosCubit>().state.board.duo(duo) == null) return;
    openDuo(duo);
  }

  void createDuo() => unawaited(_createDuo());

  Future<void> _createDuo() async {
    final duos = _context.read<DuosCubit>();
    final name = await showDuoForm(_context);
    if (name == null) return;
    final born = await duos.named(name);
    if (born != null && _context.mounted) openDuo(born.id);
  }

  // ── As janelas ───────────────────────────────────────────────────────────

  /// ⌘K, a trilha e o menu. O atalho repetido não empilha uma segunda paleta.
  void goTo() {
    if (_goto?.isOpen ?? false) return;
    _goto = showGotoPalette(
      _context,
      onPicked: () => unawaited(toFront()),
      onClosed: () => _goto = null,
    );
  }

  void showProcesses() => unawaited(showProcessesWindow(appName: title));

  void openSettings() => unawaited(_openSettings());

  void openVoiceWords() => unawaited(
    _context.read<VoiceCubit>().pausedDuring(
      () => _openSettings(section: SettingsSection.voice),
    ),
  );

  /// Uma por vez: o ⌘, também chega com ela aberta.
  Future<void> _openSettings({
    SettingsSection section = SettingsSection.accounts,
  }) async {
    final updates = _updates;
    if (_settingsOpen || updates == null) return;
    _settingsOpen = true;
    await showSettings(
      _context,
      updates,
      _context.read<RemoteCubit>(),
      section: section,
    );
    _settingsOpen = false;
  }

  // ── O menu do app ────────────────────────────────────────────────────────

  late final menu = AppMenuActions(
    showCanvas: () => togglePanel(PanelKind.canvas),
    showChat: () => togglePanel(PanelKind.chat),
    showFiles: () => togglePanel(PanelKind.files),
    toggleSidebar: () => _shell.toggleCollapsed(),
    goTo: goTo,
    nextTab: () => toBench(() => _tabs.next(skip: _duoBenches)),
    previousTab: () => toBench(() => _tabs.previous(skip: _duoBenches)),
    back: () => toBench(_context.read<NavigationCubit>().back),
    forward: () => toBench(_context.read<NavigationCubit>().forward),
    closeTab: closeTab,
    pickTab: (n) => toBench(() => _tabs.selectNumber(n, skip: _duoBenches)),
    showProcesses: showProcesses,
    canvas: inject<CanvasCommands>(),
    copyTargets: () => _shell.copyTargets(),
    openSettings: openSettings,
  );
}

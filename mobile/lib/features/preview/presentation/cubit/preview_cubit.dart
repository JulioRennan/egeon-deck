import 'dart:async';

import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/files/domain/entities/editor_layout.dart';
import 'package:egeon_client/features/preview/domain/repository/preview_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'preview_state.dart';

/// O que os agentes abriram na prévia de uma bancada, e qual delas se vê aqui: a
/// que o computador mostra, até você escolher outra.
class PreviewCubit extends Cubit<PreviewState> {
  PreviewCubit(this.benchId, Stream<Organization> org, this._previews)
    : super(const PreviewWaiting()) {
    _subscription = org.listen((org) {
      _layout = EditorLayout.fromMap(org.bench(benchId)?.editor);
      _derive();
    });
  }

  final String benchId;
  final PreviewRepository _previews;
  late final StreamSubscription<Organization> _subscription;

  /// Nulo até o computador contar.
  EditorLayout? _layout;

  /// A aba que você escolheu, e a que o computador mostrava nessa hora.
  ({PreviewItem item, String? over})? _picked;

  /// As que você fechou e o computador ainda não respondeu: o que ele já vinha
  /// mandando as traz de volta.
  final _closing = <String>{};

  /// Fica em [item], mesmo que o computador vá para outra ou a feche.
  void look(PreviewItem item) {
    _picked = (item: item, over: _layout?.preview.active);
    _derive();
  }

  /// Entrou na prévia: se um agente abriu outra coisa desde a sua escolha, é a
  /// dele que se vê.
  void enter() {
    if (_picked?.over != _layout?.preview.active) _picked = null;
    _derive();
  }

  /// Fecha [item] aqui e no computador; se ele recusar, a aba volta e a falha
  /// segue para quem pediu.
  Future<void> dismiss(PreviewItem item) async {
    if (_picked?.item.tab == item.tab) _picked = null;
    final there = _layout?.preview.tabs.contains(item.tab) ?? false;
    if (there) _closing.add(item.tab);
    _derive();
    if (!there) return;
    try {
      await _previews.closeTab(benchId, item.tab);
    } finally {
      _closing.remove(item.tab);
      _derive();
    }
  }

  void _derive() {
    final told = _layout;
    if (isClosed || told == null) return;
    final layout = _closing.fold(told, (l, tab) => l.closingPreview(tab));
    final open = layout.preview;
    final picked = _picked?.item;
    final tabs = [
      for (final tab in open.tabs)
        PreviewItem(tab, opener: layout.openedBy[tab]),
      if (picked != null && !open.tabs.contains(picked.tab)) picked,
    ];
    if (tabs.isEmpty) return emit(const PreviewEmpty());
    final shown = picked?.tab ?? open.active;
    emit(
      PreviewOpen(
        tabs: tabs,
        shown: tabs.firstWhere((t) => t.tab == shown, orElse: () => tabs.last),
        count: open.tabs.length,
      ),
    );
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}

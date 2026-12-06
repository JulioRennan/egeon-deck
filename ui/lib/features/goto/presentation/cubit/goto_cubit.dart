import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../chat/domain/errors/chat_error.dart';
import '../../domain/entities/goto_catalog.dart';
import '../../domain/entities/goto_section.dart';
import '../../domain/errors/goto_error.dart';
import '../../domain/usecase/open_goto_entry.dart';
import '../../domain/usecase/watch_goto.dart';

part 'goto_state.dart';

/// A paleta "Ir para…" aberta: o que se busca e qual linha está escolhida.
/// Vive enquanto ela está na tela e é dona da assinatura do catálogo.
class GotoCubit extends Cubit<GotoState> {
  GotoCubit({required WatchGoto watch, required this._open})
    : super(const GotoLoading()) {
    _subscription = watch(searched: _searched.stream)
        // Uma falha do feed ou de um chat não derruba a paleta: o próximo
        // estado do core a corrige.
        .handleError(
          (_) {},
          test: (error) => error is GotoError || error is ChatError,
        )
        .listen(_onCatalog);
  }

  final OpenGotoEntry _open;
  StreamSubscription<GotoCatalog>? _subscription;
  final _searched = StreamController<void>();
  GotoCatalog? _catalog;
  var _query = '';

  /// As setas já andaram desde a última busca.
  var _moved = false;

  void _onCatalog(GotoCatalog catalog) {
    _catalog = catalog;
    _show(keep: _chosen?.id);
  }

  /// Texto novo na busca: a escolha volta à primeira linha.
  void search(String query) {
    if (query == _query) return;
    _query = query;
    _moved = false;
    if (query.trim().isNotEmpty) _searched.add(null);
    _show();
  }

  GotoEntry? get _chosen => switch (state) {
    GotoListing(:final chosen) => chosen,
    _ => null,
  };

  /// [keep] é a linha que estava escolhida: uma thread que chega pode pôr
  /// linhas acima dela, e a escolha vai junto. Quem não andou com as setas
  /// fica na primeira.
  void _show({String? keep}) {
    final catalog = _catalog;
    if (catalog == null) return;
    final sections = catalog.sections(_query);
    if (sections.isEmpty) {
      emit(const GotoNoMatch());
      return;
    }
    final listing = GotoListing(sections);
    final at = _moved ? listing.entries.indexWhere((e) => e.id == keep) : -1;
    emit(at < 0 ? listing : GotoListing(sections, selected: at));
  }

  /// ↑ e ↓: dá a volta nas pontas.
  void move(int by) {
    final current = state;
    if (current is! GotoListing) return;
    _select(current, (current.selected + by) % current.entries.length);
  }

  /// ⌥↑ e ⌥↓: anda só pelas conversas, pulando as bancadas.
  void moveConversation(int by) {
    final current = state;
    if (current is! GotoListing) return;
    final count = current.entries.length;
    for (var step = 1; step <= count; step++) {
      final at = (current.selected + by * step) % count;
      if (current.entries[at] is GotoRoomEntry) {
        _select(current, at);
        return;
      }
    }
  }

  void _select(GotoListing listing, int at) {
    _moved = true;
    emit(GotoListing(listing.sections, selected: at));
  }

  /// ⌘1…⌘9: a bancada de número [key] no trilho, mesmo filtrada da lista.
  GotoEntry? entryAtKey(int key) => switch (_catalog?.atKey(key)) {
    null => null,
    final bench => GotoBenchEntry(bench),
  };

  /// Gesto é "mande e siga": a paleta já fechou, e o que vale é o estado que o
  /// core devolve.
  void open(GotoEntry entry) => unawaited(
    _open(entry).catchError((_) {}, test: (error) => error is GotoError),
  );

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    unawaited(_searched.close());
    return super.close();
  }
}

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/entities/message_quote.dart';
import '../../../../core/domain/repository/file_quotes.dart';

/// Os chips `cart.ts:14–16` do composer de uma bancada: segue a caixa de
/// citações e entrega as que vão com a mensagem.
class ChatFileQuotesCubit extends Cubit<List<MessageQuote>> {
  ChatFileQuotesCubit({required this.workbenchId, required this._quotes})
    : super(_quotes.of(workbenchId)) {
    _subscription = _quotes.changes
        .where((wb) => wb == workbenchId)
        .listen((_) => emit(_quotes.of(workbenchId)));
  }

  final String workbenchId;
  final FileQuotes _quotes;
  StreamSubscription<String>? _subscription;

  void remove(MessageQuote quote) => _quotes.remove(workbenchId, quote);

  List<MessageQuote> take() => _quotes.take(workbenchId);

  /// Os chips de uma mensagem que não foi voltam ao composer.
  void restore(List<MessageQuote> quotes) {
    for (final quote in quotes) {
      _quotes.add(workbenchId, quote);
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}

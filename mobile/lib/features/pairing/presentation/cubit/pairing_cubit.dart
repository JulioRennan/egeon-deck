import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/entities/paired_computer.dart';
import '../../../../core/domain/entities/pairing_code.dart';
import '../../../../core/domain/errors/remote_trouble.dart';
import '../../domain/pair_with_computer.dart';

sealed class PairingState {
  const PairingState();
}

/// À espera de um código; [trouble] é por que o último não serviu.
final class PairingReady extends PairingState {
  const PairingReady({this.trouble, this.notACode = false});

  final RemoteTrouble? trouble;

  /// O que se leu ou colou não é um código do Egeon.
  final bool notACode;

  /// O código ainda serve: o que falhou foi o caminho até o computador.
  bool get canRetry => switch (trouble) {
    RemoteTrouble.offline ||
    RemoteTrouble.away ||
    RemoteTrouble.relayFull => true,
    _ => false,
  };
}

/// O link veio de fora do app: quem o abriu confirma antes.
final class PairingOffered extends PairingState {
  const PairingOffered(this.code);

  final PairingCode code;
}

final class PairingConnecting extends PairingState {
  const PairingConnecting();
}

/// Falta alguém aceitar na tela do computador.
final class PairingAsking extends PairingState {
  const PairingAsking(this.computer);

  final String computer;
}

final class PairingDone extends PairingState {
  const PairingDone(this.computer);

  final PairedComputer computer;
}

class PairingCubit extends Cubit<PairingState> {
  PairingCubit(this._pair) : super(const PairingReady());

  final PairWithComputer _pair;
  String? _seen;

  /// A câmera relê o código que continua na frente dela: sem lembrar do último,
  /// cada falha recomeçaria na hora e a tela piscaria sem parar.
  Future<void> see(String text) async {
    if (state is! PairingReady || text == _seen) return;
    _seen = text;
    await use(text);
  }

  Future<void> retry() async {
    if (_seen case final seen?) await use(seen);
  }

  /// Um código lido ou colado: a pessoa acabou de o buscar.
  Future<void> use(String text) async {
    if (state is! PairingReady) return;
    final code = PairingCode.tryParse(text);
    if (code == null) {
      emit(const PairingReady(notACode: true));
      return;
    }
    await _run(code);
  }

  /// Um link aberto de outro app.
  void offer(String link) {
    if (state is! PairingReady) return;
    final code = PairingCode.tryParse(link);
    if (code != null) emit(PairingOffered(code));
  }

  void decline() => emit(const PairingReady());

  Future<void> accept() async {
    if (state case PairingOffered(:final code)) await _run(code);
  }

  Future<void> _run(PairingCode code) async {
    emit(const PairingConnecting());
    try {
      final computer = await _pair(
        code,
        onAsking: (name) {
          if (!isClosed) emit(PairingAsking(name));
        },
      );
      if (!isClosed) emit(PairingDone(computer));
    } on RemoteTrouble catch (trouble) {
      if (!isClosed) emit(PairingReady(trouble: trouble));
    }
  }
}

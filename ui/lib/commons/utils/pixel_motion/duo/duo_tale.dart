import 'duo_scene.dart';

/// Desenha um quadro do ato: [t] vai de 0 a 1 e [i] conta os quadros dele.
typedef DuoAct = void Function(DuoScene k, double t, int i);

/// O roteiro de uma história: os atos na ordem em que passam.
class DuoReel {
  final _acts = <(int, DuoAct)>[];

  int get frames => _acts.fold(0, (sum, act) => sum + act.$1);

  void act(int frames, DuoAct draw) => _acts.add((frames, draw));

  void paint(DuoScene k, int frame) {
    var i = frame;
    for (final (long, draw) in _acts) {
      if (i < long) return draw(k, long == 1 ? 1 : i / (long - 1), i);
      i -= long;
    }
  }

  /// Guarda o que ele segura e sobe o balcão; [also] entra junto. ([x], [y]) é
  /// onde a história o deixa sentado.
  void open([void Function(DuoScene k)? also, num y = 0, num x = 0]) =>
      act(10, (k, t, i) {
        k
          ..me(x: x * ease(t), y: y * ease(t), held: 1 - ease(t), still: true)
          ..counter(ease(t));
        also?.call(k);
      });

  /// O contrário de [open]: termina na pose do retrato, para emendar.
  void close([void Function(DuoScene k)? also, num y = 0, num x = 0]) =>
      act(12, (k, t, i) {
        final up = ease((t * 12 - 1) / 9);
        k
          ..me(
            x: x * (1 - up),
            y: y * (1 - up),
            held: up,
            still: true,
            eyes: i < 9 ? DuoEyes.happy : DuoEyes.open,
          )
          ..counter(1 - up);
        also?.call(k);
      });
}

/// Uma história que só um bicho faz, quando está parado há um tempo. Começa e
/// termina na pose do retrato, para emendar com a cena de antes e a de depois.
class DuoTale {
  DuoTale(this.id, this.name, this.line, void Function(DuoReel r) write) {
    write(_reel);
  }

  static const step = Duration(milliseconds: 100);

  final String id, name, line;

  final _reel = DuoReel();

  late final int frames = _reel.frames;

  /// [beat] deixa a respiração andar com a história parada no mesmo quadro.
  void paint(DuoScene k, int frame, {int? beat}) {
    k
      ..frame = beat ?? frame
      ..sink = 0
      ..stage.clear();
    _reel.paint(k, frame % frames);
  }
}

/// Um cacoete do bicho: para a cena num quadro calmo, passa por
/// cima da pose e devolve a cena no mesmo lugar.
class DuoQuirk {
  const DuoQuirk(this.id, this.name, this.line, this.mood, this.draw);

  static const frames = 64;

  final String id, name, line;
  final DuoMood Function(DuoScene k, int i) mood;
  final void Function(DuoScene k, int i) draw;

  void over(DuoScene k, int i, void Function() scene) {
    k.mood = mood(k, i);
    scene();
    draw(k, i);
    k.mood = null;
  }
}

/// O que é só de um bicho: a mania e as histórias que nenhum outro faz.
class DuoNature {
  const DuoNature(this.quirk, this.tales);

  final DuoQuirk quirk;
  final List<DuoTale> tales;
}

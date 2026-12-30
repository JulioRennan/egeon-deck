import 'dart:math';
import 'dart:typed_data';

/// Uma caixa no PNG: esquerda, topo, direita e pé, os dois últimos de fora.
typedef PixelBox = (int, int, int, int);

/// Um traço grosso: de um ponto a outro, com o raio. Pontos iguais, um disco.
typedef PixelStroke = (int, int, int, int, int);

/// O ofício: decide a história que ele conta trabalhando. Cada retrato tem a sua.
enum Craft {
  /// Martelo: bate a lâmina na bigorna, confere e volta a bater.
  strike,

  /// Cinzel e picareta: abre a pedra até achar o que há nela.
  carve,

  /// Chave: aperta o cano que vaza.
  wrench,

  /// Engrenagem: põe na máquina, que engasga antes de andar.
  spin,

  /// Varinha, cajado e ramo: desenha no ar e invoca um familiar.
  wand,

  /// Frasco: mistura no caldeirão, prova e acerta a receita.
  brew,

  /// Esfera: abre uma visão atrás dele.
  orb,

  /// Astrolábio: liga as estrelas numa constelação.
  chart,

  /// Cubo: projeta um painel, acha o erro e conserta.
  hologram,

  /// Gemas: malabares.
  juggle,

  /// Pincel: pinta um quadro.
  paint,

  /// Pena: escreve, amassa, recomeça.
  write,

  /// Carretel: tricota, embola, termina o cachecol.
  knit,

  /// Câmera: enquadra, dispara e revela.
  photo,

  /// Batuta: rege até as flores.
  baton,

  /// Viola e alaúde: afina, toca, e um passarinho vem ouvir.
  strum,

  /// Mapa: abre, segue a rota e acha o xis.
  map,

  /// Pergaminho com selo: confere linha por linha e carimba.
  review,

  /// Livro: entra na história.
  read,

  /// Lente: segue as pegadas.
  inspect,

  /// Lanterna: descobre quem mexe na moita.
  patrol,

  /// Relógio: a mola pula, ele conserta.
  clock,

  /// Balança: pesa os dois lados e bate o martelo.
  weigh,

  /// Slime: engole o que cai e se divide.
  gulp,

  /// Caranguejo: castelo de areia, até a onda.
  castle,

  /// Água-viva: nada entre bolhas e peixes.
  swim,

  /// Besouro: rola a bola até ela virar ouro.
  roll,

  /// Cogumelo: solta esporos, e nascem outros.
  sprout,

  /// Dragãozinho: tenta acender a vela.
  flame,

  /// Fantasminha: some e faz as coisas voarem.
  haunt,

  /// Nuvem: chove na muda até dar flor.
  rain,

  /// Mago ancião: tira tudo da cartola, menos o coelho.
  hat,

  /// Mago das estrelas: devolve ao céu as que caíram.
  starfall,

  /// Druida: faz crescer uma árvore.
  grow,

  /// Mago da tempestade: a nuvem cresce demais.
  storm,

  /// Feiticeira: congela a rosa, e dela sai uma borboleta.
  frost,

  /// Feiticeira de tranças: a pata que mora no portal.
  portal,

  /// Golem: vira poleiro, e o ovo choca no ombro dele.
  nest,

  /// Escultor de locs: o gato de pedra que acorda.
  sculpt,

  /// Escultor: tira pedra demais, e sobra um peão.
  whittle,

  /// Regente de cabelo comprido: um coral de passarinhos.
  choir,

  /// Regente: briga com o metrônomo.
  metronome,

  /// Pintora da paleta: pinta a estátua, e ela voa.
  tint,

  /// Pintora afro: o muro atrás dela.
  mural,

  /// Alquimista: mistura até explodir, e acha o ouro.
  mix,

  /// Violeiro: fogueira, estrelas e um sapo cantor.
  campfire,

  /// Gato batedor: a borboleta em cima do mapa.
  chase,

  /// Ferreiro de tranças: forja e tempera no barril.
  quench,

  /// Inventora de turbante: monta um robô.
  robot,

  /// Gnomo da lupa: um caracol tímido.
  snail,

  /// Leitora de cachos: o mar sai do livro.
  voyage,

  /// Mecânica: a roda que foge.
  wheel,

  /// Operador de barba: lança um foguete.
  launch,

  /// Patrulheiro: os vaga-lumes.
  fireflies,

  /// Ilustradora: a flor sai do papel.
  bloom,

  /// Revisora: a pilha e o vento.
  stack,

  /// Quem não tem marcação: quica com luzes em volta.
  conjure,
}

/// O que o motor sabe de um desenho além dos pixels.
class SpriteRig {
  const SpriteRig({
    this.eyes = const [],
    this.craft = Craft.conjure,
    this.tool,
    this.grip,
    this.shapes = const [],
  });

  final List<PixelBox> eyes;

  final Craft craft;

  /// A ponta do que ele tem na mão: de onde saem as faíscas.
  final (int, int)? tool;

  /// Onde a ferramenta gira: a mão, ou o centro do que roda sozinho.
  final (int, int)? grip;

  /// O recorte da ferramenta com a mão.
  final List<PixelStroke> shapes;

  /// Se o ponto está no recorte, com [grow] pixels de folga.
  bool holds(int x, int y, {int grow = 0}) => shapes.any((s) {
    final (ax, ay, bx, by, radius) = s;
    final r = radius + grow;
    final dx = bx - ax, dy = by - ay;
    final length = dx * dx + dy * dy;
    final t = length == 0
        ? 0.0
        : (((x - ax) * dx + (y - ay) * dy) / length).clamp(0.0, 1.0);
    final ex = x - ax - dx * t, ey = y - ay - dy * t;
    return ex * ex + ey * ey <= r * r;
  });
}

/// Um PNG de 128×128 já em pixels, RGBA com o alfa multiplicado (o `rawRgba`
/// do Flutter).
class PixelSprite {
  PixelSprite(this.rgba, {this.rig = const SpriteRig()})
    : assert(rgba.length == size * size * 4) {
    var top = size, bottom = 0, left = size, right = 0;
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if (rgba[(y * size + x) * 4 + 3] < 32) continue;
        top = min(top, y);
        bottom = max(bottom, y + 1);
        left = min(left, x);
        right = max(right, x + 1);
      }
    }
    box = bottom == 0 ? (0, 0, size, size) : (left, top, right, bottom);
  }

  static const size = 128;

  final Uint8List rgba;
  final SpriteRig rig;

  /// Onde o desenho de fato está: ele encolhe e pula a partir do pé.
  late final PixelBox box;

  /// A ferramenta sozinha, e o corpo sem ela.
  late final (Uint8List tool, Uint8List body) layers = _split();

  (Uint8List, Uint8List) _split() {
    if (rig.shapes.isEmpty) return (Uint8List(rgba.length), rgba);
    final tool = Uint8List(rgba.length);
    final body = Uint8List.fromList(rgba);
    final open = List.filled(size * size, false);
    final edge = <int>[];
    for (var i = 0; i < open.length; i++) {
      final (x, y) = (i % size, i ~/ size);
      if (rig.holds(x, y, grow: 1)) {
        tool.setRange(i * 4, i * 4 + 4, rgba, i * 4);
      }
      // O buraco é maior que a peça: o contorno suavizado que sobrasse viraria
      // uma segunda ferramenta, parada no lugar.
      if (rig.holds(x, y, grow: 4)) {
        open[i] = true;
      } else if (y < box.$4) {
        // O vazio abaixo do pé não entra: a mão que sobe abriria um buraco nele.
        edge.add(i);
      }
    }
    // O que a ferramenta tapava vira o que está mais perto: roupa por dentro,
    // vazio por fora. A fila cresce enquanto o buraco fecha.
    for (var at = 0; at < edge.length; at++) {
      final i = edge[at];
      final x = i % size;
      for (final next in [
        if (x > 0) i - 1,
        if (x < size - 1) i + 1,
        if (i >= size) i - size,
        if (i < size * (size - 1)) i + size,
      ]) {
        if (!open[next]) continue;
        open[next] = false;
        body.setRange(next * 4, next * 4 + 4, body, i * 4);
        edge.add(next);
      }
    }
    return (tool, body);
  }
}

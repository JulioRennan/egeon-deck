import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart';

import 'icon_data.dart';
import 'svg_path.dart';

/// Os quatro tamanhos de ícone do app; quantos pixels tem cada um diz o
/// `icons.json`.
enum EgIconSize {
  xs,
  sm,
  md,
  lg;

  double get px => EgIconSet.current.sizeOf(this).px;
}

/// Um desenho pronto para pintar: o contorno na grade e quanto o traço dele
/// engrossa.
typedef EgIconShape = ({Path path, double weight});

/// Os ícones do app inteiro, lidos de um arquivo só (decisão 139): os desenhos,
/// o arredondamento dos cantos, os tamanhos e o traço de cada um. Trocar o
/// arquivo troca tudo.
class EgIconSet {
  EgIconSet._({
    required this.grid,
    required this.corner,
    required this.bold,
    required this._sizes,
    required this._shapes,
  });

  static const asset = 'packages/egeon_ds/assets/icons/icons.json';

  /// O lado da grade dos desenhos.
  final double grid;

  /// O raio, na unidade da grade, de todo canto entre duas retas.
  final double corner;

  /// Quanto engrossa o traço das marcas pequenas (o check das caixas).
  final double bold;

  final Map<EgIconSize, ({double px, double stroke})> _sizes;
  final Map<String, EgIconShape> _shapes;

  static EgIconSet? _current;

  /// O conjunto em uso; nulo no app que ainda não o carrega, que fica com os
  /// desenhos de antes.
  static EgIconSet? get loaded => _current;

  /// O conjunto em uso. Só vale depois do [load].
  static EgIconSet get current =>
      _current ??
      (throw StateError('EgIconSet.load() antes do primeiro ícone'));

  /// Lê o conjunto do app; com [custom] (o `icons.json` da pasta de dados),
  /// aplica por cima o que ele traz. Um arquivo que não abre não derruba o
  /// app: fica o de fábrica, e [onInvalid] recebe o motivo.
  static Future<void> load({
    AssetBundle? bundle,
    String? custom,
    void Function(Object error)? onInvalid,
  }) async => use(
    await (bundle ?? rootBundle).loadString(asset),
    custom: custom,
    onInvalid: onInvalid,
  );

  /// O mesmo que [load], com o conteúdo já lido.
  static void use(
    String source, {
    String? custom,
    void Function(Object error)? onInvalid,
  }) {
    final base = jsonDecode(source) as Map<String, Object?>;
    _current = EgIconSet._fromMap(base);
    if (custom == null) return;
    try {
      _current = EgIconSet._fromMap(
        _merged(base, jsonDecode(custom) as Map<String, Object?>),
      );
    } on Object catch (error) {
      onInvalid?.call(error);
    }
  }

  static Map<String, Object?> _merged(
    Map<String, Object?> base,
    Map<String, Object?> over,
  ) => {
    ...base,
    for (final MapEntry(:key, :value) in over.entries)
      key: switch ((base[key], value)) {
        (final Map<String, Object?> a, final Map<String, Object?> b) => {
          ...a,
          ...b,
        },
        _ => value,
      },
  };

  factory EgIconSet._fromMap(Map<String, Object?> map) {
    final corner = _positive(map['corner'], 'corner', zero: true);
    final sizes = map['sizes']! as Map<String, Object?>;
    return EgIconSet._(
      grid: _positive(map['grid'], 'grid'),
      corner: corner,
      bold: _positive(map['bold'], 'bold'),
      sizes: {
        for (final size in EgIconSize.values)
          size: switch (sizes[size.name]) {
            {'px': final Object? px, 'stroke': final Object? stroke} => (
              px: _positive(px, '${size.name}.px'),
              stroke: _positive(stroke, '${size.name}.stroke'),
            ),
            _ => throw FormatException('tamanho sem px e stroke: ${size.name}'),
          },
      },
      shapes: {
        for (final MapEntry(:key, :value)
            in (map['icons']! as Map<String, Object?>).entries)
          key: switch (value) {
            final String d => (
              path: parseSvgPath(d, corner: corner),
              weight: 1,
            ),
            {'d': final String d, 'weight': final Object? weight} => (
              path: parseSvgPath(d, corner: corner),
              weight: _positive(weight, '$key.weight'),
            ),
            _ => throw FormatException('ícone sem caminho: $key'),
          },
      },
    );
  }

  static double _positive(Object? value, String name, {bool zero = false}) {
    if (value is num && value.isFinite && (value > 0 || zero && value == 0)) {
      return value.toDouble();
    }
    throw FormatException('número inválido em $name: $value');
  }

  Iterable<String> get names => _shapes.keys;

  ({double px, double stroke}) sizeOf(EgIconSize size) => _sizes[size]!;

  EgIconShape? shapeOf(EgIconData icon) => _shapes[icon.name];

  /// O traço, em pixels, de um ícone de [px]: o do tamanho mais próximo por
  /// baixo. Fora da faixa ele acompanha o desenho, mais devagar para cima, para
  /// um ícone de ilustração não ficar pesado.
  double strokeFor(double px) {
    final least = sizeOf(EgIconSize.values.first);
    final most = sizeOf(EgIconSize.values.last);
    if (px < least.px) return least.stroke * px / least.px;
    if (px > most.px) return most.stroke * math.sqrt(px / most.px);
    return _sizes.values.where((s) => s.px <= px).last.stroke;
  }
}

import 'dart:math' as math;
import 'dart:ui';

import '../../../../core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';

/// De onde sai o template que se abre no modo canvas (decisão 117).
sealed class TemplateSource {
  const TemplateSource();
}

/// Um vazio, para montar do zero.
final class BlankTemplate extends TemplateSource {
  const BlankTemplate();
}

final class SavedTemplate extends TemplateSource {
  const SavedTemplate(this.name);

  final String name;
}

/// A cópia do canvas de uma bancada.
final class BenchCopy extends TemplateSource {
  const BenchCopy(this.workbenchId);

  final String workbenchId;
}

/// O que ficou gravado, ou o nome que já é de outro ([exists]): aí nada foi.
typedef TemplateSaved = ({String name, bool exists});

/// O tópico `template/<id>`: o template aberto, inteiro a cada mudança.
class TemplateBoard {
  const TemplateBoard({
    this.name = '',
    this.origin,
    this.dirty = false,
    this.nodes = const [],
    this.links = const [],
  });

  factory TemplateBoard.fromMap(Map<String, Object?> map) {
    final head = map['template']! as Map<String, Object?>;
    return TemplateBoard(
      name: head['name'] as String? ?? '',
      origin: head['origin'] as String?,
      dirty: head['dirty'] as bool? ?? false,
      nodes: [
        for (final n in (map['nodes'] as List<Object?>? ?? const []))
          TemplateNode.fromMap(n! as Map<String, Object?>),
      ],
      links: [
        for (final l in (map['links'] as List<Object?>? ?? const []))
          EdgeLink.fromMap(l! as Map<String, Object?>),
      ],
    );
  }

  /// Vazio enquanto não tem nome.
  final String name;

  /// O template salvo que se edita; nulo, salvar cria um.
  final String? origin;

  /// Há o que salvar.
  final bool dirty;
  final List<TemplateNode> nodes;
  final List<EdgeLink> links;

  /// Como a lista da biblioteca o mostra: para a miniatura.
  BenchTemplate get summary {
    int count(NodeKind kind) => nodes.where((n) => n.kind == kind).length;
    return BenchTemplate(
      name: name,
      nodes: nodes.length,
      agents: count(NodeKind.agent),
      shells: count(NodeKind.shell),
      links: links,
      cards: [
        for (final n in nodes)
          if (n.kind == NodeKind.agent || n.kind == NodeKind.shell)
            TemplateCard(
              id: n.id,
              kind: n.kind,
              avatar: n.avatar,
              color: n.color,
              frame: n.frame,
            ),
      ],
    );
  }
}

/// Um nó do template: o que o terminal vai ser, sem processo nenhum.
class TemplateNode {
  const TemplateNode({
    required this.id,
    required this.kind,
    required this.frame,
    this.cli,
    this.cliName,
    this.avatar,
    this.color,
    this.description,
    this.role,
    this.rules,
    this.model,
    this.command,
    this.folder,
    this.url,
    this.port = false,
    this.linkable = const [],
  });

  factory TemplateNode.fromMap(Map<String, Object?> map) {
    final frame = map['frame'] as Map<String, Object?>? ?? const {};
    double at(String key) => (frame[key] as num? ?? 0).toDouble();
    return TemplateNode(
      id: map['id']! as String,
      kind: NodeKind.fromWire(map['type']),
      frame: Rect.fromLTWH(at('x'), at('y'), at('w'), at('h')),
      cli: map['agent'] as String?,
      cliName: map['cli_name'] as String?,
      avatar: map['avatar'] as String?,
      color: map['color'] as String?,
      description: map['description'] as String?,
      role: map['role'] as String?,
      rules: map['rules'] as String?,
      model: map['model'] as String?,
      command: map['cmd'] as String?,
      folder: map['cwd'] as String?,
      url: map['url'] as String?,
      port: map['port'] as bool? ?? false,
      linkable: [
        for (final id in (map['linkable'] as List<Object?>? ?? const []))
          id! as String,
      ],
    );
  }

  final String id;
  final NodeKind kind;

  /// O lugar e o tamanho que o terminal vai ter na bancada.
  final Rect frame;

  final String? cli;
  final String? cliName;
  final String? avatar;
  final String? color;
  final String? description;
  final String? role;
  final String? rules;
  final String? model;
  final String? command;

  /// A pasta, como o nó a guarda; nula, a da bancada.
  final String? folder;
  final String? url;

  /// Tem de onde puxar ligação, e com quem dá para ligar: o core decide.
  final bool port;
  final List<String> linkable;
}

/// A planta: o canvas do template mostra os terminais em cards compactos, com
/// as distâncias da bancada encolhidas na mesma medida. O lugar e o tamanho de
/// verdade ficam no core; aqui só se converte.
abstract final class TemplateScale {
  /// Quantas vezes a bancada é maior que a planta: o terminal de 720 cabe num
  /// card de 280.
  static const factor = 720 / 280;

  /// A folga em volta da planta. A vista não passa da borda do documento: sem
  /// ela, um template montado no canto abriria embaixo da faixa de cima.
  static const room = Offset(4000, 4000);

  /// O tamanho de um terminal novo na bancada.
  static const fresh = Size(720, 460);

  static const _agent = Size(280, 166);
  static const _line = Size(220, 64);

  /// O tamanho do card compacto, sem encolher.
  static Size card(NodeKind kind) => kind == NodeKind.agent ? _agent : _line;

  /// Onde o card de um nó aparece. Num terminal menor que o comum o card
  /// encolhe, para não cobrir o vizinho.
  static Rect shown(NodeKind kind, Rect frame) {
    final size = card(kind);
    final space = frame.size / factor;
    final fit = math.min(
      1.0,
      math.min(space.width / size.width, space.height / size.height),
    );
    return frame.topLeft / factor + room & size * fit;
  }

  /// O lugar na bancada de um nó cujo card foi de [shown] para [corner].
  static Rect moved(Rect frame, Rect shown, Offset corner) {
    final step = (corner - shown.topLeft) * factor;
    return frame.shift(
      Offset(step.dx.roundToDouble(), step.dy.roundToDouble()),
    );
  }

  /// O terminal novo cujo card nasce em [corner].
  static Rect placed(Offset corner) {
    final at = (corner - room) * factor;
    return Offset(at.dx.roundToDouble(), at.dy.roundToDouble()) & fresh;
  }

  /// O primeiro lugar livre a partir de [corner], descendo, para um card de
  /// [size] que ninguém disse onde pôr.
  static Offset free(Offset corner, Size size, Iterable<Rect> taken) {
    const gap = 24.0;
    var at = corner;
    while (true) {
      final spot = (at & size).inflate(gap / 2);
      final hit = taken.where(spot.overlaps);
      if (hit.isEmpty) return at;
      at = Offset(at.dx, hit.map((r) => r.bottom).reduce(math.max) + gap);
    }
  }
}

import '../../../../core/domain/entities/activity_summary.dart';
import '../../../../core/domain/entities/organization.dart';

/// Uma bancada como a paleta "Ir para…" a lista.
class GotoBench {
  const GotoBench({
    required this.id,
    required this.name,
    this.project,
    this.color,
    this.live = false,
    this.current = false,
    this.key,
    this.activity = ActivitySummary.none,
  });

  final String id;
  final String name;

  /// O nome do projeto; ausente quando ela é órfã.
  final String? project;
  final String? color;

  /// De pé: tem terminais rodando.
  final bool live;

  /// A bancada na tela.
  final bool current;

  /// A posição dela no trilho (a primeira é 1): é o número do atalho. Ausente,
  /// ela não está no trilho.
  final int? key;
  final ActivitySummary activity;

  /// O que a lista mostra sem busca: o que está de pé e a que está na tela.
  bool get isUp => live || current;

  /// As do trilho primeiro, na ordem dele (a do atalho de número); depois as
  /// outras, na ordem do core. A que está saindo não se oferece.
  static List<GotoBench> listOf(Organization org) {
    final keys = <String, int>{};
    for (final a in org.active) {
      if (org.bench(a.workbench) != null) {
        keys.putIfAbsent(a.workbench, () => keys.length + 1);
      }
    }
    GotoBench bench(OrgBench b) => GotoBench(
      id: b.id,
      name: b.name,
      project: b.project == null ? null : org.project(b.project!)?.name,
      color: b.color,
      live: b.live,
      current: b.tabActive,
      key: keys[b.id],
      activity: b.activity,
    );
    return [
      for (final id in keys.keys)
        if (org.bench(id) case final b? when !b.removing) bench(b),
      for (final b in org.workbenches)
        if (!keys.containsKey(b.id) && !b.removing) bench(b),
    ];
  }
}

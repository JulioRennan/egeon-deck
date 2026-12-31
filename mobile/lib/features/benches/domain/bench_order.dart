import 'package:egeon_client/core/domain/entities/activity_summary.dart';
import 'package:egeon_client/core/domain/entities/organization.dart';

/// As bancadas na ordem do celular: primeiro as que esperam você. No mais, a
/// ordem de recentes do computador.
List<OrgBench> byUrgency(Iterable<OrgBench> benches) {
  final ranked = [
    for (final (i, b) in benches.indexed) (_rank(b.activity), i, b),
  ]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [for (final (_, _, bench) in ranked) bench];
}

/// As de pé, na ordem de recentes que o core dá; as de pé que ele não listou
/// vêm no fim.
List<OrgBench> liveBenches(Organization org) {
  final listed = [
    for (final entry in org.active)
      if (org.bench(entry.workbench) case final bench? when bench.live) bench,
  ];
  final seen = {for (final b in listed) b.id};
  return byUrgency([
    ...listed,
    for (final b in org.workbenches)
      if (b.live && !seen.contains(b.id)) b,
  ]);
}

int _rank(ActivitySummary activity) => switch (activity) {
  ActivitySummary(wantsAttention: true) => 0,
  _ => 1,
};

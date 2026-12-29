import '../../../../core/domain/entities/organization.dart';
import '../../../../core/domain/entities/workbench.dart';
import '../../../../core/domain/entities/workbench_clock.dart';

/// A cortina de "sem acesso à pasta" da bancada.
class AccessLock {
  const AccessLock({required this.text, this.asking = false});

  final String text;

  /// O macOS está perguntando: o texto é o aviso dele, não o nosso.
  final bool asking;

  @override
  bool operator ==(Object other) =>
      other is AccessLock && other.text == text && other.asking == asking;

  @override
  int get hashCode => Object.hash(text, asking);
}

/// Uma bancada à vista: sozinha na janela ou numa das divisões (decisão
/// 102), com as cortinas e a faixa dela.
class ShellDivision {
  const ShellDivision({
    required this.bench,
    this.projectName,
    this.busy,
    this.lock,
    this.banner,
    this.clock,
    this.attention = 0,
  });

  final Workbench bench;

  /// Para a trilha `projeto / bancada`; ausente quando ela é órfã.
  final String? projectName;

  /// Texto do "um instante"; ausente, sem cortina.
  final String? busy;
  final AccessLock? lock;

  /// A faixa laranja sobre o conteúdo; ausente, nenhuma.
  final String? banner;

  /// O cronômetro; ausente até ela ter rodado.
  final WorkbenchClock? clock;

  /// Quantos agentes esperam você: o ponto laranja no ícone do chat fechado.
  final int attention;

  @override
  bool operator ==(Object other) =>
      other is ShellDivision &&
      other.bench == bench &&
      other.projectName == projectName &&
      other.busy == busy &&
      other.lock == lock &&
      other.banner == banner &&
      other.clock == clock &&
      other.attention == attention;

  @override
  int get hashCode =>
      Object.hash(bench, projectName, busy, lock, banner, clock, attention);

  factory ShellDivision.of(Organization org, OrgBench b) => ShellDivision(
    bench: Workbench(
      id: b.id,
      name: b.name,
      path: b.path,
      project: b.project == null ? null : org.project(b.project!)?.name,
      color: b.color,
      view: b.view,
      template: b.template,
      autoName: b.autoName,
      panels: b.panels,
    ),
    projectName: b.project == null ? null : org.project(b.project!)?.name,
    busy: b.busy,
    banner: b.banner,
    clock: b.clock,
    lock: b.access == null ? null : AccessLock(text: b.access!.message),
    attention: b.activity.attention,
  );
}

/// O que o core diz da casca agora: a bancada em foco com as cortinas dela
/// e, na janela dividida, todas as divisões.
class ShellSnapshot {
  const ShellSnapshot({
    this.bench,
    this.busy,
    this.lock,
    this.banner,
    this.clock,
    this.projectName,
    this.attention = 0,
    this.openBenchIds = const {},
    this.badge = 0,
    this.splitDivisions = const [],
  });

  /// A bancada em foco (a da aba ativa).
  final Workbench? bench;

  /// Texto do "um instante"; ausente, sem cortina.
  final String? busy;
  final AccessLock? lock;

  /// A faixa laranja sobre o conteúdo; ausente, nenhuma.
  final String? banner;

  /// O cronômetro da bancada em foco; ausente até ela ter rodado.
  final WorkbenchClock? clock;

  /// O projeto da bancada em foco, para a trilha `projeto / bancada`;
  /// ausente quando ela é órfã.
  final String? projectName;

  /// Quantos agentes da bancada em foco esperam você.
  final int attention;

  /// As bancadas com aba aberta: para onde o voltar e o avançar ainda podem ir.
  final Set<String> openBenchIds;

  /// O número do ícone do app, contado pelo core (decisão 92).
  final int badge;

  /// As divisões da janela dividida (decisão 102); vazia, uma bancada só.
  final List<ShellDivision> splitDivisions;

  // Por valor: a árvore chega a cada mudança de qualquer bancada, e a casca
  // só reconstrói quando o que ela mostra mudou.
  @override
  bool operator ==(Object other) =>
      other is ShellSnapshot &&
      other.bench == bench &&
      other.busy == busy &&
      other.lock == lock &&
      other.banner == banner &&
      other.clock == clock &&
      other.projectName == projectName &&
      other.attention == attention &&
      other.badge == badge &&
      other.openBenchIds.length == openBenchIds.length &&
      other.openBenchIds.containsAll(openBenchIds) &&
      _sameDivisions(other.splitDivisions, splitDivisions);

  @override
  int get hashCode => Object.hash(
    bench,
    busy,
    lock,
    banner,
    clock,
    projectName,
    attention,
    badge,
    Object.hashAllUnordered(openBenchIds),
    Object.hashAll(splitDivisions),
  );

  static bool _sameDivisions(List<ShellDivision> a, List<ShellDivision> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// A janela está dividida em mais de uma bancada.
  bool get split => splitDivisions.length > 1;

  String? get focusId => bench?.id;

  /// As bancadas à vista, da esquerda para a direita.
  List<ShellDivision> get divisions => split
      ? splitDivisions
      : [
          if (bench case final bench?)
            ShellDivision(
              bench: bench,
              projectName: projectName,
              busy: busy,
              lock: lock,
              banner: banner,
              clock: clock,
              attention: attention,
            ),
        ];

  ShellDivision? get focused {
    for (final d in divisions) {
      if (d.bench.id == focusId) return d;
    }
    return null;
  }

  /// A bancada na tela é a da aba ativa; dividida, as da divisão, com a
  /// ativa em foco. As cortinas e a faixa vêm do core, com o texto pronto.
  factory ShellSnapshot.fromOrganization(Organization org) {
    final active = org.activeBench;
    final focused = active == null ? null : ShellDivision.of(org, active);
    return ShellSnapshot(
      bench: focused?.bench,
      projectName: focused?.projectName,
      busy: focused?.busy,
      banner: focused?.banner,
      clock: focused?.clock,
      lock: focused?.lock,
      attention: focused?.attention ?? 0,
      openBenchIds: {for (final t in org.openTabs) t.id},
      badge: org.badge,
      splitDivisions: [
        for (final id in org.split)
          if (org.bench(id) case final b?) ShellDivision.of(org, b),
      ],
    );
  }
}

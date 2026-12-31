import 'package:egeon_deck/core/domain/entities/activity_summary.dart';
import 'package:egeon_deck/core/domain/entities/organization.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_errand.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_line.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_profile.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_routine.dart';

/// Um Duo de teste, com só o que o caso precisa dizer.
Duo duoWith({
  String id = 'egeon',
  String name = 'Egeon',
  DuoDoing doing = DuoDoing.idle,
  String? about,
  bool held = false,
  bool thinking = false,
  List<DuoJob> jobs = const [],
  List<DuoLine> lines = const [],
  List<DuoFact> memory = const [],
  List<DuoRoutine> routines = const [],
  int limit = DuoProfile.defaultLimit,
  List<String> projects = const ['p1'],
  List<DuoErrand> errands = const [],
  DuoShowing? showing,
}) => Duo(
  profile: DuoProfile(
    id: id,
    name: name,
    face: 'dragao',
    projects: projects,
    limit: limit,
  ),
  doing: doing,
  about: about,
  held: held,
  thinking: thinking,
  waiting: jobs.where((j) => j.state.waitsYou).length,
  queued: jobs.where((j) => j.state == DuoJobState.queued).length,
  jobs: jobs,
  lines: lines,
  memory: memory,
  routines: routines,
  errands: errands,
  showing: showing,
);

DuoJob jobWith(
  String id, {
  String? title,
  DuoJobState state = DuoJobState.working,
  List<DuoItem> items = const [],
  String? workbench,
  String? question,
  String? notice,
  DuoDelivery? delivery,
  DuoWait? waits,
  DuoPause? pause,
  DuoResult? result,
  List<DuoCheck> checks = const [],
  String? kept,
  String? link,
  bool inPlace = false,
  bool apart = false,
  DateTime? closed,
}) => DuoJob(
  id: id,
  title: title ?? id,
  request: 'o pedido',
  project: 'p1',
  state: state,
  done: items.where((i) => i.state == DuoItemState.verified).length,
  total: items.where((i) => i.state != DuoItemState.removed).length,
  items: items,
  workbench: workbench,
  base: 'main',
  question: question,
  notice: notice,
  delivery: delivery,
  waits: waits,
  pause: pause,
  result: result,
  checks: checks,
  kept: kept,
  link: link,
  inPlace: inPlace,
  apart: apart,
  closedAt: closed?.millisecondsSinceEpoch,
);

/// Um item por estado dado, com o texto "item N".
List<DuoItem> itemsIn(List<DuoItemState> states) => [
  for (final (i, state) in states.indexed)
    DuoItem(id: '${i + 1}', text: 'item ${i + 1}', state: state),
];

OrgBench duoBench(
  String id,
  String name, {
  bool active = false,
  ActivitySummary activity = ActivitySummary.none,
}) => OrgBench(
  id: id,
  name: name,
  path: '/w/$id',
  project: 'p1',
  color: 'blue',
  tabActive: active,
  activity: activity,
);

/// O workspace Egeon com o projeto `p1`, as [benches] nele e o `p2` ao lado.
Organization duoOrganization([List<OrgBench> benches = const []]) =>
    Organization(
      workspaces: [
        OrgWorkspace(
          id: 'w1',
          name: 'Jotabyte',
          projects: [
            OrgProject(
              id: 'p1',
              name: 'egeon-deck',
              path: '/w/egeon-deck',
              benches: [for (final b in benches) b.id],
            ),
            const OrgProject(id: 'p2', name: 'site', path: '/w/site'),
            const OrgProject(
              id: 'p3',
              name: 'antigo',
              path: '/w/antigo',
              exists: false,
            ),
          ],
        ),
      ],
      workbenches: benches,
    );

DuoRoutine routineWith(
  String id, {
  String name = 'Issues novas',
  DuoWhen when = const DuoAt(DuoDays.weekdays, '08:00'),
  List<DuoSource> looksAt = const [DuoSource.issuesAndPrs],
  DuoOnFind onFind = DuoOnFind.suggest,
  bool paused = false,
  bool running = false,
  int nextAt = 1798100000000,
  String? last,
  List<DuoRunResult> history = const [],
}) => DuoRoutine(
  id: id,
  form: DuoRoutineForm(
    name: name,
    request: 'Vê se chegou issue nova',
    when: when,
    looksAt: looksAt,
    onFind: onFind,
  ),
  paused: paused,
  running: running,
  nextAt: nextAt,
  last: last,
  history: history,
);

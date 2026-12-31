/// A chave de um ícone. O desenho dela está no `icons.json` (`EgIconSet`).
class EgIconData {
  const EgIconData(this.name);

  final String name;
}

/// Os ícones do app, pelo nome no `icons.json`. Ícone novo entra aqui e lá.
abstract final class EgIcons {
  static const x = EgIconData('x');
  static const plus = EgIconData('plus');
  static const minus = EgIconData('minus');
  static const check = EgIconData('check');
  static const chevronDown = EgIconData('chevron-down');
  static const chevronRight = EgIconData('chevron-right');
  static const chevronUp = EgIconData('chevron-up');
  static const terminal = EgIconData('terminal');
  static const globe = EgIconData('globe');
  static const queue = EgIconData('queue');
  static const agent = EgIconData('agent');

  /// A lupa: Procurar e toda busca.
  static const search = EgIconData('search');
  static const more = EgIconData('more');

  /// As configurações: a engrenagem.
  static const settings = EgIconData('settings');
  static const play = EgIconData('play');
  static const pause = EgIconData('pause');
  static const stop = EgIconData('stop');
  static const copy = EgIconData('copy');
  static const branch = EgIconData('branch');
  static const folder = EgIconData('folder');
  static const layers = EgIconData('layers');
  static const clock = EgIconData('clock');
  static const coin = EgIconData('coin');
  static const alert = EgIconData('alert');
  static const info = EgIconData('info');
  static const lock = EgIconData('lock');
  static const message = EgIconData('message');
  static const canvas = EgIconData('canvas');
  static const zoomIn = EgIconData('zoom-in');
  static const zoomOut = EgIconData('zoom-out');
  static const fit = EgIconData('fit');
  static const pointer = EgIconData('pointer');
  static const hand = EgIconData('hand');
  static const connect = EgIconData('connect');
  static const maestro = EgIconData('maestro');
  static const send = EgIconData('send');
  static const at = EgIconData('at');
  static const slash = EgIconData('slash');
  static const trash = EgIconData('trash');

  /// Uma chave: login trazido de outro lugar.
  static const importLogins = EgIconData('import-logins');
  static const refresh = EgIconData('refresh');
  static const sidebar = EgIconData('sidebar');
  static const edit = EgIconData('edit');
  static const file = EgIconData('file');
  static const paperclip = EgIconData('paperclip');
  static const mic = EgIconData('mic');
  static const checklist = EgIconData('checklist');
  static const micOff = EgIconData('mic-off');
  static const wave = EgIconData('wave');
  static const maximize = EgIconData('maximize');
  static const expand = EgIconData('expand');
  static const gauge = EgIconData('gauge');
  static const cpu = EgIconData('cpu');
  static const hourglass = EgIconData('hourglass');
  static const hammer = EgIconData('hammer');
  static const octagon = EgIconData('octagon');
  static const fork = EgIconData('fork');
  static const broom = EgIconData('broom');
  static const external = EgIconData('external');
  static const reply = EgIconData('reply');
  static const chevronLeft = EgIconData('chevron-left');
  static const rotateCcw = EgIconData('rotate-ccw');
  static const filter = EgIconData('filter');
  static const archive = EgIconData('archive');
  static const link = EgIconData('link');

  /// Abrir no editor de código (decisão 89).
  static const code = EgIconData('code');
  static const worktree = EgIconData('worktree');

  /// O maestro, no canto do avatar.
  static const crown = EgIconData('crown');
  static const arrowRight = EgIconData('arrow-right');

  /// A biblioteca de skills: as espadas cruzadas.
  static const skills = EgIconData('skills');

  /// Uma skill: a espada.
  static const skill = EgIconData('skill');
  static const drop = EgIconData('drop');

  /// O enviar do chat.
  static const sendPlane = EgIconData('send-plane');
  static const camera = EgIconData('camera');

  /// O multi-projeto: uma pasta com outra atrás.
  static const folders = EgIconData('folders');
  static const files = EgIconData('files');
  static const split = EgIconData('split');
  static const changes = EgIconData('changes');
  static const history = EgIconData('history');
  static const eye = EgIconData('eye');
  static const crosshair = EgIconData('crosshair');
  static const desktop = EgIconData('desktop');
  static const tablet = EgIconData('tablet');
  static const phone = EgIconData('phone');

  /// O que a IA faz por conta própria.
  static const sparkle = EgIconData('sparkle');
  static const dial = EgIconData('dial');
  static const star = EgIconData('star');
  static const sliders = EgIconData('sliders');
  static const chip = EgIconData('chip');
  static const update = EgIconData('update');

  /// As bancadas: a mesa com o martelo.
  static const benches = EgIconData('benches');

  /// Os workspaces: o castelo.
  static const workspaces = EgIconData('workspaces');

  /// Os componentes: o mago encapuzado.
  static const components = EgIconData('components');

  /// Os templates de bancada: o pergaminho.
  static const templates = EgIconData('templates');

  /// O modo Canvas: dois cartões e a ligação entre eles. Não é o [canvas], a
  /// grade de quatro.
  static const viewCanvas = EgIconData('view-canvas');

  /// O ☰, que só existe fora do macOS.
  static const menu = EgIconData('menu');

  /// A pega de arrastar.
  static const grip = EgIconData('grip');

  /// O início: a cabana.
  static const home = EgIconData('home');

  /// Componentes, templates e skills juntos: o grimório.
  static const library = EgIconData('library');
  static const laptop = EgIconData('laptop');

  static const all = <EgIconData>[
    x,
    plus,
    minus,
    check,
    chevronDown,
    chevronRight,
    chevronUp,
    terminal,
    globe,
    queue,
    agent,
    search,
    more,
    settings,
    play,
    pause,
    stop,
    copy,
    branch,
    folder,
    layers,
    clock,
    coin,
    alert,
    info,
    lock,
    message,
    canvas,
    zoomIn,
    zoomOut,
    fit,
    pointer,
    hand,
    connect,
    maestro,
    send,
    at,
    slash,
    trash,
    importLogins,
    refresh,
    sidebar,
    edit,
    file,
    paperclip,
    mic,
    checklist,
    micOff,
    wave,
    maximize,
    expand,
    gauge,
    cpu,
    hourglass,
    hammer,
    octagon,
    fork,
    broom,
    external,
    reply,
    chevronLeft,
    rotateCcw,
    filter,
    archive,
    link,
    code,
    worktree,
    crown,
    arrowRight,
    skills,
    skill,
    drop,
    sendPlane,
    camera,
    folders,
    files,
    split,
    changes,
    history,
    eye,
    crosshair,
    desktop,
    tablet,
    phone,
    sparkle,
    dial,
    star,
    sliders,
    chip,
    update,
    benches,
    workspaces,
    components,
    templates,
    viewCanvas,
    menu,
    grip,
    home,
    library,
    laptop,
  ];
}

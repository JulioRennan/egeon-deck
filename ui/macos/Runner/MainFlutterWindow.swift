import Cocoa
import FlutterMacOS
import desktop_multi_window

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  /// A altura da faixa de cima do app (`EgeonSize.titlebar`, 44): os semáforos
  /// ficam centrados nela, na mesma linha dos controles do Flutter.
  private static let titlebarHeight: CGFloat = 44

  /// Onde o primeiro semáforo começa: na linha da borda esquerda do trilho de
  /// bancadas (`BenchRail.left`, 24). O vão e o passo entre os três ficam os do
  /// sistema.
  private static let trafficLightsLeft: CGFloat = 24

  /// O macOS põe os semáforos numa barra de título de ~28pt e os recoloca a
  /// cada resize, tela cheia e troca de aparência: a barra é alargada até
  /// `titlebarHeight`, os três botões voltam ao centro dela e andam juntos até
  /// o primeiro cair em `trafficLightsLeft`. Sem NSToolbar, porque a altura dela
  /// muda de uma versão do sistema para outra. Só escreve o que mudou: o AppKit
  /// refaz a barra no próprio layout, e uma escrita a cada chamada armaria um
  /// vaivém.
  private func alignTrafficLights() {
    guard !exitingFullScreen, !styleMask.contains(.fullScreen),
      let close = standardWindowButton(.closeButton),
      let mini = standardWindowButton(.miniaturizeButton),
      let zoom = standardWindowButton(.zoomButton),
      let bar = close.superview,
      let container = bar.superview,
      let host = container.superview
    else { return }
    let height = MainFlutterWindow.titlebarHeight
    let wanted = NSRect(
      x: container.frame.minX, y: host.bounds.height - height,
      width: container.frame.width, height: height)
    if container.frame != wanted { container.frame = wanted }
    if bar.frame != container.bounds { bar.frame = container.bounds }
    let shift = MainFlutterWindow.trafficLightsLeft - close.frame.minX
    for button in [close, mini, zoom] {
      let origin = NSPoint(
        x: button.frame.minX + shift, y: (height - button.frame.height) / 2)
      if button.frame.origin != origin { button.setFrameOrigin(origin) }
    }
    if container.isHidden { container.isHidden = false }
  }

  /// A animação de saída da tela cheia está em curso: o `styleMask` já perdeu
  /// o `.fullScreen`, mas o AppKit ainda desenha os botões no lugar padrão, e
  /// alinhar agora mostraria a barra antes da hora (o `exiting_fullscreen_` do
  /// Electron).
  private var exitingFullScreen = false

  /// Na saída da tela cheia a barra some e só volta, já alinhada, no fim da
  /// animação: senão os botões pulariam do lugar padrão para o certo.
  private func hideTitlebarForExit() {
    exitingFullScreen = true
    let container = standardWindowButton(.closeButton)?.superview?.superview
    if container?.isHidden == false { container?.isHidden = true }
  }

  /// A saída da tela cheia não aconteceu: o AppKit não manda `didExit`, só
  /// este aviso do delegate. Sem ele a barra ficaria escondida para sempre.
  func windowDidFailToExitFullScreen(_ window: NSWindow) {
    finishExitFullScreen()
  }

  private func finishExitFullScreen() {
    exitingFullScreen = false
    alignTrafficLights()
  }

  private let pageFocus = PageFocus()

  override func sendEvent(_ event: NSEvent) {
    pageFocus.saw(event, in: self)
    super.sendEvent(event)
  }

  override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
    guard pageFocus.allows(responder, over: firstResponder) else { return false }
    return super.makeFirstResponder(responder)
  }

  /// Com o foco na página, o atalho é dela e, se ela não o quiser, do menu e da
  /// Flutter, que o recebe pela cadeia de responders. A hierarquia inteira
  /// passaria antes pelo campo de texto da Flutter.
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    guard let page = PageFocus.page(of: firstResponder) else {
      return super.performKeyEquivalent(with: event)
    }
    return pageFocus.perform(event, on: page)
  }

  override func layoutIfNeeded() {
    super.layoutIfNeeded()
    alignTrafficLights()
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    // Sem barra de título: o conteúdo vai até o topo e os semáforos ficam por
    // cima dele, dentro da faixa de cima do app (44).
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    self.styleMask.insert(.fullSizeContentView)
    // Abaixo disto a gaveta aberta ao lado no chat, os participantes e a
    // conversa não cabem; repete `RootLayout.minWindow`.
    self.contentMinSize = NSSize(width: 1000, height: 600)
    self.contentViewController = flutterViewController
    self.delegate = self
    self.setFrame(windowFrame, display: true)
    alignTrafficLights()
    for name in [
      NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification,
      NSWindow.didEndLiveResizeNotification,
    ] {
      NotificationCenter.default.addObserver(
        forName: name, object: self, queue: .main
      ) { [weak self] _ in self?.alignTrafficLights() }
    }
    NotificationCenter.default.addObserver(
      forName: NSWindow.didBecomeKeyNotification, object: self, queue: nil
    ) { [weak self] _ in self.map { $0.pageFocus.returned(to: $0) } }
    NotificationCenter.default.addObserver(
      forName: NSApplication.willResignActiveNotification, object: nil, queue: nil
    ) { [weak self] _ in self.map { $0.pageFocus.returned(to: $0) } }
    NotificationCenter.default.addObserver(
      forName: NSMenu.willSendActionNotification, object: nil, queue: nil
    ) { [weak self] _ in self?.pageFocus.release() }
    // A saída da tela cheia pode falhar (sem `didExit`): entrando de novo, a
    // barra deixa de esperar por ela.
    NotificationCenter.default.addObserver(
      forName: NSWindow.didEnterFullScreenNotification, object: self,
      queue: .main
    ) { [weak self] _ in self?.exitingFullScreen = false }
    NotificationCenter.default.addObserver(
      forName: NSWindow.didExitFullScreenNotification, object: self,
      queue: .main
    ) { [weak self] _ in self?.finishExitFullScreen() }
    NotificationCenter.default.addObserver(
      forName: NSWindow.willExitFullScreenNotification, object: self,
      queue: .main
    ) { [weak self] _ in self?.hideTitlebarForExit() }

    RegisterGeneratedPlugins(registry: flutterViewController)
    // As janelas secundárias (Processos, decisão 51) rodam cada uma num motor
    // próprio: os plugins e o canal da janela têm de ser registrados nele.
    FlutterMultiWindowPlugin.setOnWindowCreatedCallback { controller in
      RegisterGeneratedPlugins(registry: controller)
      SecondaryWindowChannel.attach(to: controller)
      ScreenSleepRelay.attach(to: controller.engine.binaryMessenger)
    }
    // O nó web: WKWebView com perfil isolado e captura, atrás do canal egeon/web.
    EgeonWebPlugin.register(
      with: flutterViewController.registrar(forPlugin: "EgeonWebPlugin"))
    EgeonChromePlugin.register(
      with: flutterViewController.registrar(forPlugin: "EgeonChromePlugin"))
    // Imagem arrastada sem arquivo (o PNG do pasteboard), para o drop no terminal.
    EgeonImageDropPlugin.register(
      with: flutterViewController.registrar(forPlugin: "EgeonImageDropPlugin"))

    // Onde a janela está na tela, para quem dirige gestos de fora (/geometry).
    let frameChannel = FlutterMethodChannel(
      name: "egeon/window",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    frameChannel.setMethodCallHandler { [weak self] call, result in
      if call.method == "activate", let self {
        // Clique numa notificação: traz o app, mesmo minimizado.
        if self.isMiniaturized { self.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        self.makeKeyAndOrderFront(nil)
        return result(nil)
      }
      if call.method == "startDrag", let self {
        // O arrasto da faixa de cima: o evento do clique ainda é o corrente.
        if let event = NSApp.currentEvent { self.performDrag(with: event) }
        return result(nil)
      }
      if call.method == "toggleZoom", let self {
        self.zoom(nil)
        return result(nil)
      }
      guard call.method == "frame", let self,
        let view = self.contentView
      else { return result(FlutterMethodNotImplemented) }
      // O AppKit mede a tela de baixo para cima; o CGEvent, de cima para baixo.
      let screenHeight = (self.screen ?? NSScreen.main)?.frame.height ?? 0
      let rect = self.convertToScreen(view.convert(view.bounds, to: nil))
      result([
        "x": rect.minX,
        "y": screenHeight - rect.maxY,
        "width": rect.width,
        "height": rect.height,
        "screenHeight": screenHeight,
      ])
    }

    ScreenSleepRelay.attach(to: flutterViewController.engine.binaryMessenger)

    // O número no ícone do Dock (decisão 92): o core conta, aqui só se escreve.
    let dockChannel = FlutterMethodChannel(
      name: "egeon/dock",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    dockChannel.setMethodCallHandler { call, result in
      guard call.method == "badge", let count = call.arguments as? Int else {
        return result(FlutterMethodNotImplemented)
      }
      NSApp.dockTile.badgeLabel = count > 0 ? String(count) : nil
      result(nil)
    }

    // O menu Editar do Flutter não tem os itens do sistema; a página web copia e
    // cola pela cadeia de responders, então o item manda a ação para ela.
    let editChannel = FlutterMethodChannel(
      name: "egeon/edit",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    editChannel.setMethodCallHandler { call, result in
      guard call.method == "send" || call.method == "sendToPage",
        let name = call.arguments as? String
      else { return result(FlutterMethodNotImplemented) }
      if call.method == "sendToPage",
        PageFocus.page(of: NSApp.keyWindow?.firstResponder) == nil
      {
        return result(false)
      }
      let selectors: [String: Selector] = [
        "undo": Selector(("undo:")),
        "redo": Selector(("redo:")),
        "cut": #selector(NSText.cut(_:)),
        "copy": #selector(NSText.copy(_:)),
        "paste": #selector(NSText.paste(_:)),
        "selectAll": #selector(NSText.selectAll(_:)),
      ]
      guard let selector = selectors[name] else { return result(false) }
      result(NSApp.sendAction(selector, to: nil, from: nil))
    }

    super.awakeFromNib()
  }
}

/// Título, tamanho e fechar das janelas secundárias. O pacote só cria, mostra
/// e esconde; o resto de cada janela vem por aqui.
enum SecondaryWindowChannel {
  static func attach(to controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "egeon/window", binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak controller] call, result in
      guard let window = controller?.view.window else { return result(nil) }
      switch call.method {
      case "present":
        guard let args = call.arguments as? [String: Any],
          let title = args["title"] as? String,
          let width = args["width"] as? Double, let height = args["height"] as? Double,
          let minWidth = args["minWidth"] as? Double,
          let minHeight = args["minHeight"] as? Double,
          let autosave = args["autosave"] as? String
        else { return result(FlutterMethodNotImplemented) }
        // O app é sempre escuro: a barra de título também.
        window.appearance = NSAppearance(named: .darkAqua)
        window.title = title
        window.contentMinSize = NSSize(width: minWidth, height: minHeight)
        window.setContentSize(NSSize(width: width, height: height))
        window.center()
        // Reabre onde estava, como o `setFrameAutosaveName` do Swift; a
        // primeira vez fica no centro.
        window.setFrameAutosaveName(autosave)
        window.setFrameUsingName(autosave)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        result(nil)
      case "close":
        window.performClose(nil)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// Avisa o Flutter quando a tela dorme e acorda (canal `egeon/screen`), para
/// ele parar de desenhar no escuro e esperar a tela ficar pronta: o Impeller
/// caía no primeiro quadro depois do sono profundo, sem superfície.
enum ScreenSleepRelay {
  static func attach(to messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "egeon/screen", binaryMessenger: messenger)
    let center = NSWorkspace.shared.notificationCenter
    let events: [(Notification.Name, String)] = [
      (NSWorkspace.screensDidSleepNotification, "sleep"),
      (NSWorkspace.willSleepNotification, "sleep"),
      (NSWorkspace.screensDidWakeNotification, "wake"),
      (NSWorkspace.didWakeNotification, "wake"),
    ]
    for (name, method) in events {
      center.addObserver(forName: name, object: nil, queue: .main) { _ in
        channel.invokeMethod(method, arguments: nil)
      }
    }
  }
}


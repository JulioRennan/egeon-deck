import Cocoa
import WebKit

/// Uma página web de verdade, dona de um `WKWebView` e de tudo que o Dart
/// precisa saber dela. O dono (o plugin) a guarda por id e a solta no
/// `dispose`: nada aqui retém a vista depois disso.
final class WebHost: NSObject, WKNavigationDelegate, WKUIDelegate {
    /// UA de Safari completo. O padrão do WKWebView embutido não traz
    /// `Version/… Safari/…`, e vários sites de login tratam isso como navegador
    /// não suportado.
    static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 "
        + "(KHTML, like Gecko) Version/17.4 Safari/605.1.15"

    let id: Int
    let view: WKWebView
    /// Chamado a cada mudança de URL, histórico ou carga.
    var onState: ((WebHost) -> Void)?
    /// O que o script de `inspect` manda (`messageHandlers.egeon`).
    var onMessage: ((WebHost, Any) -> Void)?
    private var inspecting = false
    /// As janelas que a página abriu (login com Google, OAuth): vivas até o
    /// `window.close()` delas, o fechar da janela ou o `dispose` do host.
    private var popups: [WebPopup] = []

    private var observations: [NSKeyValueObservation] = []

    /// O perfil é um `WKWebsiteDataStore` persistente identificado por UUID:
    /// cookies, localStorage e bancada isolados por perfil, sobrevivendo a
    /// reinícios. O UUID é o do `web-profiles.json`, que o core manda em
    /// `profile_id`; sem ele não há como reabrir logado, então a criação falha
    /// em vez de inventar um.
    init?(id: Int, profileId: String) {
        guard let identifier = UUID(uuidString: profileId) else { return nil }
        self.id = id
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier: identifier)
        view = WKWebView(frame: .zero, configuration: config)
        super.init()
        view.customUserAgent = Self.userAgent
        view.allowsBackForwardNavigationGestures = true
        view.navigationDelegate = self
        view.uiDelegate = self

        // `didCommit` não cobre `pushState` nem a volta do histórico; a vista
        // avisa o que muda.
        observations = [
            view.observe(\.url) { [weak self] _, _ in self.map { $0.onState?($0) } },
            view.observe(\.canGoBack) { [weak self] _, _ in self.map { $0.onState?($0) } },
            view.observe(\.canGoForward) { [weak self] _, _ in self.map { $0.onState?($0) } },
            view.observe(\.isLoading) { [weak self] _, _ in self.map { $0.onState?($0) } },
        ]
    }

    var state: [String: Any] {
        [
            "id": id,
            "url": view.url?.absoluteString ?? "",
            "canGoBack": view.canGoBack,
            "canGoForward": view.canGoForward,
            "loading": view.isLoading,
        ]
    }

    func load(_ url: String) {
        guard let url = URL(string: url) else { return }
        view.load(URLRequest(url: url))
    }

    /// O script da prévia web (console e "escolher elemento", decisão 98): no
    /// começo de toda página daqui em diante e já na atual. O recebedor vai
    /// por um intermediário fraco: o `WKUserContentController` retém quem
    /// recebe, e reter o host prenderia a vista depois do `dispose`.
    func inspect(_ script: String) {
        let content = view.configuration.userContentController
        if !inspecting {
            inspecting = true
            content.add(WeakMessageHandler(self), name: "egeon")
        }
        content.addUserScript(WKUserScript(
            source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        view.evaluateJavaScript(script)
    }

    /// A página como PNG, no tamanho que a vista tem na tela agora.
    func snapshot(completion: @escaping (Data?) -> Void) {
        // Vista ainda sem tamanho (ou já recolhida): não há o que fotografar.
        guard view.bounds.width > 0, view.bounds.height > 0 else { return completion(nil) }
        let config = WKSnapshotConfiguration()
        config.rect = view.bounds
        view.takeSnapshot(with: config) { image, _ in
            guard let tiff = image?.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiff)
            else { return completion(nil) }
            completion(bitmap.representation(using: .png, properties: [:]))
        }
    }

    /// `window.open` e `target=_blank`: uma janela nativa com a configuração
    /// que o WebKit passa — a mesma do perfil, então o login feito nela vale
    /// para a página, e o `window.opener` liga as duas.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        let popup = WebPopup(
            configuration: configuration, features: windowFeatures, over: view.window)
        popup.onClose = { [weak self] closed in self?.popups.removeAll { $0 === closed } }
        popups.append(popup)
        popup.show()
        return popup.view
    }

    /// Solta tudo que prende a vista: observadores, delegado, carga e a
    /// hierarquia de views.
    func dispose() {
        popups.forEach { $0.close() }
        popups = []
        observations.forEach { $0.invalidate() }
        observations = []
        onState = nil
        onMessage = nil
        if inspecting {
            view.configuration.userContentController.removeScriptMessageHandler(forName: "egeon")
            view.configuration.userContentController.removeAllUserScripts()
        }
        view.navigationDelegate = nil
        view.uiDelegate = nil
        view.stopLoading()
        view.removeFromSuperview()
    }
}

/// Entrega a mensagem da página ao host sem retê-lo.
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    private weak var host: WebHost?

    init(_ host: WebHost) { self.host = host }

    func userContentController(
        _ controller: WKUserContentController, didReceive message: WKScriptMessage
    ) {
        guard let host else { return }
        host.onMessage?(host, message.body)
    }
}

/// A janela que uma página abre (o "Entrar com Google" do Figma, o OAuth do
/// claude.ai): um `WKWebView` na configuração que o WebKit entregou, que fecha
/// no `window.close()` da página. Ela mesma pode abrir outra.
final class WebPopup: NSObject, WKUIDelegate, NSWindowDelegate {
    let view: WKWebView
    private let window: NSWindow
    private var children: [WebPopup] = []
    var onClose: ((WebPopup) -> Void)?

    init(configuration: WKWebViewConfiguration, features: WKWindowFeatures, over parent: NSWindow?) {
        let frame = Self.frame(
            width: features.width.map { CGFloat($0.doubleValue) },
            height: features.height.map { CGFloat($0.doubleValue) },
            over: parent?.frame ?? NSScreen.main?.visibleFrame ?? .zero,
            within: parent?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero)
        view = WKWebView(frame: NSRect(origin: .zero, size: frame.size), configuration: configuration)
        window = NSWindow(
            contentRect: frame,
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false)
        super.init()
        view.customUserAgent = WebHost.userAgent
        view.uiDelegate = self
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = view
        window.delegate = self
        window.title = "Entrar"
        titleObservation = view.observe(\.title) { [weak self] view, _ in
            if let title = view.title, !title.isEmpty { self?.window.title = title }
        }
    }

    private var titleObservation: NSKeyValueObservation?

    /// O tamanho que a página pediu (ou 500×640), centrado sobre a janela do
    /// app e contido na tela.
    static func frame(width: CGFloat?, height: CGFloat?, over parent: NSRect, within screen: NSRect) -> NSRect {
        var w = width ?? 500
        var h = height ?? 640
        if screen.width > 0 { w = min(max(w, 320), screen.width) }
        if screen.height > 0 { h = min(max(h, 320), screen.height) }
        var x = parent.midX - w / 2
        var y = parent.midY - h / 2
        if screen.width > 0 {
            x = min(max(x, screen.minX), screen.maxX - w)
            y = min(max(y, screen.minY), screen.maxY - h)
        }
        return NSRect(x: x, y: y, width: w, height: h)
    }

    func show() { window.makeKeyAndOrderFront(nil) }

    func close() { window.close() }

    func webViewDidClose(_ webView: WKWebView) { close() }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        let child = WebPopup(configuration: configuration, features: windowFeatures, over: window)
        child.onClose = { [weak self] closed in self?.children.removeAll { $0 === closed } }
        children.append(child)
        child.show()
        return child.view
    }

    func windowWillClose(_ notification: Notification) {
        children.forEach { $0.close() }
        children = []
        titleObservation?.invalidate()
        view.uiDelegate = nil
        view.stopLoading()
        window.delegate = nil
        onClose?(self)
        onClose = nil
    }
}

import Cocoa
import WebKit

/// Uma página web de verdade, dona de um `WKWebView` e de tudo que o Dart
/// precisa saber dela. O dono (o plugin) a guarda por id e a solta no
/// `dispose`: nada aqui retém a vista depois disso.
final class WebHost: NSObject, WKNavigationDelegate {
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

    /// A prévia web de um `.html` da bancada: o `file://` só lê o que a pasta
    /// [readAccess] libera, e sem ela os caminhos relativos da página falham.
    func loadFile(_ path: String, readAccess: String) {
        guard !path.isEmpty, !readAccess.isEmpty else { return }
        view.loadFileURL(
            URL(fileURLWithPath: path),
            allowingReadAccessTo: URL(fileURLWithPath: readAccess, isDirectory: true))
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

    /// Solta tudo que prende a vista: observadores, delegado, carga e a
    /// hierarquia de views.
    func dispose() {
        observations.forEach { $0.invalidate() }
        observations = []
        onState = nil
        onMessage = nil
        if inspecting {
            view.configuration.userContentController.removeScriptMessageHandler(forName: "egeon")
            view.configuration.userContentController.removeAllUserScripts()
        }
        view.navigationDelegate = nil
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

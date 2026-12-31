import Flutter
import Network
import UIKit
import WebKit

/// A página web da prévia (decisão 165): uma `WKWebView` por página, comandada
/// pelo canal `egeon/web` e mostrada como `egeon/web-view`, como no computador.
/// O que é `localhost` sai pelo proxy do app, até o computador pareado.
final class WebPages: NSObject, FlutterPlugin {
  private let channel: FlutterMethodChannel
  fileprivate var pages: [Int: WebPage] = [:]
  private var nextId = 1

  private init(_ channel: FlutterMethodChannel) { self.channel = channel }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "egeon/web", binaryMessenger: registrar.messenger())
    let plugin = WebPages(channel)
    registrar.addMethodCallDelegate(plugin, channel: channel)
    registrar.register(WebPageViews(plugin), withId: "egeon/web-view")
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "reachesComputer":
      if #available(iOS 17.0, *) { return result(true) }
      return result(false)
    case "create":
      let page = WebPage(nextId, args) { [weak self] method, said in
        self?.channel.invokeMethod(method, arguments: said)
      }
      pages[nextId] = page
      nextId += 1
      return result(page.id)
    default: break
    }
    guard let id = args["id"] as? Int, let page = pages[id] else {
      return result(FlutterError(code: "no-page", message: "página desconhecida", details: nil))
    }
    switch call.method {
    case "load": page.load(args["url"] as? String ?? "")
    case "goBack": page.view.goBack()
    case "goForward": page.view.goForward()
    case "reload": page.view.reload()
    case "inspect": page.inspect(args["script"] as? String ?? "")
    case "evaluate": page.view.evaluateJavaScript(args["script"] as? String ?? "")
    case "proxy": page.proxy(args)
    case "dispose":
      page.dispose()
      pages[id] = nil
    default: return result(FlutterMethodNotImplemented)
    }
    result(nil)
  }
}

/// Entrega a vista de uma página já aberta: ir à conversa e voltar a encontra
/// onde estava.
private final class WebPageViews: NSObject, FlutterPlatformViewFactory {
  private weak var plugin: WebPages?

  init(_ plugin: WebPages) { self.plugin = plugin }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier: Int64, arguments args: Any?)
    -> FlutterPlatformView
  {
    let id = (args as? [String: Any])?["id"] as? Int ?? -1
    let view = plugin?.pages[id]?.view ?? UIView()
    view.removeFromSuperview()
    view.frame = frame
    return WebPageView(view)
  }
}

private final class WebPageView: NSObject, FlutterPlatformView {
  private let shown: UIView

  init(_ shown: UIView) { self.shown = shown }

  func view() -> UIView { shown }
}

final class WebPage: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
  let id: Int
  let view: WKWebView
  private let say: (String, [String: Any]) -> Void
  private var observations: [NSKeyValueObservation] = []
  /// A página à vista é do computador: só então o proxy a atende.
  private var local = false
  /// O endereço que não abriu: o da vista volta a ser o de antes.
  private var failed: String?

  /// Os cookies das páginas ficam num armazenamento só delas.
  private static let store = UUID(uuidString: "9b1f0c7e-52d4-4c0a-8f36-7a1e5d2c9b40")!

  /// O WebKit não manda `127.0.0.1` ao proxy, e o do iOS 27 nem `localhost`:
  /// procura os dois no próprio aparelho, e só ali, porque no simulador isso é
  /// o Mac. Por dentro a página do computador tem este nome, que passa; o app
  /// desfaz a troca no caminho (`web_tunnel.dart`) e no que conta ao Dart.
  private static let alias = "egeon.localhost"

  private static func inside(_ url: URL) -> URL { rename(url, isPlain(url) ? alias : nil) }

  private static func outside(_ url: URL?) -> String {
    guard let url else { return "" }
    return rename(url, url.host?.lowercased() == alias ? "localhost" : nil).absoluteString
  }

  private static func rename(_ url: URL, _ host: String?) -> URL {
    guard let host, var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else {
      return url
    }
    parts.host = host
    return parts.url ?? url
  }

  private static func isPlain(_ url: URL?) -> Bool {
    ["localhost", "127.0.0.1"].contains(url?.host?.lowercased())
  }

  /// O que a página pede ao computador pelo endereço de sempre vai pelo nome
  /// que passa.
  private static let byName = """
    (() => {
      if (location.hostname !== '\(alias)') return;
      const plain = /^((?:https?|wss?):)?\\/\\/(?:127\\.0\\.0\\.1|localhost)(?=[:\\/?#]|$)/i;
      const named = (url) =>
        typeof url === 'string' || url instanceof URL
          ? String(url).replace(plain, '$1//\(alias)')
          : url;
      const { fetch, WebSocket, EventSource } = window;
      // Um `Request` com corpo não se copia para outro endereço: o corpo seria um
      // stream, que o WebKit não envia.
      const moved = async (asked, url, init) => {
        const { method, headers, mode, credentials, cache, redirect, signal } = asked;
        const body = /^(GET|HEAD)$/.test(method) ? undefined : await asked.clone().blob();
        const same = { method, headers, credentials, cache, redirect, signal, body };
        if (mode !== 'navigate') same.mode = mode;
        return fetch.call(window, new Request(url, same), init);
      };
      window.fetch = function (what, init) {
        if (!(what instanceof Request)) return fetch.call(this, named(what), init);
        const url = named(what.url);
        return url === what.url ? fetch.call(this, what, init) : moved(what, url, init);
      };
      const open = XMLHttpRequest.prototype.open;
      XMLHttpRequest.prototype.open = function (verb, url, ...rest) {
        return open.call(this, verb, named(url), ...rest);
      };
      const wrap = (Kind) =>
        new Proxy(Kind, { construct: (Real, [url, ...rest]) => new Real(named(url), ...rest) });
      window.WebSocket = wrap(WebSocket);
      window.EventSource = wrap(EventSource);
      // Imagem ou estilo de endereço fixo: falha na hora, e tenta pelo nome.
      addEventListener('error', ({ target }) => {
        const key = target instanceof HTMLLinkElement ? 'href' : 'src';
        if (target instanceof Element && plain.test(target[key])) target[key] = named(target[key]);
      }, true);
    })();
    """

  init(_ id: Int, _ args: [String: Any], _ say: @escaping (String, [String: Any]) -> Void) {
    self.id = id
    self.say = say
    let config = WKWebViewConfiguration()
    config.applicationNameForUserAgent = "Version/18.0 Mobile/15E148 Safari/604.1"
    config.allowsInlineMediaPlayback = true
    if #available(iOS 17.0, *) {
      config.websiteDataStore = WKWebsiteDataStore(forIdentifier: Self.store)
    }
    view = WKWebView(frame: .zero, configuration: config)
    super.init()
    proxy(args)
    config.userContentController.addUserScript(
      WKUserScript(source: Self.byName, injectionTime: .atDocumentStart, forMainFrameOnly: false))
    view.navigationDelegate = self
    view.uiDelegate = self
    view.allowsBackForwardNavigationGestures = true
    observations = [
      view.observe(\.url) { [weak self] _, _ in self?.tell() },
      view.observe(\.canGoBack) { [weak self] _, _ in self?.tell() },
      view.observe(\.canGoForward) { [weak self] _, _ in self?.tell() },
      view.observe(\.isLoading) { [weak self] _, _ in self?.tell() },
    ]
  }

  func proxy(_ args: [String: Any]) {
    guard #available(iOS 17.0, *), let number = args["port"] as? Int,
      let port = NWEndpoint.Port(rawValue: UInt16(number)),
      let password = args["password"] as? String
    else { return }
    var proxy = ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: port))
    proxy.applyCredential(username: "egeon", password: password)
    proxy.matchDomains = [Self.alias]
    proxy.allowFailover = false
    view.configuration.websiteDataStore.proxyConfigurations = [proxy]
  }

  func load(_ address: String) {
    guard let url = URL(string: address) else { return }
    local = Self.isLocal(url)
    failed = nil
    view.load(URLRequest(url: Self.inside(url)))
  }

  func inspect(_ script: String) {
    let content = view.configuration.userContentController
    content.removeScriptMessageHandler(forName: "egeon")
    content.add(WeakHandler(self), name: "egeon")
    content.addUserScript(
      WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
  }

  func dispose() {
    observations.forEach { $0.invalidate() }
    view.configuration.userContentController.removeScriptMessageHandler(forName: "egeon")
    view.configuration.userContentController.removeAllUserScripts()
    view.navigationDelegate = nil
    view.uiDelegate = nil
    view.stopLoading()
    view.removeFromSuperview()
  }

  private func tell() {
    say(
      "state",
      [
        "id": id, "url": failed ?? Self.outside(view.url), "canGoBack": view.canGoBack,
        "canGoForward": view.canGoForward, "loading": view.isLoading, "failed": failed != nil,
      ])
  }

  private static func isLocal(_ url: URL?) -> Bool {
    guard let host = url?.host?.lowercased() else { return false }
    return host == "localhost" || host.hasSuffix(".localhost") || host == "127.0.0.1"
  }

  func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
    // Qualquer script da página pode mandar qualquer coisa por aqui.
    guard let said = message.body as? [String: Any] else { return }
    say("message", ["id": id, "message": said.filter { $0.value is String || $0.value is NSNumber }])
  }

  /// De uma página do computador para fora dele, ou o contrário, quem decide é
  /// o app: as portas abrem e fecham com isso.
  func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    let url = action.request.url
    let web = url?.scheme == "http" || url?.scheme == "https"
    let astray = Self.isPlain(url)
    guard action.targetFrame?.isMainFrame ?? true, web, astray || Self.isLocal(url) != local else {
      return decisionHandler(.allow)
    }
    decisionHandler(.cancel)
    say("crossing", ["id": id, "url": Self.outside(url)])
  }

  /// O `localhost` vai cifrado até o computador, e o certificado dele é o que o
  /// servidor de desenvolvimento inventou: não há autoridade para conferir.
  func webView(
    _ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge,
    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
  ) {
    let space = challenge.protectionSpace
    if space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
      let trust = space.serverTrust, Self.isLocal(URL(string: "https://\(space.host)"))
    {
      return completionHandler(.useCredential, URLCredential(trust: trust))
    }
    completionHandler(.performDefaultHandling, nil)
  }

  func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
    failed = nil
    tell()
  }

  func webView(
    _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: Error
  ) {
    let error = error as NSError
    // Trocada por outra navegação, ou segurada em `decidePolicyFor`.
    if error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled { return }
    if error.domain == "WebKitErrorDomain" && error.code == 102 { return }
    failed =
      Self.outside(error.userInfo[NSURLErrorFailingURLErrorKey] as? URL ?? view.url)
    tell()
  }

  /// O sistema tirou a página da memória.
  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

  /// `target=_blank`: aqui há uma página só.
  func webView(
    _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
    for action: WKNavigationAction, windowFeatures: WKWindowFeatures
  ) -> WKWebView? {
    webView.load(action.request)
    return nil
  }

  func webView(
    _ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
    initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void
  ) {
    ask(message, cancels: false) { _ in completionHandler() }
  }

  func webView(
    _ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
    initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void
  ) {
    ask(message, cancels: true, completionHandler)
  }

  private func ask(_ message: String, cancels: Bool, _ answer: @escaping (Bool) -> Void) {
    // Fora da tela não há onde perguntar, e sem resposta a página trava.
    guard let host = view.window?.rootViewController, host.presentedViewController == nil else {
      return answer(false)
    }
    let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
    if cancels {
      alert.addAction(UIAlertAction(title: "Cancelar", style: .cancel) { _ in answer(false) })
    }
    alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in answer(true) })
    host.present(alert, animated: true)
  }
}

/// O `WKUserContentController` retém quem recebe, e a página ficaria presa.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
  private weak var page: WebPage?

  init(_ page: WebPage) { self.page = page }

  func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
    page?.userContentController(c, didReceive: message)
  }
}

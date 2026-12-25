import FlutterMacOS
import WebKit

/// Copia os logins de um perfil do Chrome para os perfis da prévia e os mantém
/// em dia: ao abrir o app e a cada cinco minutos, só do Chrome para cá. Um só
/// para o app inteiro, porque cada janela registra os seus plugins.
///
/// Os cookies não saem daqui: nem para o Dart nem para o socket do core, que
/// os agentes alcançam.
@MainActor
final class ChromeSync {
    static let shared = ChromeSync()
    static let changed = Notification.Name("egeon.chrome.changed")
    private static let every: TimeInterval = 5 * 60

    private let chrome = ChromeCookies()
    private var links: [String: ChromeLink]
    private var errors: [String: String] = [:]
    private var running: Set<String> = []
    /// Os perfis já sincronizados nesta execução, e o arquivo como estava.
    private var seen: [String: Date] = [:]
    /// Seguros aqui: o pote de cookies não retém o armazenamento, e sem ele a
    /// gravação se perde calada.
    private var stores: [String: WKWebsiteDataStore] = [:]
    private var key: Data?
    private var timer: Timer?

    private static let store: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(Bundle.main.bundleIdentifier ?? "dev.duckcoder.egeondeck.next")
        .appendingPathComponent("chrome-links.json")

    private init() {
        links = (try? Data(contentsOf: Self.store))
            .flatMap { try? JSONDecoder().decode([String: ChromeLink].self, from: $0) } ?? [:]
    }

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.every, repeats: true) { _ in
            Task { @MainActor in await ChromeSync.shared.tick() }
        }
        Task { await tick() }
    }

    private func tick() async {
        for (id, link) in links where link.active { await sync(id, asking: false) }
    }

    func profiles() -> [ChromeProfile] { chrome.profiles() }

    func status(_ id: String) -> [String: Any] {
        var out: [String: Any] = ["profileId": id, "running": running.contains(id)]
        if let link = links[id] {
            out["directory"] = link.directory
            out["name"] = link.name
            out["active"] = link.active
            out["syncedAt"] = link.syncedAt.map { Int($0.timeIntervalSince1970 * 1000) }
        }
        if let error = errors[id] { out["error"] = error }
        return out
    }

    /// Liga o perfil da prévia ao do Chrome e traz tudo. Trocar de perfil do
    /// Chrome tira antes o que veio do outro.
    func link(_ id: String, to directory: String) async {
        guard !running.contains(id),
              let profile = profiles().first(where: { $0.directory == directory })
        else { return }
        // A chave primeiro: negada, nada do que já estava ligado se perde.
        guard await unlock(id, asking: true) else { return }
        if let old = links[id], old.directory != directory { await clear(id) }
        var link = links[id] ?? ChromeLink(directory: directory, name: profile.name)
        link.name = profile.name
        link.active = true
        links[id] = link
        seen[id] = nil
        await sync(id, asking: true)
    }

    func unlink(_ id: String) {
        links[id]?.active = false
        errors[id] = nil
        save()
        announce(id)
    }

    /// Tira da prévia os cookies que vieram do Chrome e esquece a ligação.
    func clear(_ id: String) async {
        guard let link = links[id], let store = dataStore(id) else { return }
        links[id] = nil
        errors[id] = nil
        seen[id] = nil
        await delete(Set(link.entries.keys), from: store.httpCookieStore)
        save()
        announce(id)
    }

    /// [asking]: o usuário pediu agora, e o chaveiro pode abrir a janela dele.
    func sync(_ id: String, asking: Bool) async {
        guard let link = links[id], link.active, !running.contains(id),
              let store = dataStore(id)
        else { return }
        guard let file = chrome.file(link.directory) else { return fail(id, .missing) }
        let modified = Self.modified(file)
        if !asking, let modified, seen[id] == modified {
            links[id]?.syncedAt = Date()
            return announce(id)
        }
        guard await unlock(id, asking: asking), let key else { return }

        running.insert(id)
        announce(id)
        defer {
            running.remove(id)
            announce(id)
        }
        let chrome = self.chrome
        let read = await Task.detached { Result { try chrome.read(link.directory, key: key) } }.value
        switch read {
        case .failure(let error):
            // A senha pode ter mudado (Chrome reinstalado): pede de novo na próxima.
            if error as? ChromeError == .wrongKey { self.key = nil }
            errors[id] = Self.code(error)
        case .success(let (cookies, present)):
            let diff = ChromeDiff(
                from: link.entries, cookies: cookies, present: present,
                now: Date(), restart: seen[id] == nil)
            let jar = store.httpCookieStore
            for cookie in diff.set {
                if let http = cookie.http { await jar.setCookie(http) }
            }
            await delete(diff.remove, from: jar)
            // Limpo no meio da cópia: o que chegou depois sai também.
            guard var next = links[id] else {
                return await delete(Set(diff.entries.keys), from: jar)
            }
            next.entries = diff.entries
            next.syncedAt = Date()
            links[id] = next
            seen[id] = modified
            errors[id] = nil
            save()
        }
    }

    private func unlock(_ id: String, asking: Bool) async -> Bool {
        if key != nil { return true }
        // Fora da principal: com a janela do chaveiro aberta, a chamada espera
        // o usuário.
        let result = await Task.detached {
            Result { try ChromeCookies.keychainKey(asking: asking) }
        }.value
        switch result {
        case .success(let found):
            key = found
            return true
        case .failure(let error):
            fail(id, error)
            return false
        }
    }

    private func fail(_ id: String, _ error: ChromeError) { fail(id, error as Error) }

    private func fail(_ id: String, _ error: Error) {
        errors[id] = Self.code(error)
        announce(id)
    }

    private static func code(_ error: Error) -> String {
        switch error as? ChromeError {
        case .keychain: "keychain"
        case .missing: "missing"
        default: "unreadable"
        }
    }

    private static func modified(_ file: URL) -> Date? {
        ["", "-wal"].compactMap {
            try? FileManager.default.attributesOfItem(atPath: file.path + $0)[.modificationDate] as? Date
        }.max()
    }

    private func delete(_ keys: Set<String>, from jar: WKHTTPCookieStore) async {
        guard !keys.isEmpty else { return }
        for cookie in await jar.allCookies() {
            let key = ChromeCookie.key(host: cookie.domain, name: cookie.name, path: cookie.path)
            if keys.contains(key) { await jar.deleteCookie(cookie) }
        }
    }

    private func dataStore(_ id: String) -> WKWebsiteDataStore? {
        if let held = stores[id] { return held }
        stores[id] = UUID(uuidString: id).map { WKWebsiteDataStore(forIdentifier: $0) }
        return stores[id]
    }

    private func save() {
        let folder = Self.store.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(links) else { return }
        try? data.write(to: Self.store, options: .atomic)
        // Diz em que sites há conta: só o dono lê.
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: Self.store.path)
    }

    private func announce(_ id: String) {
        NotificationCenter.default.post(name: Self.changed, object: nil, userInfo: status(id))
    }
}

/// O canal `egeon/chrome`: a UI escolhe o perfil e vê o estado; cookie nenhum
/// passa por aqui.
final class EgeonChromePlugin: NSObject, FlutterPlugin {
    private var observer: NSObjectProtocol?

    static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: "egeon/chrome", binaryMessenger: registrar.messenger)
        let plugin = EgeonChromePlugin()
        registrar.addMethodCallDelegate(plugin, channel: channel)
        plugin.observer = NotificationCenter.default.addObserver(
            forName: ChromeSync.changed, object: nil, queue: .main
        ) { [weak channel] note in
            channel?.invokeMethod("changed", arguments: note.userInfo)
        }
        Task { @MainActor in ChromeSync.shared.start() }
    }

    deinit { observer.map(NotificationCenter.default.removeObserver) }

    func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any] ?? [:]
        let id = args["profileId"] as? String ?? ""
        let directory = args["directory"] as? String ?? ""
        let method = call.method
        Task { @MainActor in
            let sync = ChromeSync.shared
            switch method {
            case "profiles":
                return result(sync.profiles().map {
                    ["directory": $0.directory, "name": $0.name, "email": $0.email]
                })
            case "status": break
            case "link": await sync.link(id, to: directory)
            case "sync": await sync.sync(id, asking: true)
            case "unlink": sync.unlink(id)
            case "clear": await sync.clear(id)
            default: return result(FlutterMethodNotImplemented)
            }
            result(sync.status(id))
        }
    }
}

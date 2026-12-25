import CommonCrypto
import CryptoKit
import Foundation
import SQLite3
import Security

enum ChromeError: Error, Equatable {
    /// O usuário negou, ou o chaveiro precisaria perguntar e não podia.
    case keychain
    /// Não há Chrome, perfil ou arquivo de cookies onde se esperava.
    case missing
    /// O arquivo de cookies não abriu ou não é o que se conhece.
    case unreadable
    /// A senha do chaveiro não abre os cookies deste Chrome.
    case wrongKey
}

struct ChromeProfile: Equatable {
    /// A pasta do perfil (`Default`, `Profile 1`): é o que o identifica.
    let directory: String
    let name: String
    let email: String
}

struct ChromeCookie {
    let host: String
    let name: String
    let path: String
    let value: String
    /// Nulo no cookie de sessão, que não tem prazo.
    let expires: Date?
    let secure: Bool
    let httpOnly: Bool
    /// O número do Chrome: 1 é Lax, 2 é Strict; o resto não se declara.
    let sameSite: Int
    /// Muda a cada gravação do cookie no Chrome.
    let stamp: Int64

    var key: String { Self.key(host: host, name: name, path: path) }

    static func key(host: String, name: String, path: String) -> String {
        "\(host)\t\(path)\t\(name)"
    }

    var http: HTTPCookie? {
        // O ponto na frente do host é o que separa "vale nos subdomínios" de
        // "só neste host", no Chrome e no WebKit.
        var properties: [HTTPCookiePropertyKey: Any] = [
            .domain: host, .path: path, .name: name, .value: value,
        ]
        if let expires { properties[.expires] = expires } else { properties[.discard] = "TRUE" }
        if secure { properties[.secure] = "TRUE" }
        if httpOnly { properties[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
        switch sameSite {
        case 1: properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteLax
        case 2: properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteStrict
        default: break
        }
        return HTTPCookie(properties: properties)
    }
}

/// O Chrome desta conta do macOS, só para leitura: os perfis e os cookies de
/// um deles. Nada aqui escreve na pasta dele.
struct ChromeCookies {
    static let standardRoot = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Google/Chrome")

    var root = ChromeCookies.standardRoot

    func profiles() -> [ChromeProfile] {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("Local State")),
              let state = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cache = (state["profile"] as? [String: Any])?["info_cache"] as? [String: Any]
        else { return [] }
        return cache.compactMap { directory, info in
            guard let info = info as? [String: Any], file(directory) != nil else { return nil }
            let name = info["name"] as? String ?? ""
            return ChromeProfile(
                directory: directory,
                name: name.isEmpty ? directory : name,
                email: info["user_name"] as? String ?? "")
        }
        .sorted { $0.directory.localizedStandardCompare($1.directory) == .orderedAscending }
    }

    /// O arquivo de cookies do perfil: o Chrome o mudou para `Network/`.
    func file(_ directory: String) -> URL? {
        // A pasta vem da UI: só um nome, nunca um caminho.
        guard !directory.isEmpty, !directory.contains("/"), directory != "..", directory != "."
        else { return nil }
        let base = root.appendingPathComponent(directory)
        return [base.appendingPathComponent("Network/Cookies"), base.appendingPathComponent("Cookies")]
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Os cookies do perfil, abertos com [key]. O que não abre fica de fora de
    /// `cookies`, mas em `present`: existir no Chrome é o que impede a
    /// sincronização de tratá-lo como saída da conta.
    func read(_ directory: String, key: Data) throws -> (cookies: [ChromeCookie], present: Set<String>) {
        guard let source = file(directory) else { throw ChromeError.missing }
        // O Chrome aberto segura a trava do banco: lê-se uma cópia, com o diário
        // junto, para o SQLite desfazer uma gravação pega no meio.
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("egeon-chrome-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        let copy = folder.appendingPathComponent("Cookies")
        for suffix in ["", "-journal", "-wal"] {
            let from = URL(fileURLWithPath: source.path + suffix)
            guard FileManager.default.fileExists(atPath: from.path) else { continue }
            do {
                try FileManager.default.copyItem(
                    at: from, to: URL(fileURLWithPath: copy.path + suffix))
            } catch where suffix.isEmpty {
                throw ChromeError.unreadable
            } catch {
                // O diário pode sumir entre o olhar e o copiar.
            }
        }

        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(copy.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK
        else { throw ChromeError.unreadable }

        // Desde o esquema 24 o valor aberto começa com o SHA-256 do host.
        var hashed = false
        try query(db, "SELECT value FROM meta WHERE key = 'version'") { row in
            hashed = sqlite3_column_int(row, 0) >= 24
        }

        var cookies: [ChromeCookie] = []
        var present: Set<String> = []
        // Os particionados valem só dentro de outro site, e o WebKit não tem
        // como guardá-los por aqui.
        try query(db, """
            SELECT host_key, name, path, value, encrypted_value, expires_utc,
                   is_secure, is_httponly, samesite, last_update_utc
            FROM cookies WHERE top_frame_site_key = ''
            """) { row in
            let host = text(row, 0), name = text(row, 1), path = text(row, 2)
            present.insert(ChromeCookie.key(host: host, name: name, path: path))
            let sealed = blob(row, 4)
            let value = sealed.isEmpty
                ? text(row, 3)
                : Self.open(sealed, key: key, host: hashed ? host : nil)
            guard let value else { return }
            let expires = sqlite3_column_int64(row, 5)
            cookies.append(ChromeCookie(
                host: host, name: name, path: path, value: value,
                expires: expires == 0 ? nil : Self.date(expires),
                secure: sqlite3_column_int(row, 6) != 0,
                httpOnly: sqlite3_column_int(row, 7) != 0,
                sameSite: Int(sqlite3_column_int(row, 8)),
                stamp: sqlite3_column_int64(row, 9)))
        }
        if cookies.isEmpty, !present.isEmpty { throw ChromeError.wrongKey }
        return (cookies, present)
    }

    private func query(_ db: OpaquePointer?, _ sql: String, _ each: (OpaquePointer?) -> Void) throws {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK
        else { throw ChromeError.unreadable }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: each(statement)
            case SQLITE_DONE: return
            // Leitura pela metade faria os cookies que faltam parecerem apagados.
            default: throw ChromeError.unreadable
            }
        }
    }

    private func text(_ row: OpaquePointer?, _ column: Int32) -> String {
        sqlite3_column_text(row, column).map { String(cString: $0) } ?? ""
    }

    private func blob(_ row: OpaquePointer?, _ column: Int32) -> Data {
        guard let bytes = sqlite3_column_blob(row, column) else { return Data() }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(row, column)))
    }

    /// O relógio do Chrome conta microssegundos desde 1601.
    static func date(_ chrome: Int64) -> Date {
        Date(timeIntervalSince1970: Double(chrome) / 1_000_000 - 11_644_473_600)
    }

    // MARK: a chave

    /// A chave dos cookies, tirada da senha que o Chrome guarda no chaveiro.
    /// Quem autoriza a leitura é o usuário, na janela do macOS. Sem [asking],
    /// falha em vez de abrir a janela: a sincronização de fundo não interrompe
    /// ninguém.
    static func keychainKey(asking: Bool) throws -> Data {
        // Obsoleto, mas é o único jeito de calar o chaveiro de arquivo, onde o
        // Chrome guarda a senha; o `kSecUseAuthenticationUI` não vale para ele.
        if !asking { SecKeychainSetUserInteractionAllowed(false) }
        defer { if !asking { SecKeychainSetUserInteractionAllowed(true) } }
        var item: CFTypeRef?
        let status = SecItemCopyMatching([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "Chrome Safe Storage",
            kSecAttrAccount: "Chrome",
            kSecReturnData: true,
        ] as CFDictionary, &item)
        if status == errSecItemNotFound { throw ChromeError.missing }
        guard status == errSecSuccess, let password = item as? Data
        else { throw ChromeError.keychain }
        return derive(password)
    }

    static func derive(_ password: Data) -> Data {
        let salt = Array("saltysalt".utf8)
        var key = Data(count: kCCKeySizeAES128)
        let size = key.count
        key.withUnsafeMutableBytes { out in
            password.withUnsafeBytes { secret in
                _ = CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    secret.bindMemory(to: Int8.self).baseAddress, password.count,
                    salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1), 1003,
                    out.bindMemory(to: UInt8.self).baseAddress, size)
            }
        }
        return key
    }

    /// O valor de um cookie `v10`. Com [host], confere e tira o hash dele da
    /// frente. Nulo se a chave não serve ou o formato é outro.
    static func open(_ sealed: Data, key: Data, host: String?) -> String? {
        guard sealed.starts(with: Array("v10".utf8)) else { return nil }
        let body = Data(sealed.dropFirst(3))
        let iv = [UInt8](repeating: 0x20, count: kCCBlockSizeAES128)
        var plain = [UInt8](repeating: 0, count: body.count + kCCBlockSizeAES128)
        let room = plain.count
        var written = 0
        let status = body.withUnsafeBytes { input in
            key.withUnsafeBytes { secret in
                CCCrypt(
                    CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES),
                    CCOptions(kCCOptionPKCS7Padding), secret.baseAddress, key.count, iv,
                    input.baseAddress, body.count, &plain, room, &written)
            }
        }
        guard status == kCCSuccess else { return nil }
        var value = plain.prefix(written)
        if let host {
            guard value.starts(with: SHA256.hash(data: Data(host.utf8))) else { return nil }
            value = value.dropFirst(SHA256.byteCount)
        }
        return String(bytes: value, encoding: .utf8)
    }
}

/// O que ficou do Chrome num perfil da prévia. Não guarda valor de cookie: só
/// o que é preciso para saber o que mudou lá e o que apagar aqui.
struct ChromeLink: Codable {
    struct Entry: Codable, Equatable {
        var stamp: Int64
        var expires: Date?
    }

    var directory: String
    var name: String
    /// Desligado, os logins ficam, sem se atualizar.
    var active = true
    var syncedAt: Date?
    var entries: [String: Entry] = [:]
}

/// O que muda na prévia para acompanhar o Chrome.
struct ChromeDiff {
    var set: [ChromeCookie] = []
    var remove: Set<String> = []
    var entries: [String: ChromeLink.Entry] = [:]

    /// [restart]: o app acabou de abrir, e o WebKit esqueceu os cookies de
    /// sessão; eles voltam mesmo sem mudar no Chrome.
    init(
        from old: [String: ChromeLink.Entry], cookies: [ChromeCookie], present: Set<String>,
        now: Date, restart: Bool
    ) {
        for cookie in cookies {
            if let expires = cookie.expires, expires <= now { continue }
            let entry = ChromeLink.Entry(stamp: cookie.stamp, expires: cookie.expires)
            entries[cookie.key] = entry
            if old[cookie.key]?.stamp != cookie.stamp || (restart && cookie.expires == nil) {
                set.append(cookie)
            }
        }
        for (key, entry) in old where entries[key] == nil {
            // Vencido no Chrome não é saída da conta: o site pode tê-lo
            // renovado na prévia.
            if let expires = entry.expires, expires <= now { continue }
            if present.contains(key) {
                entries[key] = entry
            } else {
                remove.insert(key)
            }
        }
    }
}

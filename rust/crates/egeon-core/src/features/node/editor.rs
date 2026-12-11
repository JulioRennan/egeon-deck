//! Abrir uma pasta no VS Code (decisão 89).
//!
//! Pelo link `vscode://file/<caminho>`, que o instalador do VS Code registra
//! em macOS, Linux e Windows: o opener do driver já sabe abrir URL, e o app
//! não precisa achar o binário `code` no PATH, que o app aberto pelo Finder
//! nem herda.

/// O link que abre [path] numa janela do VS Code. O caminho vai com `/`
/// (o `C:\x` do Windows vira `/C:/x`) e escapado byte a byte, para espaço e
/// acento não quebrarem a URL.
pub fn vscode_url(path: &str) -> String {
    let unified = path.replace('\\', "/");
    let rooted = if unified.starts_with('/') {
        unified
    } else {
        format!("/{unified}")
    };
    let mut url = String::from("vscode://file");
    for byte in rooted.bytes() {
        if byte.is_ascii_alphanumeric() || b"/:-._~".contains(&byte) {
            url.push(byte as char);
        } else {
            url.push_str(&format!("%{byte:02X}"));
        }
    }
    url
}

#[cfg(test)]
mod tests {
    use super::vscode_url;

    #[test]
    fn caminho_vira_link_do_vscode_escapado() {
        assert_eq!(vscode_url("/Users/j/egeon"), "vscode://file/Users/j/egeon");
        assert_eq!(
            vscode_url("/tmp/minha pasta/ação"),
            "vscode://file/tmp/minha%20pasta/a%C3%A7%C3%A3o"
        );
        assert_eq!(
            vscode_url(r"C:\Users\j\egeon"),
            "vscode://file/C:/Users/j/egeon"
        );
    }
}

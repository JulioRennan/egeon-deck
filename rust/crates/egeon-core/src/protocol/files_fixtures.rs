//! Exemplos do contrato do editor de arquivos (decisão 94) que vão para as
//! fixtures do `/ui`.

use std::collections::BTreeMap;

use super::chat::ChatSend;
use super::files::*;
use super::message::{Command, CommandKind, Event, EventBody, Reply, Topic};
use crate::commons::ids::{NodeId, WorkbenchId};
use crate::features::syntax::service::{Doc, spans};

fn wb() -> WorkbenchId {
    WorkbenchId::new("7f3c2a").unwrap()
}

fn node(id: &str) -> NodeId {
    NodeId::new(id).unwrap()
}

/// O texto que a aba ainda não gravou, no `file_syntax`.
const TYPED: &str = "import { Money } from '../lib/money';\n\nexport const MAX_ITEMS = 10;\n";

/// As cores de verdade do texto: a UI testa contra o que o core manda.
fn syntax(path: &str, text: &str) -> Option<Syntax> {
    spans(path, text).map(|spans| Syntax { spans })
}

/// `MAX_ITEMS` vira `LIMITE` na linha 3 do `TYPED`.
fn typed_edit() -> TextEdit {
    TextEdit {
        from: [3, 13],
        to: [3, 22],
        text: "LIMITE".into(),
    }
}

/// A resposta de verdade à edição: o core abre a cópia e aplica.
fn edited_reply() -> Reply {
    let (mut doc, _) = Doc::open("src/checkout/cart.ts", TYPED.into(), 17);
    let colors = doc
        .apply(&[typed_edit()], 18)
        .unwrap_or_else(|_| panic!("a edição do exemplo cabe no texto"));
    let (from, to) = colors.lines.unzip();
    Reply::with(
        612,
        &FileSyntaxReply {
            rev: 18,
            spans: colors.spans,
            from,
            to,
        },
    )
}

fn changes_reply() -> FilesChangesReply {
    let mut cart = ChangedPath::new("src/checkout/cart.ts".into(), GitStatus::M);
    (cart.added, cart.removed) = (2, 1);
    cart.hunks = vec![DiffHunk {
        old: 12,
        new: 12,
        about: "export function total()".into(),
        lines: [
            " const a = 1;",
            "-return a;",
            "+const b = 2;",
            "+return a + b;",
        ]
        .map(str::to_owned)
        .to_vec(),
    }];
    let mut logo = ChangedPath::new("assets/logo.png".into(), GitStatus::R);
    logo.from = Some("logo.png".into());
    logo.binary = true;
    FilesChangesReply {
        files: vec![logo, cart],
    }
}

fn commits_reply() -> FilesCommitsReply {
    let commit = |sha: &str, subject: &str, mine| CommitEntry {
        sha: sha.into(),
        author: "Ana".into(),
        mine,
        at: "2026-12-22T14:02:00.000Z".into(),
        subject: subject.into(),
    };
    FilesCommitsReply {
        repo: true,
        branch: Some("deck-frete".into()),
        base: Some("main".into()),
        ahead: vec![commit("4bc93e9e", "feat: frete no carrinho", true)],
        before: vec![commit("cf4fe0a2", "fix: arredondamento", false)],
    }
}

fn turns_reply() -> FilesTurnsReply {
    FilesTurnsReply {
        repo: true,
        turns: vec![
            TurnEntry {
                id: "1798000600000-codex".into(),
                node: "codex".into(),
                started_at: "2026-12-22T14:10:00.000Z".into(),
                ended_at: None,
                files: None,
                added: 0,
                removed: 0,
                prompt: None,
                together: vec!["claude".into()],
            },
            TurnEntry {
                id: "1798000000000-claude".into(),
                node: "claude".into(),
                started_at: "2026-12-22T14:00:00.000Z".into(),
                ended_at: Some("2026-12-22T14:12:00.000Z".into()),
                files: Some(2),
                added: 14,
                removed: 3,
                prompt: Some("põe o frete no carrinho".into()),
                together: vec!["codex".into()],
            },
        ],
    }
}

pub(super) fn layout() -> EditorLayout {
    EditorLayout {
        side: true,
        side_width: 940.0,
        focused: 0,
        history: false,
        groups: vec![
            EditorGroup {
                tabs: vec![
                    "src/checkout/cart.ts".into(),
                    "src/checkout/cart.test.ts".into(),
                ],
                active: Some("src/checkout/cart.ts".into()),
            },
            // As outras duas espécies de aba (decisão 98): a prévia do
            // markdown e a prévia web.
            EditorGroup {
                tabs: vec![
                    "src/checkout/types.ts".into(),
                    "preview:docs/frete.md".into(),
                    "http://localhost:5173/checkout".into(),
                ],
                active: Some("preview:docs/frete.md".into()),
            },
        ],
        // A prévia web aberta pelo ⌥⌘-clique no terminal do `claude`; na
        // janela de prévia, o markdown do `egeon preview` do `revisor` e o
        // servidor de dev do `claude`.
        opened_by: BTreeMap::from([
            ("http://localhost:5173/checkout".into(), "claude".into()),
            ("preview:docs/plano.md".into(), "revisor".into()),
            ("http://localhost:4173/".into(), "claude".into()),
        ]),
        // A janela de prévia à vista, à parte do painel Arquivos (decisão
        // 101).
        pane: EditorPane::Preview,
        preview_width: 560.0,
        preview: PreviewTabs {
            tabs: vec![
                "preview:docs/plano.md".into(),
                "http://localhost:4173/".into(),
            ],
            active: Some("preview:docs/plano.md".into()),
        },
    }
}

/// A raiz da bancada `deck` nos exemplos do `egeon preview`.
pub(crate) const ROUTE_ROOT: &str = "/Users/x/deck";

/// Um exemplo da rota `POST /preview` (decisão 100): quem chama, a pasta dele
/// (relativa à raiz) e o corpo; o status e o JSON da resposta.
pub(crate) struct RouteExample {
    pub name: &'static str,
    pub origin: Option<&'static str>,
    pub cwd: &'static str,
    pub body: &'static str,
    pub status: u16,
    pub reply: serde_json::Value,
}

impl RouteExample {
    pub(super) fn to_json(&self) -> serde_json::Value {
        let cwd = if self.cwd.is_empty() {
            ROUTE_ROOT.to_owned()
        } else {
            format!("{ROUTE_ROOT}/{}", self.cwd)
        };
        serde_json::json!({
            "from": self.origin,
            "request": {"method": "POST", "target": format!("/preview?cwd={cwd}"), "body": self.body},
            "status": self.status,
            "reply": self.reply,
        })
    }
}

/// O `egeon preview` chamado dos terminais da bancada `deck`. O teste da rota
/// confere cada resposta contra estas.
pub(crate) fn preview_routes() -> Vec<RouteExample> {
    use serde_json::json;
    let ok = |tab: &str| json!({"ok": true, "tab": tab});
    let err = |error: &str| json!({"ok": false, "error": error});
    let ex = |name, origin, cwd, body, status, reply| RouteExample {
        name,
        origin,
        cwd,
        body,
        status,
        reply,
    };
    let claude = Some("deck/claude");
    vec![
        ex(
            "preview",
            claude,
            "docs",
            "plano.md",
            200,
            ok("preview:docs/plano.md"),
        ),
        ex(
            "preview_html",
            claude,
            "src",
            "../site/index.html",
            200,
            ok("preview:site/index.html"),
        ),
        ex(
            "preview_texto",
            claude,
            "",
            "src/main.rs",
            200,
            ok("src/main.rs"),
        ),
        ex(
            "preview_url",
            claude,
            "",
            "http://localhost:5173/",
            200,
            ok("http://localhost:5173/"),
        ),
        ex(
            "preview_fora",
            claude,
            "",
            "../fora.md",
            400,
            err("../fora.md está fora da pasta da bancada (/Users/x/deck)"),
        ),
        ex(
            "preview_nao_existe",
            claude,
            "docs",
            "rascunho.md",
            404,
            err("rascunho.md não existe"),
        ),
        ex(
            "preview_fora_de_bancada",
            None,
            "",
            "docs/plano.md",
            403,
            err("o egeon preview só abre de dentro de um terminal de bancada"),
        ),
    ]
}

pub fn commands() -> Vec<(&'static str, Command)> {
    let c = |id, kind| Command { id, kind };
    vec![
        (
            "subscribe_files",
            c(
                600,
                CommandKind::Subscribe {
                    topic: Topic::Files(wb()),
                },
            ),
        ),
        (
            "subscribe_file",
            c(
                601,
                CommandKind::Subscribe {
                    topic: Topic::File(wb(), "src/checkout/cart.ts".into()),
                },
            ),
        ),
        (
            "files_list",
            c(
                602,
                CommandKind::FilesList(FilesList {
                    workbench: wb(),
                    dir: "src/checkout".into(),
                }),
            ),
        ),
        (
            "files_find",
            c(
                603,
                CommandKind::FilesFind(FilesFind {
                    workbench: wb(),
                    query: "cart".into(),
                    limit: Some(50),
                }),
            ),
        ),
        (
            "files_search",
            c(
                604,
                CommandKind::FilesSearch(FilesSearch {
                    workbench: wb(),
                    query: "subtotal".into(),
                    regex: false,
                    case_sensitive: true,
                    limit: Some(500),
                }),
            ),
        ),
        (
            "file_write",
            c(
                605,
                CommandKind::FileWrite(FileWrite {
                    workbench: wb(),
                    path: "src/checkout/cart.ts".into(),
                    text: "import { Money } from '../lib/money';\n".into(),
                    version: "1797297477123-812".into(),
                    force: false,
                }),
            ),
        ),
        (
            "file_write_force",
            c(
                606,
                CommandKind::FileWrite(FileWrite {
                    workbench: wb(),
                    path: "src/checkout/cart.ts".into(),
                    text: "import { Money } from '../lib/money';\n".into(),
                    version: "1797297477123-812".into(),
                    force: true,
                }),
            ),
        ),
        (
            "file_symbols",
            c(
                607,
                CommandKind::FileSymbols(FileRef {
                    workbench: wb(),
                    path: "src/checkout/cart.ts".into(),
                }),
            ),
        ),
        (
            "files_layout",
            c(
                608,
                CommandKind::FilesLayout(FilesLayout {
                    workbench: wb(),
                    layout: layout(),
                }),
            ),
        ),
        (
            "preview_web",
            c(
                625,
                CommandKind::PreviewWeb(PreviewTabRef {
                    workbench: wb(),
                    tab: "preview:site/página inicial.html".into(),
                }),
            ),
        ),
        ("preview_web_close", c(626, CommandKind::PreviewWebClose)),
        (
            "preview_close",
            c(
                624,
                CommandKind::PreviewClose(PreviewTabRef {
                    workbench: wb(),
                    tab: "preview:docs/plano.md".into(),
                }),
            ),
        ),
        (
            "files_changes",
            c(
                620,
                CommandKind::FilesChanges(FilesChanges {
                    workbench: wb(),
                    range: ChangesRange::Turns {
                        from: "1798000000000-claude".into(),
                        to: "1798000600000-codex".into(),
                    },
                }),
            ),
        ),
        (
            "files_changes_commit",
            c(
                621,
                CommandKind::FilesChanges(FilesChanges {
                    workbench: wb(),
                    range: ChangesRange::Commit {
                        sha: "4bc93e9e".into(),
                    },
                }),
            ),
        ),
        (
            "files_commits",
            c(622, CommandKind::FilesCommits(FilesOf { workbench: wb() })),
        ),
        (
            "files_turns",
            c(623, CommandKind::FilesTurns(FilesOf { workbench: wb() })),
        ),
        (
            "file_syntax",
            c(
                610,
                CommandKind::FileSyntax(FileSyntax {
                    workbench: wb(),
                    path: "src/checkout/cart.ts".into(),
                    text: Some(TYPED.into()),
                    base: None,
                    edits: Vec::new(),
                    rev: 17,
                }),
            ),
        ),
        (
            "file_syntax_sem_gramatica",
            c(
                611,
                CommandKind::FileSyntax(FileSyntax {
                    workbench: wb(),
                    path: "notas.txt".into(),
                    text: Some("lembrar do arredondamento\n".into()),
                    base: None,
                    edits: Vec::new(),
                    rev: 3,
                }),
            ),
        ),
        (
            "file_syntax_edits",
            c(
                612,
                CommandKind::FileSyntax(FileSyntax {
                    workbench: wb(),
                    path: "src/checkout/cart.ts".into(),
                    text: None,
                    base: Some(17),
                    edits: vec![typed_edit()],
                    rev: 18,
                }),
            ),
        ),
        (
            "file_syntax_close",
            c(
                613,
                CommandKind::FileSyntaxClose(FileRef {
                    workbench: wb(),
                    path: "src/checkout/cart.ts".into(),
                }),
            ),
        ),
        (
            "chat_send_quotes",
            c(
                609,
                CommandKind::ChatSend(ChatSend {
                    workbench: wb(),
                    to: vec![node("claude")],
                    text: "isto não arredonda".into(),
                    quote: None,
                    private: false,
                    quotes: vec![Quote {
                        path: Some("src/checkout/cart.ts".into()),
                        from: Some(14),
                        to: Some(16),
                        ..Quote::default()
                    }],
                }),
            ),
        ),
        // A revisão da prévia (decisão 98): cada citação com o rótulo do chip e
        // o comentário; a da prévia web traz o trecho no lugar do arquivo, e a
        // última, os dois. O texto pode vir vazio.
        (
            "file_serve",
            c(
                615,
                CommandKind::FileServe(FileRef {
                    workbench: wb(),
                    path: "site/página inicial.html".into(),
                }),
            ),
        ),
        (
            "chat_send_quotes_comentario",
            c(
                614,
                CommandKind::ChatSend(ChatSend {
                    workbench: wb(),
                    to: vec![node("claude")],
                    text: String::new(),
                    quote: None,
                    private: false,
                    quotes: vec![
                        Quote {
                            path: Some("docs/spec-checkout.md".into()),
                            from: Some(7),
                            to: Some(9),
                            label: Some("spec-checkout.md › Regras de frete".into()),
                            comment: Some("acima de R$ 200 não é grátis?".into()),
                            ..Quote::default()
                        },
                        Quote {
                            label: Some("button.pagar · html".into()),
                            comment: Some("este botão some no celular".into()),
                            snippet: Some(
                                "button.pagar\n<button class=\"pagar\">Pagar</button>".into(),
                            ),
                            language: Some("html".into()),
                            ..Quote::default()
                        },
                        Quote {
                            path: Some("src/checkout/Pay.tsx".into()),
                            from: Some(12),
                            to: Some(12),
                            label: Some("Pay.tsx:12".into()),
                            snippet: Some("<button class=\"pagar\">".into()),
                            language: Some("html".into()),
                            ..Quote::default()
                        },
                    ],
                }),
            ),
        ),
    ]
}

pub fn replies() -> Vec<(&'static str, Reply)> {
    vec![
        (
            "files_list",
            Reply::with(
                602,
                &FilesListReply {
                    entries: vec![
                        DirEntry {
                            name: "fixtures".into(),
                            dir: true,
                        },
                        DirEntry {
                            name: "cart.test.ts".into(),
                            dir: false,
                        },
                        DirEntry {
                            name: "cart.ts".into(),
                            dir: false,
                        },
                        DirEntry {
                            name: "types.ts".into(),
                            dir: false,
                        },
                    ],
                },
            ),
        ),
        (
            "files_find",
            Reply::with(
                603,
                &FilesFindReply {
                    items: vec![
                        FoundFile {
                            path: "src/checkout/cart.ts".into(),
                            hits: vec![13, 14, 15, 16],
                        },
                        FoundFile {
                            path: "src/checkout/cart.test.ts".into(),
                            hits: vec![13, 14, 15, 16],
                        },
                    ],
                },
            ),
        ),
        (
            "files_search",
            Reply::with(
                604,
                &FilesSearchReply {
                    matches: vec![
                        SearchMatch {
                            path: "src/checkout/cart.ts".into(),
                            line: 14,
                            column: 9,
                            text: "  const subtotal = items.reduce(sum, Money.zero);".into(),
                        },
                        SearchMatch {
                            path: "src/checkout/cart.test.ts".into(),
                            line: 3,
                            column: 6,
                            text: "test('subtotal em Money', () => {".into(),
                        },
                    ],
                    truncated: false,
                },
            ),
        ),
        (
            "file_write",
            Reply::with(
                605,
                &FileWriteReply {
                    version: "1797297490001-838".into(),
                },
            ),
        ),
        (
            "file_symbols",
            Reply::with(
                607,
                &FileSymbolsReply {
                    symbols: vec![
                        Symbol {
                            name: "Cart".into(),
                            kind: SymbolKind::Class,
                            line: 5,
                        },
                        Symbol {
                            name: "subtotal".into(),
                            kind: SymbolKind::Method,
                            line: 14,
                        },
                        Symbol {
                            name: "CartItem".into(),
                            kind: SymbolKind::Type,
                            line: 30,
                        },
                        Symbol {
                            name: "emptyCart".into(),
                            kind: SymbolKind::Function,
                            line: 36,
                        },
                        Symbol {
                            name: "MAX_ITEMS".into(),
                            kind: SymbolKind::Const,
                            line: 3,
                        },
                    ],
                },
            ),
        ),
        ("files_layout", Reply::ok(608)),
        ("preview_close", Reply::ok(624)),
        (
            "preview_web",
            Reply::with(
                625,
                &FileServeReply {
                    url: crate::features::files::serve::url_of(52814, "site/página inicial.html"),
                },
            ),
        ),
        ("preview_web_close", Reply::ok(626)),
        ("files_changes", Reply::with(620, &changes_reply())),
        ("files_commits", Reply::with(622, &commits_reply())),
        ("files_turns", Reply::with(623, &turns_reply())),
        (
            "file_syntax",
            Reply::with(
                610,
                &FileSyntaxReply {
                    rev: 17,
                    spans: spans("src/checkout/cart.ts", TYPED),
                    from: None,
                    to: None,
                },
            ),
        ),
        ("file_syntax_edits", edited_reply()),
        ("file_syntax_resync", resync_reply(612)),
        ("file_syntax_close", Reply::ok(613)),
        (
            "file_syntax_sem_gramatica",
            Reply::with(
                611,
                &FileSyntaxReply {
                    rev: 3,
                    spans: None,
                    from: None,
                    to: None,
                },
            ),
        ),
        (
            "file_erro_conflito",
            error_reply(605, &FilesError::Conflict),
        ),
        (
            "file_erro_fora",
            Reply::err(607, "o arquivo está fora da pasta da bancada"),
        ),
        (
            "file_erro_nao_existe",
            Reply::err(607, "o arquivo não existe mais"),
        ),
        (
            "file_erro_grande",
            Reply::err(
                607,
                "o arquivo é grande demais para abrir aqui (mais de 2 MiB)",
            ),
        ),
        ("file_erro_binario", Reply::err(607, "o arquivo é binário")),
        (
            "file_serve",
            Reply::with(
                615,
                &FileServeReply {
                    url: crate::features::files::serve::url_of(52814, "site/página inicial.html"),
                },
            ),
        ),
        ("file_serve_fora", error_reply(615, &FilesError::Outside)),
        (
            "file_serve_nao_existe",
            error_reply(615, &FilesError::Missing),
        ),
    ]
}

pub fn events() -> Vec<(&'static str, Event)> {
    let status = BTreeMap::from([
        ("src/checkout/cart.ts".to_owned(), GitStatus::M),
        ("src/checkout/cart.test.ts".to_owned(), GitStatus::A),
        ("README.md".to_owned(), GitStatus::M),
        ("src/old.ts".to_owned(), GitStatus::D),
        // Pasta nova: uma chave só, valendo para tudo dentro.
        ("src/frete/".to_owned(), GitStatus::A),
    ]);
    let change = |path: &str, added, removed, at: &str| FileChange {
        path: path.into(),
        added,
        removed,
        at: at.into(),
    };
    let touched = BTreeMap::from([
        (
            "src/checkout/cart.ts".to_owned(),
            vec![node("claude"), node("revisor")],
        ),
        ("src/checkout/cart.test.ts".to_owned(), vec![node("claude")]),
        ("src/checkout/types.ts".to_owned(), vec![node("revisor")]),
        ("README.md".to_owned(), vec![node("codex")]),
    ]);
    let file = FileState {
        path: "src/checkout/cart.ts".into(),
        exists: true,
        binary: false,
        too_large: false,
        text: Some("import { Money } from '../lib/money';\n…".into()),
        version: Some("1797297477123-812".into()),
        language: "typescript".into(),
        lines: vec![
            LineOwner {
                from: 11,
                to: 12,
                node: node("claude"),
            },
            LineOwner {
                from: 14,
                to: 16,
                node: node("claude"),
            },
            LineOwner {
                from: 19,
                to: 20,
                node: node("revisor"),
            },
        ],
        last: Some(LastTouch {
            node: node("claude"),
            kind: TouchKind::Edit,
            at: "2026-12-14T14:02:11.000Z".into(),
        }),
        locked_by: None,
        history: vec![
            FileHistory::Edit {
                node: node("claude"),
                at: "2026-12-14T14:02:11.000Z".into(),
                from: Some(11),
                to: Some(15),
                added: 3,
                removed: 1,
                message: Some("r|u9".into()),
            },
            FileHistory::Read {
                node: node("revisor"),
                at: "2026-12-14T14:04:00.000Z".into(),
                message: Some("r|u12".into()),
            },
            FileHistory::Commit {
                sha: "a41f9c2".into(),
                author: "Julio".into(),
                mine: true,
                at: "2026-12-11T10:00:00.000Z".into(),
                subject: "carrinho: subtotal em Money".into(),
            },
        ],
        syntax: syntax(
            "src/checkout/cart.ts",
            "import { Money } from '../lib/money';\n…",
        ),
    };
    vec![
        (
            "files",
            Event {
                topic: Topic::Files(wb()),
                body: EventBody::Files(FilesState {
                    root: "/Users/x/loja/deck".into(),
                    branch: Some("deck-frete".into()),
                    status,
                    changes: vec![
                        NodeChanges {
                            node: node("claude"),
                            files: vec![
                                change("src/checkout/cart.ts", 3, 1, "2026-12-14T14:02:11.000Z"),
                                change(
                                    "src/checkout/cart.test.ts",
                                    18,
                                    0,
                                    "2026-12-14T14:02:40.000Z",
                                ),
                            ],
                        },
                        NodeChanges {
                            node: node("codex"),
                            files: vec![
                                change("src/frete/calc.ts", 40, 0, "2026-12-14T13:52:00.000Z"),
                                change("README.md", 2, 0, "2026-12-14T13:40:00.000Z"),
                            ],
                        },
                    ],
                    read_only: vec![NodeReads {
                        node: node("revisor"),
                        files: vec![
                            "src/checkout/types.ts".into(),
                            "src/checkout/cart.ts".into(),
                        ],
                    }],
                    touched,
                    layout: layout(),
                    // Os agentes do canvas, vivos ou não: o `revisor` também.
                    agents: vec![node("claude"), node("codex"), node("revisor")],
                    web_profile: Some(WebProfile {
                        name: "pessoal".into(),
                        id: "6F1C2A9E-3B7D-4E21-9C58-0A4B7D2E91F3".into(),
                    }),
                }),
            },
        ),
        (
            "files_fora_do_git",
            Event {
                topic: Topic::Files(wb()),
                body: EventBody::Files(FilesState {
                    root: "/Users/x/notas".into(),
                    branch: None,
                    status: BTreeMap::new(),
                    changes: Vec::new(),
                    read_only: Vec::new(),
                    touched: BTreeMap::new(),
                    layout: EditorLayout::default(),
                    agents: Vec::new(),
                    web_profile: Some(WebProfile {
                        name: "pessoal".into(),
                        id: "6F1C2A9E-3B7D-4E21-9C58-0A4B7D2E91F3".into(),
                    }),
                }),
            },
        ),
        (
            "file",
            Event {
                topic: Topic::File(wb(), "src/checkout/cart.ts".into()),
                body: EventBody::File(Box::new(file)),
            },
        ),
        (
            "file_travado",
            Event {
                topic: Topic::File(wb(), "src/checkout/cart.test.ts".into()),
                body: EventBody::File(Box::new(FileState {
                    path: "src/checkout/cart.test.ts".into(),
                    exists: true,
                    binary: false,
                    too_large: false,
                    text: Some("test('subtotal em Money', () => {\n});\n".into()),
                    version: Some("1797297480500-40".into()),
                    language: "typescript".into(),
                    lines: vec![LineOwner {
                        from: 1,
                        to: 2,
                        node: node("claude"),
                    }],
                    last: Some(LastTouch {
                        node: node("claude"),
                        kind: TouchKind::Edit,
                        at: "2026-12-14T14:02:40.000Z".into(),
                    }),
                    locked_by: Some(node("claude")),
                    history: Vec::new(),
                    syntax: syntax(
                        "src/checkout/cart.test.ts",
                        "test('subtotal em Money', () => {\n});\n",
                    ),
                })),
            },
        ),
        (
            "file_apagado",
            Event {
                topic: Topic::File(wb(), "src/old.ts".into()),
                body: EventBody::File(Box::new(FileState {
                    path: "src/old.ts".into(),
                    exists: false,
                    binary: false,
                    too_large: false,
                    text: None,
                    version: None,
                    language: "typescript".into(),
                    lines: Vec::new(),
                    last: None,
                    locked_by: None,
                    history: Vec::new(),
                    syntax: None,
                })),
            },
        ),
        (
            "file_binario",
            Event {
                topic: Topic::File(wb(), "assets/logo.png".into()),
                body: EventBody::File(Box::new(FileState {
                    path: "assets/logo.png".into(),
                    exists: true,
                    binary: true,
                    too_large: false,
                    text: None,
                    version: Some("1797297400000-20480".into()),
                    language: "plaintext".into(),
                    lines: Vec::new(),
                    last: None,
                    locked_by: None,
                    history: Vec::new(),
                    syntax: None,
                })),
            },
        ),
    ]
}

#[test]
fn topico_do_arquivo_codifica_o_caminho_como_segmento() {
    let topic = Topic::parse("file/7f3c2a/src%2Fcheckout%2Fcart%20novo.ts").unwrap();
    assert_eq!(topic, Topic::File(wb(), "src/checkout/cart novo.ts".into()));
    assert_eq!(
        String::from(topic),
        "file/7f3c2a/src%2Fcheckout%2Fcart%20novo.ts"
    );
    let accent = Topic::File(wb(), "docs/ação (1).md".into());
    assert_eq!(
        String::from(accent.clone()),
        "file/7f3c2a/docs%2Fa%C3%A7%C3%A3o%20(1).md"
    );
    assert_eq!(Topic::parse(&String::from(accent.clone())).unwrap(), accent);
    assert_eq!(Topic::parse("files/7f3c2a").unwrap(), Topic::Files(wb()));
    assert!(Topic::parse("file/7f3c2a/").is_err());
    assert!(Topic::parse("file/7f3c2a/a%2").is_err());
    assert!(Topic::parse("file/7f3c2a/%FF").is_err());
}

#[test]
fn so_o_conflito_leva_a_marca() {
    let conflict = serde_json::to_value(error_reply(1, &FilesError::Conflict)).unwrap();
    assert_eq!(
        conflict,
        serde_json::json!({"re": 1, "ok": false, "conflict": true,
            "error": "o arquivo mudou no disco desde que você abriu"})
    );
    let other = serde_json::to_value(error_reply(1, &FilesError::Binary)).unwrap();
    assert!(other.get("conflict").is_none());
}

#[test]
fn layout_ausente_ou_parcial_cai_no_padrao() {
    let layout: EditorLayout = serde_json::from_str("{}").unwrap();
    assert_eq!(layout, EditorLayout::default());
    let value = serde_json::to_value(EditorLayout::default()).unwrap();
    assert_eq!(
        value,
        serde_json::json!({"side": false, "sideWidth": 760.0, "focused": 0,
            "history": false, "groups": [{"tabs": [], "active": null}],
            "previewWidth": 560.0})
    );
    // A UI em Dart manda a largura como inteiro quando ela é redonda.
    let layout: EditorLayout = serde_json::from_str(r#"{"sideWidth": 900}"#).unwrap();
    assert_eq!(layout.side_width, 900.0);
}

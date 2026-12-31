# Egeon Deck

Um **canvas infinito onde cada nó é uma ferramenta de trabalho real** — terminal,
agente de IA, navegador. O ponto é dirigir vários agentes em paralelo: cada um
vive num terminal endereçável, recebe prompt por injeção e avisa quando precisa
de você.

## Estado: migração em curso

Nesta branch (`migracao-flutter`) o app está sendo reescrito de ponta a ponta,
**sem transição**: sai de Swift/AppKit e vai para Rust + Flutter.

```
rust/      o app novo, lado Rust — core, terminal, driver, montagem e o `egeon`
ui/        o app novo, lado Flutter — a interface
mobile/    o app do celular, que usa o Egeon do computador de longe (decisão 137)
relay/     o relay do acesso remoto: projeto à parte, que qualquer um baixa e sobe
           no próprio servidor (decisão 138)
packages/  o que os dois apps dividem: `egeon_ds` (o design system) e
           `egeon_client` (o cliente do socket e as entidades)
docs/      00-prior-art · 01-decisoes (ADRs) · 02-mvp · 03-spec-chat · migracao/
design/    a marca (logo, ícone) e o design system Graphite — o descritivo
site/      a página do projeto
```

Cada pasta tem o seu `CLAUDE.md`. O porte está completo e estável; daqui em
diante são ajustes. O app Swift saiu desta branch (continua na `main` e no
histórico do git).

## Onde está cada coisa

| Para saber | Leia |
|---|---|
| O que foi decidido na migração e o que ainda está aberto | `docs/migracao/3-proposta.html` |
| O que o app faz hoje, arquivo por arquivo, rota por rota | `docs/migracao/1-hoje.html` |
| Como o Swift está montado por dentro | `docs/migracao/2-arquitetura-atual.html` |
| Conceitos e funcionalidades do produto (era o `CLAUDE.md` do Swift) | `docs/produto.md` |
| Por que cada decisão antiga foi tomada | `docs/01-decisoes.md` |
| O que o socket aceita e responde (gerado do código) | `docs/catalogo-socket.html` · `docs/api/*.json` |
| A marca e o manual do design system | `design/README.md` |
| O Duo: as peças internas, os estados e o comportamento combinado | `docs/duo/maquina.md` |
| O Duo do ponto de vista de quem usa | `docs/duo/proposta.md` |
| O que está pensado para depois (não decidido) | `ROADMAP.md` |

## Os componentes do app novo

```
UI (Flutter) ──socket──▶ CORE (Rust) ──interfaces──▶ DRIVER (Rust, por plataforma)
                              │
                              └────interface de tela──▶ TERMINAL (Rust + libghostty-vt)
```

- **Core** — todas as lógicas do app, inclusive o protocolo do socket, arquivos,
  git e rede. Não conhece driver, terminal nem UI; define as interfaces.
- **Driver** — só o acesso ao sistema operacional que muda por plataforma (pty,
  processos, conexão local, notificação, TCC). Se precisa de `cfg` por sistema,
  é driver.
- **Terminal** — só o emulador. O pty é do driver.
- **UI** — mostra e captura gesto; é mais um cliente do socket, como o `egeon`
  e o `curl`. Sem bridge e sem FFI entre Dart e Rust.
- **Montagem** (`egeon-app`) — o executável do core, que a UI lança ao abrir e
  que roda sozinho sem janela.
- **Relay** (`egeon-relay`) — roda num servidor e repassa bytes cifrados entre o
  computador e o celular (decisão 138). Fica em `relay/`, fora do workspace, e
  não conhece o core. O core também não o conhece: fala com a interface
  `ports::relay`, que o crate `egeon-relay-client` implementa. Entre os dois só
  há o contrato de `relay/PROTOCOL.md`.

## Skills

- **`padrao-rust`** — os crates, core × driver, estrutura por features, regras
  de código. **Consultar antes de criar arquivo, crate ou dependência em `rust/`.**
- **`estrutura-flutter`** — features/core/commons/theme, papel de cada peça,
  lista de features, eventos. **Consultar antes de criar arquivo, widget, cubit
  ou dependência em `ui/`.**
- **`dev-por-feature`** — o app de dev de cada feature, do abrir ao apagar.
  **Consultar ao começar e ao encerrar uma feature.**
- `estrutura-de-modulos` e `protocolo-entre-agentes` — descrevem o Swift (na
  `main`). Úteis para entender de onde veio cada conceito.

## Regras da migração

- **O Swift saiu da árvore.** Para consultar o comportamento antigo, leia a
  `main` ou o histórico (`git show main:app/...`); não traga o código de volta.
- **Os arquivos de `~/.egeon` continuam abrindo.** Mesmos caminhos, mesmos
  formatos, com as migrações de formato que o Swift carrega.
- **O socket mantém as rotas de hoje** — agentes e scripts existentes não podem
  perceber a troca.
- **Decisão nova entra em `docs/migracao/3-proposta.html`** antes de virar
  código; nada vai para "decidido" sem passar pelo Julio.
- **Sem gerador de código no Dart** (`freezed`, `json_serializable`,
  `build_runner`…). No Rust, macros `derive` são aceitas.
- **O app novo tem identificador próprio** (`dev.duckcoder.egeondeck.next`) até
  o corte, para não se confundir com o Egeon estável em uso.

## Verificar

| Onde | Comando |
|---|---|
| `rust/` | `cargo fmt --all --check && cargo clippy --workspace --all-targets -- -D warnings && cargo test --workspace` |
| `relay/` | `cargo fmt --all --check && cargo clippy --workspace --all-targets -- -D warnings && cargo test --workspace` |
| `ui/` · `mobile/` · `packages/*` | `fvm flutter analyze && fvm flutter test`, em cada uma (o `egeon_ds` não tem testes próprios) |

**Enquanto trabalha, só os testes do que mudou; a suíte inteira, uma vez, no fim.**

1. Implementando, testando e revisando: os testes dos arquivos modificados e dos
   que cobrem o que eles fazem (`fvm flutter test test/features/<feature>`,
   `cargo test -p <crate> <módulo>`).
2. Só com a tarefa pronta, testada e revisada, a tabela acima inteira, antes do
   commit. Falhou algo: corrija, rode o que falhou e, no fim, a suíte de novo.

O app do celular tem dois flavors, que convivem no aparelho: `prod` ("Egeon", o
de verdade) e `dev` ("Egeon Dev", o que sai sem `--flavor`). O de verdade:
`cd mobile && fvm flutter build ios --release --flavor prod` (ou `apk`).

**Verificar é executar, compilar não é verificar.** O core roda sem janela e
responde pelo socket; quando houver rota, confira por `curl`, como se faz hoje
no Swift.

O Egeon estável instalado (`/Applications/Egeon Deck.app`, `~/.egeon/`) é o que
está em uso: não tocar no bundle nem nos arquivos dele.

Reinstalar o app novo (`ui/scripts/install.sh`, que fecha e reabre o
`/Applications/EgeonDeck.app`) **só quando o Julio pedir**: ele trabalha
dentro desse app, e terminar uma mudança não é motivo para reinstalar. O dev
(`ui/scripts/dev.sh`), ao contrário, se reconstrói e reabre ao fim de toda
mudança, para ele testar.

Cada feature tem o **seu** dev, com cor e etiqueta próprias no Dock:
`ui/scripts/feature.sh up <nome>` abre e reabre, `down <nome>` apaga quando a
tarefa acaba. A skill `dev-por-feature` diz como.

## Regras gerais

- **Branch fecha com o merge.** No GitHub só fica a `main`: mergeado o PR,
  apague a branch dele no remoto e a local (e a worktree, se houver). As
  `ci/<nome>` de validar o pipeline também saem quando o CI responder.
- **Comentário só de porquê** — decisão contraintuitiva, armadilha de
  plataforma. Nada de narrar código ou numerar etapas.
- **Onde se clica, o ponteiro diz** — mão em tudo que responde a clique; seta só
  onde se arrasta ou não há ação (ADR-048).
- **Português** em comentários, docs, logs e commits.
- **Toda mudança visível entra no `CHANGELOG.md`** no mesmo commit, em
  `[Unreleased]`, na seção certa (`Adicionado` · `Alterado` · `Corrigido` ·
  `Removido`), uma linha do ponto de vista de quem usa, com o ADR entre
  parênteses. Refactor, teste, docs internos e o trabalho de porte que não muda
  o que o usuário vê não entram. Formato Keep a Changelog, versões SemVer.
  **Versão só sobe com tag lançada a pedido**: sem pedido explícito de
  release/nova versão, tudo fica em `[Unreleased]`. O processo está em
  "Lançar uma versão", abaixo; o do Swift, em `docs/produto.md`.
- **Toda mudança no Duo verifica se muda comportamento** — código, texto enviado
  ao modelo, prazo ou tela. Compare com `docs/duo/maquina.md` (peças, estados e
  regras D1, D2…) e siga "Ao mudar o Duo". Mudou: diga quais regras, com o antes
  e o depois, e atualize o documento e o teste no mesmo commit; regra combinada
  só muda com o ok do Julio. Não mudou: escreva "Duo: sem mudança de
  comportamento" no commit.
- **Decisões viram ADR** em `docs/01-decisoes.md` — leia antes de propor rota
  para editor, portal de janela, tmux ou detecção de ociosidade: já custaram
  protótipo.
- Licença **AGPL-3.0-only** (copyleft de rede). Dependência incompatível —
  proprietária ou GPL-2-only — não entra, em Rust ou em Dart.

## Lançar uma versão

Decisão 52. O GitHub Actions (`.github/workflows/release.yml`) compila e a
máquina do Julio assina e publica (`scripts/release.sh`). Alvos por enquanto:
**macOS Apple Silicon** (`EgeonDeck-macos-arm64.zip`), **Linux x86_64**
(`EgeonDeck-linux-x86_64.AppImage` e `egeon-deck_X.Y.Z_amd64.deb`) e **Windows
x64** (`EgeonDeck-windows-x86_64.zip`, sem atualização automática). Só com
pedido explícito do Julio.

Beta é versão com sufixo (`2.0.0-beta.1`): sai como **pré-release**, fora da
"mais recente", e o atualizador de quem está na estável não a vê.

1. Versão igual nos dois lados: `version` do `[workspace.package]` em
   `rust/Cargo.toml` e `version:` do `ui/pubspec.yaml` (`2.0.0-beta.1+1`).
2. No `CHANGELOG.md`, o `[Unreleased]` vira `## [2.0.0-beta.1] - AAAA-MM-DD`
   (as notas da release saem dessa seção), com um `[Unreleased]` vazio em cima.
3. Verificação das duas pastas, commit e push.
4. `scripts/release.sh tag 2.0.0-beta.1`: confere versões e CHANGELOG e
   empurra a tag `v2.0.0-beta.1`, que dispara o CI.
5. Acompanhe: `gh run watch $(gh run list -w release -L 1 --json databaseId -q '.[0].databaseId')`.
   O último job cria a release como rascunho de pré-release.
6. `scripts/release.sh publish 2.0.0-beta.1`: reassina o app do macOS com o
   certificado `egeon-dev`, assina o zip e o AppImage com a chave do Keychain
   (`.sig`) e publica.

Para validar o pipeline sem release, empurre uma branch `ci/<nome>`: o CI
compila tudo e guarda os arquivos como artefatos do run, sem o job de release.
O mesmo container do CI roda local: `scripts/linux/run.sh scripts/linux/package.sh <arch>`
na arquitetura da máquina. O x86_64 emulado num Mac (`EGEON_LINUX_PLATFORM=linux/amd64`)
não roda o Zig sob o Rosetta nem o appimagetool: compile o libghostty-vt cruzado
no container ARM e passe a pasta em `EGEON_GHOSTTY_VT_DIR`; sai só o .deb.

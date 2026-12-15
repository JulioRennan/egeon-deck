# Contrato do socket — arquivos (decisão 94)

O maestro é o dono deste contrato. `core` implementa e grava os exemplos em
`rust/crates/egeon-core/fixtures/protocol/` (comandos, respostas e os dois
tópicos); `ui` lê os mesmos exemplos nos testes de contrato. Mudança aqui passa
pelo maestro.

O design está no canvas "Egeon — visualizador de arquivos", página
**Escolhidas**: artboards `CanvasSplit` (Split · canvas + editor), `ChatSplit`
(Split · chat + editor), `FilesMode` e `FilesModeTodas` (Tela inteira · modo
Arquivos). A seção "Preview no split" (`PreviewSpec`, `PreviewWeb`) fica para
depois e não entra aqui.

## O que é

Um editor de arquivos da bancada, que aparece de três jeitos com **o mesmo
grupo de editores** (as mesmas abas, a mesma divisão):

- ao lado do canvas (⌘⇧E, botão "Arquivos ao lado" da barra do canvas);
- ao lado do chat (⌘⇧E, o mesmo botão no cabeçalho da conversa);
- em tela inteira, o terceiro modo da bancada (⌥⌘3, "Arquivos").

O que o distingue de um editor comum é saber **quem mexeu em quê**: cada
arquivo diz qual agente o editou ou leu, as linhas que cada agente escreveu
ganham a cor dele na margem, a barra lateral agrupa as mudanças pendentes por
agente e o histórico do arquivo é a linha do tempo dos agentes e dos commits.

## De onde vem "quem mexeu"

Não há gancho novo nem registro novo: a fonte é **o histórico do chat** que o
core já guarda por nó (`ChatTurn` / `chat.jsonl`) e o turno ao vivo.

- O passo de ferramenta ganha o caminho absoluto do arquivo: campo novo
  `path` no `ChatStep` (tolerante: linhas antigas não têm), preenchido no
  Claude (`Edit`, `MultiEdit`, `Write`, `NotebookEdit`, `Read`) e no ACP
  (`acp/turn.rs`, que já acha o caminho). O `glyph` diz o tipo: `±` edição,
  `→` com `read …` leitura. Campo novo `write: true` (omitido quando falso)
  marca a escrita do arquivo inteiro: `Write` no Claude e, no ACP, a edição
  com `oldText` vazio ou nulo.
- A janela é **a conversa atual de cada agente** (o `conversationId` do nó):
  limpar o agente zera o que ele mexeu. Shell não entra (não tem turno).
- Só contam arquivos **dentro da raiz da bancada**; o caminho no contrato é
  sempre relativo a ela, com `/`.
- As contas de `+`/`−` vêm do `diff` do passo (`ChatStep::diff_counts`).

## Raiz, leitura e gravação

- Raiz = a pasta da bancada (a mesma do terminal novo). Caminho com `..` ou
  absoluto fora dela: erro "o arquivo está fora da pasta da bancada".
- Leitura: texto UTF-8 até **2 MiB**. Maior: `tooLarge: true`, sem `text`.
  Com byte nulo nos primeiros 8 KiB: `binary: true`, sem `text`. Fim de linha
  `\r\n` é preservado como está no disco (o core devolve o texto cru).
- `version` = `"<mtime em ms>-<tamanho>"`. Gravar manda a versão que a tela
  tem; se o disco mudou, erro de conflito (abaixo), a menos de `force: true`.
- Vigia: **o core consulta, não há driver novo**. Enquanto houver assinante,
  a cada ~1 s confere o `mtime`/tamanho dos arquivos com tópico aberto e, a
  cada ~2 s, o `git status` da bancada; só publica o que mudou.

## Tópico `files/<bancada>`

Empurrado ao assinar e a cada mudança: status do git, atividade dos agentes,
layout do editor.

```json
{
  "root": "/Users/x/loja/deck",
  "branch": "deck-frete",
  "status": {"src/checkout/cart.ts": "M", "src/checkout/cart.test.ts": "A",
             "README.md": "M", "src/old.ts": "D"},
  "changes": [
    {"node": "claude", "files": [
      {"path": "src/checkout/cart.ts", "added": 3, "removed": 1, "at": "2026-12-14T14:02:11.000Z"},
      {"path": "src/checkout/cart.test.ts", "added": 18, "removed": 0, "at": "2026-12-14T14:02:40.000Z"}]},
    {"node": "codex", "files": [
      {"path": "README.md", "added": 2, "removed": 0, "at": "2026-12-14T13:40:00.000Z"}]}
  ],
  "readOnly": [{"node": "revisor", "files": ["src/checkout/types.ts", "src/checkout/cart.ts"]}],
  "touched": {"src/checkout/cart.ts": ["claude", "revisor"],
              "src/checkout/cart.test.ts": ["claude"],
              "src/checkout/types.ts": ["revisor"],
              "README.md": ["codex"]},
  "layout": {
    "side": true, "sideWidth": 940, "focused": 0, "history": false,
    "groups": [
      {"tabs": ["src/checkout/cart.ts", "src/checkout/cart.test.ts"], "active": "src/checkout/cart.ts"},
      {"tabs": ["src/checkout/types.ts"], "active": "src/checkout/types.ts"}
    ]
  }
}
```

- `status`: o `git status --porcelain` em letras de uma posição: `M`
  modificado, `A` novo (inclui o não versionado), `D` apagado, `R` renomeado
  (a chave é o caminho novo), `C` em conflito. Fora do git: `{}` e `branch:
  null`.
- `changes`: as mudanças **pendentes** por agente — arquivos que o agente
  editou na conversa atual **e** que ainda aparecem no `status`. Os agentes na
  ordem da última edição (mais recente primeiro); dentro de cada um, os
  arquivos também. `added`/`removed` somam as edições daquele agente naquele
  arquivo feitas depois do último commit que tocou o arquivo. `at` é a última.
  Agente sem mudança pendente não aparece.
- `readOnly`: agentes que **só leram** arquivos na conversa atual (nenhuma
  edição pendente) — a linha "revisor só leu". Os arquivos, mais recente
  primeiro, até 20.
- `touched`: para cada arquivo, os agentes que o editaram ou leram na conversa
  atual, na ordem do mais recente — os quadradinhos na cor do agente na árvore.
- `layout`: o grupo de editores, **o mesmo nos três jeitos**. O core só guarda
  (no arquivo da bancada, campo `editor`) e devolve; quem muda é a UI pelo
  `files_layout`. `side`: o painel ao lado aberto (canvas e chat). `sideWidth`:
  a largura dele em px lógicos. `groups`: 1 ou 2 grupos (a divisão ⌘\ empilha
  o segundo embaixo no split e põe ao lado na tela inteira). `focused`: o
  índice do grupo com foco. `history`: o painel de histórico aberto. Bancada
  sem `editor` gravado: `{"side": false, "sideWidth": 760, "focused": 0,
  "history": false, "groups": [{"tabs": [], "active": null}]}`.

## Tópico `file/<bancada>/<caminho>`

Um por arquivo aberto numa aba (o caminho relativo, com `/`, codificado como
segmento de URL: `file/7f3c2a/src%2Fcheckout%2Fcart.ts`). Empurrado ao assinar
e quando o conteúdo no disco, a atribuição ou a trava mudam.

```json
{
  "path": "src/checkout/cart.ts",
  "exists": true, "binary": false, "tooLarge": false,
  "text": "import { Money } from '../lib/money';\n…",
  "version": "1797297477123-812",
  "language": "typescript",
  "lines": [
    {"from": 11, "to": 12, "node": "claude"},
    {"from": 14, "to": 16, "node": "claude"},
    {"from": 19, "to": 20, "node": "revisor"}
  ],
  "last": {"node": "claude", "kind": "edit", "at": "2026-12-14T14:02:11.000Z"},
  "lockedBy": null,
  "history": [
    {"kind": "edit", "node": "claude", "at": "2026-12-14T14:02:11.000Z",
     "from": 11, "to": 15, "added": 3, "removed": 1, "message": "r|u9"},
    {"kind": "read", "node": "revisor", "at": "2026-12-14T14:04:00.000Z", "message": "r|u12"},
    {"kind": "commit", "sha": "a41f9c2", "author": "Julio", "mine": true,
     "at": "2026-12-11T10:00:00.000Z", "subject": "carrinho: subtotal em Money"}
  ]
}
```

- `exists: false` (apagado no disco): sem `text`; a aba mostra "o arquivo foi
  apagado" e oferece fechar.
- `language`: pela extensão — `dart`, `rust`, `typescript`, `javascript`,
  `json`, `yaml`, `toml`, `markdown`, `python`, `go`, `swift`, `kotlin`,
  `java`, `c`, `cpp`, `shell`, `html`, `css`, `sql`, `plaintext`. Também é o
  nome que a barra de status mostra (a UI capitaliza: "TypeScript").
- `lines`: quem escreveu cada trecho, para a barra na cor do agente na margem.
  Linhas 1-based, `to` incluso, sem sobreposição, em ordem. Regra: as edições
  dos agentes na conversa atual, da mais antiga para a mais nova; para cada
  uma, as linhas `+` do diff são procuradas **pelo conteúdo** no texto atual
  (o primeiro bloco contíguo igual, ignorando espaço no fim da linha) e
  marcadas com o nó; a mais nova vence. `Write` marca o arquivo inteiro.
  Trecho que não se acha mais (alguém reescreveu) não marca nada — ancorar
  por conteúdo, nunca por número de linha (ADR-005b).
- `last`: o último agente que editou ou leu: "editado por claude há 2 min",
  "lido por revisor há 1 min". `null` se nenhum.
- `lockedBy`: o agente que **está no meio de um turno** e já editou este
  arquivo nesse turno. A aba fica só leitura ("somente leitura enquanto claude
  edita") até o turno acabar. `null` no resto.
- `history`: mais recente primeiro. `edit` e `read` dos agentes na conversa
  atual (`from`/`to`: o trecho achado pela mesma regra de `lines`, ausente se
  não achou; `message`: a chave da mensagem no chat, para "Ver turno na
  conversa"); `commit`: os 20 últimos commits que tocaram o arquivo (`git log
  --follow`), `mine` quando o e-mail do autor é o do `git config user.email`
  (a UI mostra "você").

## Comandos (`/ui`, `{"id", "cmd", …}`; resposta `{"re", "ok", …}`)

| cmd | campos | resposta |
|---|---|---|
| `files_list` | `workbench`, `dir` (`""` = raiz) | `{entries: [{name, dir}]}` — pastas primeiro, depois arquivos, cada grupo em ordem alfabética sem caixa; sem `.git` e sem o que o `.gitignore` ignora |
| `files_find` | `workbench`, `query`, `limit?` (50) | `{items: [{path, hits}]}` — busca difusa no nome e no caminho (para o ⌘P); `hits`: os índices (em caracteres) do `path` que casaram, para o negrito. Vazio: os arquivos com mudança pendente e os abertos recentemente primeiro. Respeita o `.gitignore` |
| `files_search` | `workbench`, `query`, `regex?`, `caseSensitive?`, `limit?` (500) | `{matches: [{path, line, column, text}], truncated}` — busca no conteúdo (⌘⇧F), respeitando o `.gitignore`; `text` é a linha, cortada em 240 caracteres; pula binário e arquivo acima de 2 MiB |
| `file_write` | `workbench`, `path`, `text`, `version`, `force?` | `{version}` — a versão nova. Erro de conflito se o disco mudou (abaixo) |
| `file_symbols` | `workbench`, `path` | `{symbols: [{name, kind, line}]}` — funções, classes, tipos e constantes de topo, por expressão regular por linguagem (para o `#` do ⌘P). `kind`: `function` · `class` · `type` · `const` · `method` |
| `files_layout` | `workbench`, `layout` (o objeto `layout` acima, inteiro) | ok. O estado novo chega pelo tópico |
| `chat_send` (existente) | campo novo `quotes?: [{path, from, to}]` | como hoje. O core lê as linhas do disco e põe, antes do texto, um bloco por citação: ``Em `src/checkout/cart.ts` (linhas 14–16):`` seguido do trecho num bloco de código com a linguagem |

Erros em português, do ponto de vista de quem usa:

- conflito: `"o arquivo mudou no disco desde que você abriu"`, com
  `"conflict": true` na resposta de erro (é por ele, não pelo texto, que a UI
  reconhece) — a UI oferece
  "Recarregar" (descarta o seu) e "Sobrescrever" (`force: true`);
- `"o arquivo está fora da pasta da bancada"`;
- `"o arquivo não existe mais"`;
- `"o arquivo é grande demais para abrir aqui (mais de 2 MiB)"`;
- `"o arquivo é binário"`.

## No chat

- A capa recolhida do turno (`GroupBlock`, `kind: "group"`) ganha `files:
  [{path, added, removed}]`: as edições (`±`, sem erro) com caminho dentro da
  raiz da bancada, relativo, somadas por arquivo na ordem do primeiro toque;
  omitido quando vazio. A UI mostra os chips embaixo da resposta.
- Comando `chat_reveal {workbench, node?, messageKey}`: alarga a janela da
  conversa até incluir a mensagem (passos de 60); os blocos saem pelo tópico
  antes do `ok`. Chave que não existe: erro. É o "Ver turno na conversa" do
  histórico do arquivo.

## Na tela (só a UI)

- **Abrir um arquivo**: clicar num arquivo da árvore, do ⌘P, da busca, das
  mudanças, ou num passo `±`/`read` do chat ou do card abre na aba do grupo com
  foco (e abre o painel ao lado, se estiver fechado). ⌘-clique (ou ⌘↵ no ⌘P)
  abre no outro grupo, criando a divisão se não houver.
- **Fechar a última aba** de um grupo que não é o único tira a divisão.
- **Selecionar linhas** mostra a pastilha "Citar no composer" · "Mandar para
  <agente>": citar põe o chip `cart.ts:14–16` no composer da conversa aberta
  (no chat) e "Mandar para" abre a conversa do agente que escreveu aquelas
  linhas (ou do agente da conversa aberta) com o chip no composer. O chip vai
  no `chat_send` como `quotes`.
- **Editar**: o buffer não salvo é da UI (o ponto na aba); ⌘S grava. Mudou no
  disco sem edição local: recarrega sozinho. Com edição local: faixa de
  conflito com Recarregar / Manter o meu (que grava com `force` no próximo ⌘S).
- **Card do agente no canvas**: quando o arquivo da aba ativa foi editado ou
  lido por aquele agente, o card mostra a pastilha "<arquivo> aberto à direita".

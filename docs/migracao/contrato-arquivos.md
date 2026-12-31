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
- Leitura: texto UTF-8 até **2 MiB**. Maior: `too_large: true`, sem `text`.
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
  "read_only": [{"node": "revisor", "files": ["src/checkout/types.ts", "src/checkout/cart.ts"]}],
  "touched": {"src/checkout/cart.ts": ["claude", "revisor"],
              "src/checkout/cart.test.ts": ["claude"],
              "src/checkout/types.ts": ["revisor"],
              "README.md": ["codex"]},
  "layout": {
    "side": true, "side_width": 940, "focused": 0, "history": false,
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
- `read_only`: agentes que **só leram** arquivos na conversa atual (nenhuma
  edição pendente) — a linha "revisor só leu". Os arquivos, mais recente
  primeiro, até 20.
- `touched`: para cada arquivo, os agentes que o editaram ou leram na conversa
  atual, na ordem do mais recente — os quadradinhos na cor do agente na árvore.
- `layout`: o grupo de editores, **o mesmo nos três jeitos**. O core só guarda
  (no arquivo da bancada, campo `editor`) e devolve; quem muda é a UI pelo
  `files_layout`. `side`: o painel ao lado aberto (canvas e chat). `side_width`:
  a largura dele em px lógicos. `groups`: 1 ou 2 grupos (a divisão ⌘\ empilha
  o segundo embaixo no split e põe ao lado na tela inteira). `focused`: o
  índice do grupo com foco. `history`: o painel de histórico aberto. Bancada
  sem `editor` gravado: `{"side": false, "side_width": 760, "focused": 0,
  "history": false, "groups": [{"tabs": [], "active": null}]}`.

## Tópico `file/<bancada>/<caminho>`

Um por arquivo aberto numa aba (o caminho relativo, com `/`, codificado como
segmento de URL: `file/7f3c2a/src%2Fcheckout%2Fcart.ts`). Empurrado ao assinar
e quando o conteúdo no disco, a atribuição ou a trava mudam.

```json
{
  "path": "src/checkout/cart.ts",
  "exists": true, "binary": false, "too_large": false,
  "text": "import { Money } from '../lib/money';\n…",
  "version": "1797297477123-812",
  "language": "typescript",
  "lines": [
    {"from": 11, "to": 12, "node": "claude"},
    {"from": 14, "to": 16, "node": "claude"},
    {"from": 19, "to": 20, "node": "revisor"}
  ],
  "last": {"node": "claude", "kind": "edit", "at": "2026-12-14T14:02:11.000Z"},
  "locked_by": null,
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
- `locked_by`: o agente que **está no meio de um turno** e já editou este
  arquivo nesse turno. A aba fica só leitura até o turno acabar, e
  a UI só avisa quem tenta digitar (decisão 123). `null` no resto.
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
| `files_search` | `workbench`, `query`, `regex?`, `case_sensitive?`, `limit?` (500) | `{matches: [{path, line, column, text}], truncated}` — busca no conteúdo (⌘⇧F), respeitando o `.gitignore`; `text` é a linha, cortada em 240 caracteres; pula binário e arquivo acima de 2 MiB |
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

### Commits, diffs e turnos (decisão 124)

| Comando | Pede | Responde |
|---|---|---|
| `files_changes` | `workbench`, `range` | `files`: `[{path, from?, status, added, removed, binary?, truncated?, hunks}]` |
| `files_commits` | `workbench` | `repo`, `branch`, `base`, `ahead`, `before`: `[{sha, author, mine, at, subject}]` |
| `files_turns` | `workbench` | `repo`, `turns`: `[{id, node, started_at, ended_at, files, added, removed, prompt, together}]`, do mais novo ao mais velho |

- `range` é `{"kind": "pending"}`, `{"kind": "branch"}`, `{"kind": "commit",
  "sha"}` ou `{"kind": "turns", "from", "to"}` (do começo do primeiro ao fim do
  segundo; em curso, a pasta como está).
- `hunks`: `[{old, new, about?, lines}]`, cada linha com ` `, `+` ou `-` na
  frente.
- Limites: 3000 linhas por arquivo e 40000 no total (`truncated`), linha de
  1000 caracteres, arquivo novo até 512 KB.
- `base` nulo: a branch é a própria base. `files` nulo: o turno está em curso.
- `together`: quem trabalhava na mesma pasta ao mesmo tempo; as mudanças dele
  estão no mesmo diff.

## No chat

- A capa recolhida do turno (`GroupBlock`, `kind: "group"`) ganha `files:
  [{path, added, removed}]`: as edições (`±`, sem erro) com caminho dentro da
  raiz da bancada, relativo, somadas por arquivo na ordem do primeiro toque;
  omitido quando vazio. A UI mostra os chips embaixo da resposta.
- Comando `chat_reveal {workbench, node?, message_key}`: alarga a janela da
  conversa até incluir a mensagem (passos de 60); os blocos saem pelo tópico
  antes do `ok`. Chave que não existe: erro. É o "Ver turno na conversa" do
  histórico do arquivo.

## Na tela (só a UI)

- **Abrir um arquivo**: clicar num arquivo da árvore, do ⌘P, da busca, das
  mudanças, ou num passo `±`/`read` do chat ou do card abre na aba do grupo com
  foco (e abre o painel ao lado, se estiver fechado). ⌘-clique (ou ⌘↵ no ⌘P)
  abre no outro grupo, criando a divisão se não houver.
- **Fechar a última aba** de um grupo que não é o único tira a divisão.
- **Selecionar linhas** mostra "Pedir mudança", que abre a caixa de comentário
  da prévia (decisão 125). O pedido vai num `chat_send` com `private: true` e uma
  `quote` por comentário: `path/from/to` no editor; no diff, `snippet` com
  `language: "diff"`, cuja primeira linha diz o arquivo e a origem. O andamento
  vem do `activity.state` do agente em `workbench/<bancada>/nodes`; não há
  comando nem tópico novo.
- **Editar**: o buffer não salvo é da UI (o ponto na aba); ⌘S grava. Mudou no
  disco sem edição local: recarrega sozinho. Com edição local: faixa de
  conflito com Recarregar / Manter o meu (que grava com `force` no próximo ⌘S).
- **Card do agente no canvas**: quando o arquivo da aba ativa foi editado ou
  lido por aquele agente, o card mostra a pastilha "<arquivo> aberto à direita".

## Cores pelo tree-sitter (decisão 96)

O core Rust analisa o texto com tree-sitter (gramática e `highlights.scm` de
cada linguagem, crates MIT/Apache) e manda os trechos coloridos; a UI só pinta.
Sem servidor de linguagem, sem lint.

### O formato dos trechos

`spans` é uma lista plana de inteiros, de quatro em quatro:
`[linha, coluna, tamanho, tipo, …]`.

- `linha`: 1-based, como o resto do contrato. `coluna` e `tamanho`: em
  unidades UTF-16 (o índice de `String` do Dart), coluna 0-based.
- Um trecho nunca cruza linha: o core quebra comentário e string de várias
  linhas em um trecho por linha. Ordenados, sem sobreposição (captura
  aninhada: a mais interna vence). Texto sem trecho é `root`.
- `tipo` é o índice nesta lista fixa (não vai no fio):

| # | tipo | exemplos de captura do `highlights.scm` |
|---|---|---|
| 0 | `comment` | comment, comment.doc |
| 1 | `keyword` | keyword.*, conditional, repeat, include, storageclass |
| 2 | `string` | string, string.special, character |
| 3 | `escape` | string.escape, string.regexp |
| 4 | `number` | number, float |
| 5 | `constant` | constant, constant.builtin, boolean, enum member |
| 6 | `function` | function, function.call, method, method.call, constructor |
| 7 | `type` | type, type.builtin, class, interface |
| 8 | `variable` | variable (o que sobra) |
| 9 | `parameter` | variable.parameter, parameter |
| 10 | `property` | property, field, variable.member |
| 11 | `builtin` | variable.builtin (`self`, `this`), function.builtin |
| 12 | `namespace` | module, namespace |
| 13 | `macro` | function.macro, attribute (`#[derive]`, `@override`) |
| 14 | `operator` | operator |
| 15 | `punctuation` | punctuation.* |
| 16 | `tag` | tag (html, jsx), markup.heading |
| 17 | `attribute` | tag.attribute |
| 18 | `label` | label, lifetime |

Captura desconhecida cai pelo prefixo (`keyword.return` → `keyword`); sem
prefixo conhecido, não vira trecho.

### No tópico `file/<bancada>/<caminho>`

Campo novo `syntax`, as cores do texto **do disco** (o `text` do tópico):

```json
"syntax": {"spans": [1, 0, 6, 1, 1, 7, 1, 15, 1, 9, 5, 7, 1, 15, 1, 15,
                     1, 17, 4, 1, 1, 22, 14, 2, 1, 36, 1, 15]}
```

(A primeira linha do exemplo do tópico, `import { Money } from '../lib/money';`:
`import` é keyword, `{` pontuação, `Money` tipo, `from` keyword, a string e o
`;`. Os exemplos completos estão nas fixtures `file_syntax`.)

`null` quando não há gramática para a linguagem, o arquivo é `binary`,
`too_large` ou passa de 1 MiB de texto: aí a UI pinta como hoje (highlight.js),
e esse é o reserva para toda linguagem sem gramática.

### Comando `file_syntax`

Para o texto que está na aba e ainda não foi gravado.

```json
{"id": 41, "cmd": "file_syntax", "workbench": "7f3c2a",
 "path": "src/checkout/cart.ts", "text": "import …", "rev": 17}
→ {"re": 41, "ok": true, "rev": 17, "spans": [...]}
```

- A linguagem vem do caminho, como no tópico. Sem gramática: `"spans": null`.
- `rev` é da UI (cresce a cada mudança da aba) e volta igual: a UI descarta
  resposta de `rev` antiga.
- A UI manda depois de uma pausa curta na digitação (~120 ms) e, até a
  resposta chegar, mantém os trechos antigos nas linhas que não mudaram.
- O caminho passa pela mesma checagem da raiz da bancada que o `file_write`
  (erro "fora da pasta da bancada"); o arquivo não precisa existir no disco.

## Desempenho (rodada de 2026-12-15)

### `file_syntax` incremental

A aba deixa de mandar o texto inteiro a cada pausa. O core guarda, por
conexão, a cópia do texto da aba e a árvore do tree-sitter, e refaz só o que a
edição mudou.

Primeira vez (ou depois de `resync`): `text` inteiro, como antes, e a resposta
traz os trechos do arquivo todo.

Depois: `base` (a `rev` que o core já tem) e `edits`, em ordem, cada um sobre o
texto resultante do anterior. Posições em linha 1-based e coluna UTF-16
0-based, como nos trechos.

```json
{"id": 42, "cmd": "file_syntax", "workbench": "7f3c2a",
 "path": "src/checkout/cart.ts", "base": 17, "rev": 18,
 "edits": [{"from": [3, 13], "to": [3, 22], "text": "LIMITE"}]}
→ {"re": 42, "ok": true, "rev": 18, "from": 3, "to": 3,
   "spans": [3, 0, 6, 1, 3, 7, 5, 1, 3, 13, 6, 5, …]}
```

- `from`/`to` da resposta: as linhas (do texto novo, `to` incluso) cujos
  trechos a UI troca pelos `spans` que vieram; as outras ficam como estão,
  deslocadas pelo número de linhas que a edição somou ou tirou. Sem `from`/`to`,
  `spans` é o arquivo todo.
- O core cobre ao menos as linhas editadas e o que a árvore diz que mudou
  (um `/*` aberto recolore até o fim).
- `base` que o core não tem (reiniciou, outra conexão, rev perdida):
  `{"re": 42, "ok": false, "resync": true}`, e a UI manda o texto inteiro.
- `file_syntax_close {workbench, path}` solta a cópia quando a aba fecha; a
  conexão que cai solta todas as dela.
- Gravar não muda nada aqui: a cópia segue a aba, não o disco.

### `files/<bancada>` só com o editor visível

O tópico `files/<bancada>` (e com ele o `git status` a cada 2 s) é assinado só
enquanto o editor está na tela — ao lado do canvas ou do chat, ou no modo
Arquivos. A pastilha do card ("aberto à direita") e a decisão de assinar
leem `workspaces` › `workbenches[].editor`: o mesmo objeto `layout` do
`files/<bancada>` (`side`, `side_width`, `focused`, `history`, `groups`),
ausente = o padrão (`side: false`, sem abas). Muda o `workspaces` só quando o
layout muda (abrir, fechar, trocar aba), nunca com o disco ou o git.

### Rajada de gravações

Quando um agente grava o mesmo arquivo várias vezes seguidas, o core junta as
mudanças de disco e publica o `file/<bancada>/<caminho>` no máximo uma vez a
cada 300 ms por arquivo (a última versão sempre sai).

### Pasta não versionada numa chave só

O `git status` do core roda com `--untracked-files=normal`: pasta nova, fora
do git, vem numa chave só, terminada em `/` (`"target/": "A"`), valendo para
ela e tudo dentro. A UI marca os descendentes pela pasta mais próxima com
chave. As mudanças por agente (`changes`) continuam listando o arquivo que o
agente criou dentro de pasta nova: o core acha o "pendente" dele pela pasta mãe.

## Preview (decisão 98)

Duas abas novas no grupo de editores, ao lado das de arquivo: a **prévia de
markdown** (artboard PreviewSpec) e a **prévia web** (artboard PreviewWeb).
Valem nos três lugares do editor (ao lado do canvas, ao lado do chat e no
modo Arquivos).

### Abas no layout

`groups[].tabs` e `active` continuam strings; o tipo vem do começo:

| aba | é |
|---|---|
| `src/a.ts` | arquivo, no editor (como hoje) |
| `preview:docs/spec.md` | a prévia do markdown `docs/spec.md` |
| `http://…` ou `https://…` | a prévia web daquela URL |

O core guarda as três; só confere a raiz da bancada nas duas primeiras. A
prévia de markdown assina o mesmo `file/<bancada>/<caminho>` do arquivo (o
texto e quem mexeu); não há tópico novo. A prévia web é toda da UI.

### Prévia de markdown

- Abre por "Abrir prévia" na aba do `.md` (⌘⇧V, Ctrl+Shift+V fora do macOS,
  como no VS Code), pelo ⌘P (`>` Abrir prévia) ou por clique num `.md` com ⌥.
- Desenha o markdown (o mesmo desenho da prosa do chat, levado para
  `commons`), com o índice "Neste documento" à direita pelos títulos, e se
  atualiza quando o arquivo muda no disco, mantendo a rolagem.
- `> [!QUESTION]` (alerta no estilo do GitHub) vira o bloco de pergunta
  aberta, com "Responder"; os outros alertas (`NOTE`, `TIP`, `WARNING`) viram
  blocos com a cor deles.
- **Revisão**: selecionar texto (ou clicar no marcador de uma seção) abre o
  "Comentário em <seção> para <agente>". "Enviar agora" (⌘↵) manda na hora;
  "Adicionar à revisão" (↵) junta. Com comentário juntado, a barra de vidro no
  pé ("N comentários na revisão para <agente>", Descartar / Enviar revisão)
  manda todos num `chat_send` só, cada um como uma `quote` (o trecho citado e
  o caminho, rótulo `arquivo › seção`) seguida do comentário. O agente de
  destino é o último que editou o arquivo (`last`), senão o da conversa em
  foco; troca-se pelo nome no cabeçalho do comentário.
- A revisão pendente vive só na tela (por bancada e arquivo, em memória), e o
  chat do agente mostra a linha "N comentários esperando na revisão de
  <arquivo>" enquanto ela existir.

### Prévia web

- Abre por clique (com ⌥) num link `http://localhost…`/`127.0.0.1` no terminal
  ou no chat, pelo ⌘P (`>` Abrir prévia web) ou digitando a URL na barra da
  aba. A página é a mesma superfície nativa do nó web (`WebSurface`).
- Barra: voltar, recarregar (⌘R com o foco na aba), a URL, largura
  (computador, tablet 768, celular 390) e "Escolher elemento".
- **Recarrega sozinha** quando um agente da bancada grava um arquivo (as
  mudanças de `files/<bancada>`), com uma pausa de 300 ms; a barra mostra
  "recarrega quando <agente> salva" e o pé, "recarregado há N s · <arquivo>".
- **Escolher elemento**: realça o elemento sob o mouse e, no clique, mostra o
  rótulo `tag.classe · arquivo:linha` e o menu Citar no composer / Mandar para
  <agente> / Abrir <arquivo>. O `arquivo:linha` vem quando a página o expõe
  (atributos `data-inspector-*`/`data-source` de plugins de dev, ou o
  `_debugSource` do React em modo de desenvolvimento); sem ele, a citação leva
  o seletor e o `outerHTML` cortado, e o "Abrir" some.
- **Console** no pé: o número de avisos e erros da página, e a lista ao clicar.
- O card do agente que abriu a URL mostra a pastilha "localhost:5173 aberto à
  direita" (a mesma do arquivo).

### Citações com comentário e chip na bolha (decisão 98)

- `chat_send.quotes[]` ganha dois campos opcionais: `label` (o rótulo do chip,
  ex. `spec-checkout.md › Regras de frete`) e `comment` (o comentário daquele
  trecho). Com `comment`, o core monta, para cada citação na ordem, o bloco
  ``Em `docs/spec-checkout.md` (linhas 7–9):`` + o trecho + o comentário, e só
  depois o `text` (que pode vir vazio quando tudo está nos comentários). Sem
  `comment`, como hoje (citações antes do texto).
- Citação da prévia web: `quotes[]` aceita, no lugar de `path/from/to`,
  `snippet` (o texto a citar, ex. o seletor e o `outerHTML` cortado) e
  `language` (`html`); com `path/from/to` presentes também, o core cita as
  linhas do arquivo e põe o `snippet` junto.
- O bloco `user` do chat guarda as citações que vieram: `quotes: [{path?,
  from?, to?, label?, comment?}]` e o `text` só com o que foi digitado, para a bolha mostrar o chip (`label`, ou
  `caminho:from–to`) no lugar do bloco de código; o texto que vai ao agente não
  muda.
- O markdown da prévia é lido pela UI (o mesmo leitor da prosa do chat); o
  core não ganha parser de markdown.

### ⌥⌘-clique em link local no terminal

O ⌘-clique num link do terminal continua abrindo no navegador (resolvido no
core, `open_link`). Com ⌥⌘, se o link é `http(s)://localhost`, `127.0.0.1`
ou `0.0.0.0` (qualquer porta), o core põe a URL como aba no grupo em foco do
layout da bancada, ativa, e abre o painel ao lado (`side: true`), publicando o
`files/<bancada>` e o `workspaces` como numa mudança de layout. O nó do
terminal clicado vira o "quem abriu" da aba, para a pastilha do card (campo
`opened_by: {"<url>": "<nó>"}` no layout, opcional). Link que não é local
abre no navegador, como o ⌘-clique.

### `.md` e `.html` abrem na prévia (2026-12-15)

- Abrir um `.md` ou `.html`/`.htm` pela árvore, pelo ⌘P, pelos chips do chat
  ou pelas mudanças abre a aba `preview:<caminho>`; ⌥-clique abre o texto no
  editor. ⌘⇧V alterna entre a prévia e o texto na mesma posição do grupo.
- `preview:<caminho>.html` é a prévia web do arquivo local: a mesma tela da
  prévia web (barra, larguras, console, escolher elemento), com a página
  carregada de `file://` e leitura liberada para a pasta da bancada (CSS, JS e
  imagens relativos funcionam). Recarrega quando o arquivo ou outro arquivo da
  bancada muda no disco (as mudanças de `files/<bancada>`), com a mesma pausa
  de 300 ms. O campo de endereço mostra o caminho relativo e não é editável.
- A prévia de markdown usa a largura do painel: sem coluna máxima, com a
  margem lateral do design (40 à direita, 56 à esquerda, para os marcadores) e
  o índice "Neste documento" à direita quando couber.

### Agentes da bancada no `files/<bancada>`

O tópico `files/<bancada>` ganha `agents: ["claude", "revisor", …]`: os nós
de agente da bancada (ids, na ordem do canvas), vivos ou não. É a lista de
destinos da revisão; a UI não monta essa lista por conta
própria. Republica quando um nó de agente entra, sai ou é renomeado. Ordem do
destino padrão: o escolhido, o da revisão pendente, o último que editou o
arquivo, o da conversa em foco, e então o primeiro de `agents`.

## Servidor do `.html` (decisão 99)

A prévia de `preview:<caminho>.html` deixa o `file://` e abre o arquivo por
HTTP, como num navegador com servidor (o Live Server do VS Code).

### Comando

- `{"id", "cmd": "file_serve", "workbench", "path"}` →
  `{"re", "ok": true, "url": "http://127.0.0.1:<porta>/<caminho>"}`. Sobe o
  servidor da bancada se ainda não houver; chamar de novo devolve a mesma porta.
  `path` relativo à raiz da bancada, com os segmentos codificados na URL.
  Caminho fora da raiz ou inexistente: `{"ok": false, "error"}`.
- O servidor vive enquanto a bancada estiver aberta no core; a porta é livre,
  escolhida ao subir, e não é gravada em disco.

### O servidor

- Só em `127.0.0.1`, só `GET` e `HEAD`; o resto é `405`.
- Raiz = a raiz da bancada. O caminho é normalizado e resolvido (inclusive
  links simbólicos); o que cai fora da raiz é `404`. Pasta serve o
  `index.html` dela; pasta sem ele é `404` (sem listagem).
- `Content-Type` pela extensão (html, css, js/mjs, json, svg, png, jpg, gif,
  webp, ico, woff/woff2, wasm, txt; o resto `application/octet-stream`),
  `Cache-Control: no-store`.
- Recarregar: em toda resposta `text/html` o servidor injeta
  `<script src="/__egeon/reload.js"></script>` antes do `</body>` (ou no fim,
  se não houver). O script abre `GET /__egeon/events` (SSE) e recarrega a
  página no evento `reload`. O servidor manda `reload` a cada mudança de
  arquivo sob a raiz — qualquer autor —, com pausa de 150 ms para juntar
  rajadas; ignora `.git/` e `node_modules/`. O prefixo `/__egeon/` é do
  servidor e não serve arquivo da bancada.

### Na UI

- A aba `preview:<caminho>.html` pede `file_serve` e carrega a `url` na mesma
  prévia web (barra, larguras, console, escolher elemento). Sai o
  `loadFileURL` e o recarregar da UI por `files/<bancada>` para essas abas: quem
  recarrega é o script do servidor. O campo de endereço continua mostrando o
  caminho relativo, não editável. "Abrir no navegador" abre a mesma `url`.
- No Windows e no Linux, onde a prévia ainda não existe, a aba oferece "Abrir no
  navegador" com a `url` do servidor.

### Perfil web da prévia (decisão 99)

`files/<bancada>` ganha `"web_profile": {"name": "pessoal", "id": "<UUID>"}`:
o perfil persistente de `web-profiles.json` que a prévia web usa, para abrir
claude.ai, Figma e o que exigir login já logado. O core resolve pelo mesmo
caminho do nó web (`web_profile_id` do perfil padrão, criado e gravado se
faltar), então a prévia e um nó web "pessoal" dividem o mesmo login. Sem o
campo (core antigo), a UI usa o perfil próprio da prévia.

## O agente abre a prévia (decisão 100)

### O comando

- `egeon preview <caminho|url>`, de dentro de um terminal da bancada. O
  `egeon` se identifica como nos outros comandos (o nó que chama, pelo pid do
  par). A rota é `POST /preview?cwd=<pasta atual de quem chama>`, com o
  caminho ou a URL no corpo, como o agente escreveu; casa pelo caminho exato,
  antes das rotas do Swift. Os exemplos estão em
  `rust/crates/egeon-core/fixtures/protocol/routes.json`.
- Status: 200 com a aba; 400 fora da raiz, pasta, URL que não é http(s) ou
  corpo vazio; 404 arquivo inexistente; 403 fora de um terminal de bancada.
  O `egeon` sai com 22 nos erros, como nos outros comandos.
- `caminho` é relativo ao diretório atual de quem chama ou absoluto, e precisa
  cair dentro da raiz da bancada; vira a aba `preview:<caminho relativo à raiz>`
  (vale para `.md`, `.html`/`.htm`; outro tipo de arquivo abre a aba de texto).
  `url` `http(s)://` vira a aba da URL.
- Efeito no core, como no ⌥⌘-clique: a aba entra no grupo em foco do layout
  (se já está aberta em qualquer grupo, só fica ativa lá, com o foco indo para esse grupo), fica ativa, o painel abre ao lado
  (`side: true`) e `opened_by[<aba>] = <nó>`; publica `files/<bancada>` e
  `workspaces`.
- Acionar a prévia é acionar a janela fora do editor, à direita: se a bancada
  está com `view: files` (o editor em tela inteira), o `view` dela volta a
  `canvas` (o core não guarda o modo anterior ao editor) e `workspaces` sai,
  mesmo que o layout já estivesse igual. Só a bancada da prévia muda; quem
  entrar nela cai no split com a prévia à direita. Em `canvas` ou `chat`, o
  modo fica.
- Resposta ao `egeon`: `{"ok": true, "tab": "<aba>"}`; fora da raiz, arquivo
  inexistente ou chamada de fora de uma bancada: `{"ok": false, "error"}` com
  o texto para o agente.
- `opened_by` passa a valer para qualquer aba (não só URL): a chave é a aba.

### Redigir lado a lado (só UI)

- A prévia de markdown aberta pelo agente segue a escrita: a cada nova versão do
  arquivo, rola até o primeiro bloco que mudou. Se o usuário rolar por conta
  própria, para de seguir até ele voltar ao fim do documento (ou ao bloco que
  mudou por último).
- O card do agente mostra "<arquivo> aberto à direita" para a aba que ele abriu;
  o clique foca a aba.

### Skill e guia

- A skill do `egeon` que os agentes recebem e o `egeon guide` (bash e
  PowerShell) ganham `egeon preview`, com a instrução: ao redigir um documento
  ou página para o usuário, escreva num arquivo da bancada e chame
  `egeon preview <arquivo>` uma vez, no começo; depois só grave, que a prévia
  acompanha. Para um servidor de dev, `egeon preview http://localhost:<porta>`.

## A janela de prévia (decisão 101)

A prévia que o agente abre deixa de ser aba do editor: é uma janela à parte,
só com as abas da prévia e o conteúdo. Revisto em 2026-12-20: ela é uma coluna
própria à direita da bancada, fora dos painéis (canvas, chat e arquivos), e
não depende do painel Arquivos (`side`).

### Layout

- O `layout` de `files/<bancada>` ganha `pane` (`"editor"` | `"preview"`,
  ausente = `"editor"`): `"preview"` é a janela de prévia à vista, com
  `side` aberto ou fechado; `"editor"` (o nome antigo), fechada.
- E ganha `preview_width` (px lógicos, ausente = 560): a largura da janela.
- E ganha `preview`: `{"tabs": ["preview:docs/plano.md", "http://localhost:5173"],
  "active": "preview:docs/plano.md"}` (ausente = sem abas). As abas são as
  mesmas formas de hoje (`preview:<rel>`, URL, ou o caminho de texto), separadas
  dos `groups` do editor.
- `opened_by` continua valendo, agora para as abas de `preview` também.
- `files_layout` grava `pane` e `preview` como grava o resto do layout.
- `{"cmd": "preview_close", "workbench", "tab"}` fecha só essa aba de `preview`
  (decisão 152): a ativa dá lugar à vizinha, e a última fecha a janela. Aba que
  não está aberta responde `ok` do mesmo jeito. É público, para o celular; o
  `files_layout` é só da janela.

### A página no celular (decisão 165)

- `{"id", "cmd": "preview_web", "workbench", "tab"}` →
  `{"re", "ok": true, "url"}`: onde o celular abre a aba (`preview:<página>.html`,
  o caminho dela, ou um endereço `http(s)` desta máquina). Dali em diante, até
  `{"cmd": "preview_web_close"}`, o fim da conexão ou outra `preview_web`, as
  conexões da página alcançam as portas do computador, menos as do Egeon.
  Só vale pelo acesso remoto.
- As conexões vão no canal cifrado, em quadros binários que se misturam às
  linhas de JSON: `0 | tipo (u8) | fluxo (u32) | corpo`. Tipos: `1` abre (porta,
  u16), `2` aberta (`0`) ou recusada (`1`), `3` dados, `4` dados comprimidos
  (deflate), `5` fecha, `6` crédito (bytes lidos, u32; fluxo `0` é o total). Quem
  manda só passa do crédito quando o outro lado devolve.
- A primeira conexão a cada porta entra em `remote-log.jsonl` como
  `preview_web`, com `localhost:<porta>`.

### `egeon preview`

- Põe a aba em `preview.tabs` (se já está lá, só fica ativa), `pane: "preview"`
  e `opened_by[<aba>] = <nó>`; não toca em `side` nem nos `groups` do editor.
  O resto da decisão 100 vale igual (bancada em `view: files` volta a
  `canvas`, publica `files/` e `workspaces`, a mesma resposta ao `egeon`).

### Na UI

- `pane: "preview"`: a coluna da direita da bancada mostra só a barra de abas
  da prévia e a prévia (o `MarkdownReader` ou o `WebPreviewPane` de `commons/`), com o
  seguir a escrita e a animação da decisão 100. Sem barra de ícones, árvore,
  busca, histórico nem grupos.
- A prévia de markdown da janela tem todas as interações da prévia do editor:
  índice, comentários e revisão para o agente, destaque do trecho comentado,
  além do seguir e da animação. A janela só não traz o resto do editor.
- Sem "abrir no editor": a prévia é do agente, para ler ou fechar. O botão de
  arquivos e o ⌘⇧E só abrem e fecham o painel Arquivos (`side`); a prévia fica.
- Fechar uma aba da prévia a tira de `preview.tabs`; fechar a última fecha a
  janela (`pane: "editor"`), sem tocar em `side`.
- A prévia que a pessoa abre de dentro do editor continua sendo aba do editor.
- O card do agente ("<arquivo> aberto à direita") foca a aba na janela de
  prévia.

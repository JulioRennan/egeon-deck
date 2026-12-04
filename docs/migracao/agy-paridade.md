# Paridade Claude Code × Antigravity CLI (`agy`)

Levantamento de 2026-12-04, branch `feature/gemini-to-antigravity`, `agy` 1.5.24
(`~/.local/bin/agy`, ELF x86-64 de 288 MB, Go). Objetivo: o `agy` tão integrado
ao Egeon quanto o Claude Code. Este documento só mapeia; a implementação no
core é do terminal rust, e o que vira decisão passa por `3-proposta.html`.

**Fontes de evidência**, citadas na matriz pela sigla:

| Sigla | O quê |
|---|---|
| `help` | `agy --help`, `agy <sub> --help` (rodados) |
| `models` | `agy models` (rodado; não gasta conta) |
| `usage` | `agy usage --json` (rodado; 0 tokens, não cria conversa) |
| `disco` | `~/.gemini/antigravity-cli/` e `~/.gemini/config/` (lidos só nomes, chaves e esquema; nenhum token) |
| `doc-hooks` | `~/.gemini/antigravity-cli/builtin/skills/agy-customizations/docs/hooks.md` (vem no próprio CLI) e `antigravity.google/docs/hooks` |
| `doc-custom` | mesma pasta: `SKILL.md`, `rules.md`, `skills.md`, `plugins.md`, `json_configs.md`; e `builtin/skills/migrate-agent-settings/SKILL.md` |
| `doc-web` | `antigravity.google/docs/cli/reference.md`, `/docs/settings?tab=cli`, `/docs/cli/conversations`, `/docs/subagents`, `/docs/cli/acp` |
| `bin` | `strings` do binário (`session/request_permission`, `usage_update`, `ANTIGRAVITY_CONVERSATION_ID`…) |
| `teste` | experimento local sem prompt (ex.: flag recusada) |

**Lado Claude no core** (o que se espelha): `features/agent/claude/*`,
`agent/{model,store,model_catalog,effort_dial,gauge,slash,rules}.rs`,
`egeon-cli/src/hook.rs`, `features/permission/*`, `features/chat/runtime.rs`,
`features/usage/*`, `runtime/actor/{launch,trust_commands,node_detail}.rs`,
`runtime/install.rs`, `maestro/planner.rs`, `processes/model.rs`,
`terminal/environment.rs`.

---

## Os fatos que mudam o desenho

1. **Não há `--append-system-prompt` nem chave de system prompt.** `help` e
   `doc-web` não têm nenhuma das duas; as instruções vêm de `GEMINI.md`/`AGENTS.md`,
   regras, skills e agentes. Hoje, sem flag, o core cai em "injetar o papel
   como primeira mensagem" (`node/launch.rs`), que gasta um turno. A saída boa é
   o gancho `SessionStart`, que devolve `injectSteps: [{systemMessage: …}]`, um
   passo de sistema que fica na trajetória (`doc-hooks`).
2. **Os ganchos não vão por flag.** `hooks.json` só é lido de
   `.agents/hooks.json` (workspace), `~/.gemini/config/hooks.json` (global) ou
   da raiz de um plugin. *"Hooks in `~/.gemini/antigravity-cli/settings.json`
   aren't loaded"* (`doc-web`). O `--settings` por sessão não serve para
   ganchos. Então o Egeon precisa **escrever na config do usuário** (um plugin
   nosso em `~/.gemini/config/plugins/egeon/`), como já faz com a skill do
   Claude (ADR-054), e o gancho precisa calar fora do Egeon. O `egeon hook` já
   sai mudo sem `EGEON_TARGET` (`hook.rs:126`).
3. **Os eventos são outros.** `SessionStart`, `PreToolUse`, `PostToolUse`,
   `PreInvocation`, `PostInvocation`, `Stop`. **Não existe `UserPromptSubmit`,
   `Notification`, `PermissionRequest` nem `StopFailure`** (`doc-hooks`). O
   payload é camelCase (`conversationId`, `transcriptPath`, `toolCall`), não o
   snake_case do Claude.
4. **Permissão não tem gancho próprio.** `PreToolUse` roda *antes* da política
   e para toda ferramenta que casar com o `matcher`. Ele decide `allow`
   (delega à política), `auto_approve`, `deny`, `ask`, `force_ask` e
   `deny_unless_prior_grant`, mas não sabe se o `agy` ia perguntar. O
   `PermissionRequest` do Claude, ao contrário, só dispara no que de fato iria
   perguntar.
5. **O id da conversa é do CLI.** `--conversation/--resume/-r <id>` retoma, e
   `/fork` *"allocates a new unique session ID"*. Não há `--session-id` para
   criar com um id nosso (`help`, `doc-web`). O id chega por gancho
   (`conversationId` em todo payload) e pelo ambiente dos comandos que o agente
   roda (`ANTIGRAVITY_CONVERSATION_ID`, `bin`).
6. **O transcript é JSONL e traz tokens.** Fica em
   `~/.gemini/antigravity-cli/brain/<conversationId>/.system_generated/logs/transcript.jsonl`
   (`disco`, `doc-web`). O estado de verdade da conversa é SQLite
   (`conversations/<id>.db`, blobs protobuf), mas o JSONL basta para o chat e o
   consumo.
7. **O ACP é completo.** Estão no binário `session/prompt`, `session/load`,
   `session/resume`, `session/fork`, `session/list`, `session/cancel`,
   `session/set_mode`, `session/set_model`, `session/set_config_option`,
   **`session/request_permission`** e as atualizações `usage_update`,
   `available_commands_update`, `tool_call(_update)`, `plan`,
   `agent_message_chunk` e `current_mode_update` (`bin`). Mas ele troca a TUI
   pelo protocolo (ver o ponto 10).

---

## Matriz

Esforço: **P** (horas, só perfil ou dado), **M** (um módulo novo em
`agent/antigravity/`, com testes), **G** (muda contrato ou arquitetura, pede
ADR). Viável: ✅ sim · 🟡 com ressalva, ou depende de um teste · ❌ não há
equivalente.

| # | Ponto | Como é no Claude | Equivalente no agy (evidência) | Viável | Esforço |
|---|---|---|---|---|---|
| 1a | **Papel / system prompt** | `--append-system-prompt {prompt}` (`claude/profile.rs`); o texto sai de `system_prompt_text`: marcador, catálogo, papel e regras | Sem flag (`help`). Três vias: **(a)** gancho `SessionStart` → `injectSteps[{systemMessage:{systemMessage:"…"}}]`, que persiste na trajetória (`doc-hooks`); **(b)** `--agent <nome>` com `~/.gemini/config/agents/<nome>.md`, em que o corpo é o system prompt (`doc-web` /subagents; para `mainAgent: true` isso não está escrito, e pode *substituir* o prompt padrão); **(c)** injetar como 1ª mensagem (é o que o core faz hoje, e gasta turno) | 🟡 (a) é o caminho; falta confirmar que o hook herda `EGEON_TARGET` e se `SessionStart` roda de novo no `--conversation` | M |
| 1b | **Regras da bancada / terminal** | Vão no mesmo `--append-system-prompt`, depois do papel (ADR-056) | Mesmo canal do 1a. `GEMINI.md`/`AGENTS.md` do repo já são lidos sozinhos (`doc-custom` rules.md; teto de 24 KB por arquivo e 20 k tokens no total) | 🟡 junto com o 1a | — (sai com o 1a) |
| 1c | **Linha do AskUserQuestion** no prompt | `QUESTION_TOOL_LINE`, só quando há `report_session` | A ferramenta é `ask_question` (`doc-web` hooks, lista de ferramentas). A linha precisa citar o nome certo, ou sair, se o 3c não fechar | 🟡 | P |
| 2a | **Criar conversa com id nosso** | `--session-id {id}`; `new_session` no perfil | ❌ não há (`help`, `doc-web`). Não está documentado o que `--conversation <uuid-novo>` faz; **teste pedido** | 🟡 se `--conversation` criar; senão o core aprende o id pelo gancho | M (core: `keeps_conversation` exige `new_session`; precisa de um modo "id aprendido") |
| 2b | **Retomar** | `--resume {sessionId}`, com o `||` para criar | `--conversation <id>` / `--resume` / `-r` (`help`). `--continue` pega a mais recente **do cwd** (`doc-web`) | ✅ | P (perfil: `resume: ["--conversation","{sessionId}"]`) |
| 2c | **Saber qual conversa está aberta** (`/resume`, `/clear`, fork na TUI) | Gancho `UserPromptSubmit` → `/conversation?session_id&transcript` | `conversationId` + `transcriptPath` em **todo** payload; `PreInvocation` roda antes de cada chamada ao modelo e traz `lastUserInput` e `invocationNum` (`doc-hooks`). `SessionStart` cobre `/clear` (= `/new`) | ✅ | M (`egeon hook` lê camelCase; reportar no `PreInvocation` com `invocationNum==0` ou equivalente) |
| 2d | `/clear` | `clear: "/clear"` | `/clear` (alias `/new`) (`doc-web`) | ✅ | P |
| 3a | **Fim de turno** | Gancho `Stop` com `transcript_path`, `background_tasks`, `last_assistant_message` (ADR-067) | `Stop` com `terminationReason` (`NO_TOOL_CALL`, `ERROR`, `USER_CANCELED`, `MAX_*`…), `fullyIdle` (trabalho de fundo acabou?), `error`, `transcriptPath` (`doc-hooks`). Não traz a última fala; ela sai do transcript | ✅ | M |
| 3b | **Falha da API** | `StopFailure` → `error`, `error_details` (ADR-072) | Sem evento próprio: é o `Stop` com `terminationReason: "ERROR"` e `error` | ✅ | P (dentro do 3a) |
| 3c | **Pedido de permissão respondido pelo chat** (maestro aprova/nega) | `PermissionRequest`: só o que iria perguntar; o gancho segura até 580 s e devolve `hookSpecificOutput.decision` (`allow`/`deny`/`updatedPermissions`) (ADR-068) | `PreToolUse` com `decision` = `auto_approve` / `deny` / `allow` (delegar) / `ask` (`doc-hooks`), `timeout` por handler (padrão 30 s, configurável). **Não sabe** se o `agy` iria perguntar: dispararia em toda chamada que casar. Mitigação: `matcher` só nas ferramentas que pedem (`run_command\|write_file\|edit_file\|call_mcp_tool\|browser_.*`) e o core casando as regras `permissions.allow` do usuário (`command(git status)`…) e o `agentMode` antes de abrir o pedido. O diálogo da TUI **não aparece** enquanto o gancho segura (ele roda antes), ao contrário do Claude | 🟡 funciona, mas com política duplicada; a alternativa de verdade é o ACP `session/request_permission` (10) | G |
| 3d | **AskUserQuestion no chat** | Mesmo gancho; responder é `allow` com `updatedInput.answers` | `ask_question` casa no `PreToolUse`, mas não há como devolver a resposta como resultado. O `PostToolUse.overwriteResult` troca o resultado *depois* de a TUI já ter perguntado. Saída torta: `deny` com `reason` = a resposta | 🟡/❌ por gancho; ✅ por ACP | G |
| 3e | **Atenção** ("precisa de você", som) | `Notification` com `matcher: permission_prompt` → `/activity?event=ask`; mais marcador e silêncio | Sem evento. Com `notifications: true` (settings; dá para ir por `--settings`), o CLI *"rings the terminal bell … when the agent needs your approval or an answer, or finishes its turn"* (`doc-web`). Um BEL **sem** `Stop` em seguida = pedindo. Também fica o `attention.patterns` sobre a tela | 🟡 (BEL no pty: o terminal precisa expor o BEL ao core) | M |
| 3f | Gancho de arranque ("TUI pronta") | `SessionStart` → `/activity?event=start` | `SessionStart` (`doc-hooks`); falta saber se roda no resume | ✅ | P |
| 4a | **Catálogo de modelos** | Varre o binário do `claude` (`model_registry`, cache `claude-models.json`) | `agy models` imprime `id\tNome` (`models`), por exemplo `gemini-4-neon-high	Gemini 4 Neon (High)` e `claude-opus-5-5-low`. Agrupar pelo sufixo `-(low\|medium\|high\|xhigh)` dá família → níveis, que é a forma do `ModelCatalog`. Os orquestradores (`gemini-pro-orchestrator*`) vêm sem sufixo. Precisa de rede (*"Fetching available models..."*) | ✅ | M (rodar com timeout em 2º plano, cache por versão do `agy`) |
| 4b | **Esforço** | `--effort {effort}` + níveis do catálogo; ultracode via env | **Existe `--effort` (low\|medium\|high\|xhigh\|max)** (`help`). O comentário do `store.rs` ("não há flag de esforço") está desatualizado. O que falta testar é se `--effort` e o sufixo do id se somam ou brigam; o `bin` tem `effortByBase`. Sem ultracode | 🟡 teste | P |
| 4c | Modelo padrão (o que "padrão do CLI" quer dizer) | Lê `model` do `settings.json` da config | `model` no `~/.gemini/antigravity-cli/settings.json`, *"saved by its label"* (rótulo, não id: precisa do catálogo para traduzir) (`doc-web`). Sem `/model`, nem a chave existe (`disco`: só `trustedWorkspaces`) | ✅ | P |
| 5 | **Transcript → chat** | `claude/transcript.rs` lê o JSONL (`user`/`assistant`/`tool_use`) | `transcript.jsonl` com uma linha por passo: `type` ∈ `USER_INPUT` (`content`), `PLANNER_RESPONSE` (`content`, `thinking`, `tool_calls[{name,args}]`, `model`, tokens), `GENERIC` (resultado de ferramenta, `truncated_fields`), `SYSTEM_MESSAGE`, mais `step_index`, `status`, `created_at` (`disco`). Também há `transcript_full.jsonl`. O caminho chega pelo gancho | ✅ | M (leitor novo; o `chat/runtime.rs` hoje chama `claude::transcript` direto e precisa de um leitor por perfil) |
| 6a | **Consumo (tokens)** | `claude/usage.rs`: `message.usage` por `message.id` (ADR-085) | `input_tokens`, `cache_read_tokens` e `output_tokens` por `PLANNER_RESPONSE`, um por passo, sem dedup (`disco`). `-p --output-format json` traz `usage{input,output,thinking,cache_read,total}` (`usage`) | ✅ | M |
| 6b | **Custo ($)** | `usage/prices.rs` por modelo | A conta do `agy` é por **cota**, não por $: `agy usage --json` dá grupos (Gemini; Claude e GPT) com baldes `weekly`/`5h` e `remaining_fraction` e `reset_time` (`usage`). Custo em $ só com tabela manual, e seria fictício para quem usa assinatura | 🟡 mostrar cota em vez de $ | M |
| 6c | Medidor de contexto | `gauge.rs` + `context_tokens_at` do transcript | Os tokens do último `PLANNER_RESPONSE` dão o uso. A janela por modelo não sai do `agy models`: tabela manual | 🟡 | P |
| 7 | **Confiança da pasta** | Semeia `hasTrustDialogAccepted` no `.claude.json` herdando do repo (`trust_seeder`) e responde o diálogo pela tela (`trust_dialog`) (ADR-071) | `trustedWorkspaces: string[]` no `settings.json`; *"The CLI adds entries for you"* (`doc-web`, `disco`). Duas vias: semear o arquivo, como hoje, ou **`--settings '{"trustedWorkspaces":[cwd,…]}'`** por sessão, sem tocar o arquivo do usuário. Falta testar se o `--settings` substitui ou soma a lista, se casa por prefixo (worktree dentro do repo) e qual é o texto do diálogo para o `trust_dialog` | 🟡 teste | M |
| 8a | **Skill `egeon` / manual do maestro** | `SKILL.md` em `<config>/skills/<nome>/`, em cada `~/.claude*` (`claude/skill.rs`, ADR-054/066) | Mesmo formato (`name`, `description`) (`doc-custom` skills.md). Lugar: `~/.gemini/config/skills/<nome>/`, ou dentro do **plugin `egeon`** em `~/.gemini/config/plugins/egeon/skills/`. `when_to_use` e `user-invocable` não existem lá: vai tudo na `description` | ✅ | P |
| 8b | **Plugin do Egeon** (pacote) | Não há (são arquivos soltos) | Plugin nativo = `plugin.json` + `hooks.json` na raiz + `skills/` + `rules/AGENTS.md` + `agents/` (`doc-custom` plugins.md). Liga e desliga com `agy plugin enable/disable` ou `config.json.plugins`. É o lugar natural para os ganchos (2) | ✅ | M |
| 8c | **Comandos de barra** no composer | `slash_catalog.rs`: disco + plugins + `skill_listing` do transcript + embutidos lidos do binário | Embutidos: a lista está na `reference.md` (`/clear`, `/compact`, `/model`, `/effort`, `/resume`, `/fork`, `/rewind`, `/plan`, `/goal`, `/permissions`, `/hooks`, `/skills`, `/usage`…). Skills: `.agents/skills` subindo até o repo, `~/.gemini/config/skills`, plugins e `builtin/skills` (`doc-custom`). O ACP manda `available_commands_update` (`bin`) | ✅ (lista estática + varredura) | M |
| 9 | **Pasta de config alternativa** (`config_env`/`config_glob`, contas no `egeon models`) | `CLAUDE_CONFIG_DIR` + `~/.claude*` | ❌ não há variável nem flag no CLI interativo: `--gemini-dir` e `--app-data-dir` existem **só no `agy acp`**; no `agy` normal saem *"flags provided but not defined"* (`teste`). Só um `HOME` trocado muda tudo: com `HOME` temporário, `agy models` funcionou e criou `.gemini/{config,antigravity-cli}` lá (`teste`), mas isso muda o HOME de git, ssh e do resto. Para preferências por nó, o `--settings` (JSON por sessão) cobre modelo, modo, permissões e `notifications` | ❌ como "conta"; ✅ como "ajustes por nó" via `--settings` | P (perfil sem `config_env`; `config_glob` fixo) |
| 10 | **ACP como atalho** | — (o Claude é dirigido por TUI + ganchos) | `agy acp` (stdio JSON-RPC). Cobre 2 (`session/load`/`resume`/`fork`/`list`), 3c/3d (`session/request_permission`, a forma certa), 4 (`session/set_model`, `set_config_option`), 5 (`agent_message_chunk`, `tool_call`), 6 (`usage_update`) e 8c (`available_commands_update`). Também aceita `--gemini-dir`/`--app-data-dir`, o que resolveria o 9 (`help`, `bin`). **Mas** o nó deixa de ser um terminal: sem TUI, o Egeon desenha a conversa sozinho, e o injetar-por-pty, o silêncio e o `egeon peek` mudam de natureza. Não resolve o 1 (system prompt só como 1ª mensagem ou `--agent`) | 🟡 ótimo para um **modo chat** do nó; ruim como substituto do terminal | G (ADR) |
| 11 | Ambiente do filho | Tira `CLAUDE_CODE*`/`CLAUDECODE` (`terminal/environment.rs`) | Um `agy` aberto de dentro de outro herda `ANTIGRAVITY_CONVERSATION_ID`, `ANTIGRAVITY_LS_ADDRESS` e `ANTIGRAVITY_CSRF_TOKEN` (`bin`). Pelo mesmo motivo, filtrar `ANTIGRAVITY_*` | ✅ | P |
| 12 | Processos órfãos poupados | `ReapPolicy::is_spared` poupa `claude … daemon run` | `agy remote-control` tem daemon de fundo (`help`). Também precisa ser poupado | ✅ | P |
| 13 | Maestro: CLI padrão | `planner.rs` cai em `"claude"` | Só dado: o `antigravity` entra como opção. Nada a espelhar | ✅ | — |
| 14 | Modo de permissão / pular | (por nó, via settings do usuário) | `--mode accept-edits\|auto\|plan`, `--dangerously-skip-permissions`, `--sandbox`, `toolPermission` no settings (`help`, `doc-web`) | ✅ | P (se o Egeon expuser) |
| 15 | Injeção por pty / ociosidade | bracketed paste + 150 ms + silêncio 1,5 s | TUI própria (Go). Não se sabe se ela aceita bracketed paste nem qual atraso de Enter precisa; `queuedMessages` (`queue`/`send-immediately`) afeta prompt enviado no meio de um turno | 🟡 teste | P (ajuste de `inject`/`idle`) |

---

## O que é bloqueante

- **3c, permissão pelo chat.** É o que deixa o maestro aprovar ou negar. Por
  gancho dá, mas com política duplicada e sem o diálogo da TUI na tela enquanto
  espera; o caminho limpo é o ACP. **Decisão de produto antes de código.**
- **2 + 1, os ganchos dependem de escrever na config global do usuário**
  (`~/.gemini/config/plugins/egeon/`), como a skill do Claude. Sem isso não há
  id de conversa, fim de turno nem papel sem gastar turno. Pede uma linha no
  `3-proposta.html`, extensão do ADR-054.
- **2a, sem id escolhido por nós.** O core assume `new_session` para manter a
  conversa (`keeps_conversation`). Com o `agy`, o id é aprendido pelo gancho:
  muda um contrato do core.

## Proposta de fases

**Fase 1, perfil básico** (em curso no terminal rust). `command ["agy"]`,
`model ["--model","{model}"]`, mais o que é só dado e não precisa de teste:
`resume ["--conversation","{sessionId}"]`, `clear "/clear"`,
`effort ["--effort","{effort}"]` com `efforts` low…max. Filtrar `ANTIGRAVITY_*`
do ambiente (11) e poupar o `remote-control` (12). Papel continua indo como
1ª mensagem.

**Fase 2, catálogo** (4a, 4c, 8a). Um `agent/antigravity/catalog.rs` que roda
`agy models` em 2º plano com cache, agrupa por sufixo e traduz o rótulo do
`settings.json`. A skill `egeon` e o manual do maestro passam a ser escritos
também em `~/.gemini/config/skills/`.

**Fase 3, plugin `egeon` com ganchos** (1a, 2c, 3a, 3b, 3f, 5, 6a). O
`install` escreve `~/.gemini/config/plugins/egeon/{plugin.json,hooks.json,skills/}`.
O `egeon hook` ganha leitura camelCase (`--cli agy` ou detecção pelo
`hookEventName`):

- `SessionStart` → relata a conversa e devolve `injectSteps` com o papel,
  pedido ao core pelo socket;
- `PreInvocation` → relata a conversa;
- `Stop` → fim de turno ou falha, com `fullyIdle` como trabalho de fundo.

Entram também leitores de transcript e de consumo em `agent/antigravity/`, e o
`chat/runtime.rs` passa a escolher o leitor pelo perfil. Com isso o `agy` fica
igual ao Claude em papel, conversa, chat e consumo.

**Fase 4, confiança e atenção** (7, 3e, 6b, 6c). `trustedWorkspaces` por
`--settings` (ou semeado), `notifications: true` + BEL como sinal de "pedindo",
painel de cota do `agy usage --json` no lugar de $.

**Fase 5, permissão pelo chat** (3c, 3d). Pede decisão:

- **(A) por gancho:** `PreToolUse` nas ferramentas que pedem, com o core
  aplicando `permissions.allow/deny` e `agentMode` antes de abrir o pedido.
  Devolve `auto_approve`/`deny`; esgotado o prazo, `ask`.
- **(B) por ACP:** um modo "chat" do nó que fala `agy acp` e recebe
  `session/request_permission` de verdade. Resolve 3c, 3d, 8c e 9 de uma vez,
  mas é um tipo de nó novo (ADR).

Recomendo começar por (A), limitado a `run_command`, e avaliar (B) como
evolução.

## Testes que gastam conta (pedir antes)

Cada um abre uma sessão interativa do `agy`. Dá para fazer com uma frase
trivial, mas sobe a TUI logada:

1. `--conversation <uuid-novo>`: cria com aquele id, recusa, ou abre outra? (2a)
2. Um `hooks.json` de teste num `.agents/` temporário: o processo do gancho
   herda `EGEON_TARGET`? `SessionStart` roda no resume? O `systemMessage`
   injetado é obedecido como papel? Stdout vazio é aceito? (1a, 3f, 3a)
3. `--settings '{"trustedWorkspaces":[…]}'` evita o diálogo numa pasta nova?
   Qual é o texto do diálogo? (7)
4. `--effort` junto com um id já sufixado: quem vence? (4b)
5. Bracketed paste + Enter na TUI do `agy`. (15)
6. `PreToolUse` segurando 60 s: a TUI espera calada? `auto_approve` pula o
   diálogo? (3c)

Os testes 1–5 cabem numa sessão só, de um turno, num `HOME` temporário. Com
`HOME` vazio o `agy models` já respondeu sem copiar nada de `~/.gemini` (o
login parece ficar fora dessa pasta). Uma sessão de verdade nesse `HOME` ainda
não foi testada.

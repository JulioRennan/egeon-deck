# Paridade Claude Code × Antigravity CLI (`agy`)

Levantamento de 2026-12-04, branch `feature/gemini-to-antigravity`, `agy` 1.5.24
(`~/.local/bin/agy`, ELF x86-64 de 288 MB, Go). Objetivo: o `agy` tão integrado
ao Egeon quanto o Claude Code. Este documento só mapeia; a implementação no
core é do terminal rust, e o que vira decisão passa por `3-proposta.html`.

> **Decisões do usuário (2026-12-04), depois da 1ª versão deste documento:**
> o nó de agente `agy` fala **`agy acp`** e aparece como **chat do Egeon**, sem
> a TUI do agy (opção B do ponto 3c). O **plugin `egeon`** em
> `~/.gemini/config/plugins/egeon/` foi aprovado como caminho; quem grava é o
> core. A matriz abaixo descreve as duas vias (TUI + ganchos e ACP). O que vale
> para a implementação está em [Resultados dos testes](#resultados-dos-testes)
> e em [Desenho com ACP](#desenho-com-acp), no fim.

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
| 10 | **ACP como atalho** | — (o Claude é dirigido por TUI + ganchos) | `agy acp` (stdio JSON-RPC). Cobre 2 (`session/load`/`resume`/`fork`/`list`), 3c/3d (`session/request_permission`, a forma certa), 4 (`session/set_model`, `set_config_option`), 5 (`agent_message_chunk`, `tool_call`), 6 (`usage_update`) e 8c (`available_commands_update`). Também aceita `--gemini-dir`/`--app-data-dir`, o que resolveria o 9 (`help`, `bin`). **Mas** o nó deixa de ser um terminal: sem TUI, o Egeon desenha a conversa sozinho, e o injetar-por-pty, o silêncio e o `egeon peek` mudam de natureza. ~~Não resolve o 1~~ **Resolve o 1:** `session/new` aceita `_meta.antigravity.systemPrompt.append`, e o papel persiste ao retomar (ver os resultados) | ✅ **escolhido** (decisão do usuário) | G (ADR) |
| 11 | Ambiente do filho | Tira `CLAUDE_CODE*`/`CLAUDECODE` (`terminal/environment.rs`) | Um `agy` aberto de dentro de outro herda `ANTIGRAVITY_CONVERSATION_ID`, `ANTIGRAVITY_LS_ADDRESS` e `ANTIGRAVITY_CSRF_TOKEN` (`bin`). Pelo mesmo motivo, filtrar `ANTIGRAVITY_*` | ✅ | P |
| 12 | Processos órfãos poupados | `ReapPolicy::is_spared` poupa `claude … daemon run` | `agy remote-control` tem daemon de fundo (`help`). Também precisa ser poupado | ✅ | P |
| 13 | Maestro: CLI padrão | `planner.rs` cai em `"claude"` | Só dado: o `antigravity` entra como opção. Nada a espelhar | ✅ | — |
| 14 | Modo de permissão / pular | (por nó, via settings do usuário) | `--mode accept-edits\|auto\|plan`, `--dangerously-skip-permissions`, `--sandbox`, `toolPermission` no settings (`help`, `doc-web`) | ✅ | P (se o Egeon expuser) |
| 15 | Injeção por pty / ociosidade | bracketed paste + 150 ms + silêncio 1,5 s | TUI própria (Go). Não se sabe se ela aceita bracketed paste nem qual atraso de Enter precisa; `queuedMessages` (`queue`/`send-immediately`) afeta prompt enviado no meio de um turno | 🟡 teste | P (ajuste de `inject`/`idle`) |

---

## Resultados dos testes

Rodados em 2026-12-04 com autorização do usuário (via maestro), `agy` 1.5.24,
com `HOME=/tmp/agytest/home`, workspace `/tmp/agytest/ws` (repo git vazio) e
ganchos de teste em `/tmp/agytest/ws/.agents/hooks.json`. Cada gancho grava o
payload e as variáveis `EGEON*`/`ANTIGRAVITY*` e responde `{}`; o `SessionStart`
injeta um papel de teste. Nada foi gravado em `~/.gemini` (conferido com
`find -newer`), e nenhum processo `agy` ficou aberto. Foram 6 turnos curtos ao
todo, cada um com cerca de 9–19 mil tokens (a maior parte é o prompt de sistema
do próprio agy).

### Login e onboarding num `HOME` vazio

- O agy **entra sozinho**, sem copiar nada de `~/.gemini`: a TUI mostra
  *"You are currently not signed in. Signing in..."* e segue. O login fica
  fora da pasta (chaveiro do sistema, provavelmente).
- Mas a **TUI** pede o onboarding de novo: esquema de cor e Termos de Serviço,
  com a caixa *"Yes, I agree to help improve Antigravity CLI by allowing Google
  to collect and use my Interactions data"*. Pela doc, telemetria *"is saved
  with the account"*: marcar ou desmarcar ali pode mudar a preferência da
  conta. **Não confirmei** (saí sem `[Done]`), e a pergunta ao usuário ficou
  sem resposta. Por isso os testes de TUI (1 pela flag, 3, 5 e 6 com a TUI na
  tela) **não rodaram**.
- O **`agy acp` não passa por onboarding** nenhum: `initialize` e
  `session/new` responderam em 1,6 s no `HOME` vazio. Com a decisão pelo ACP,
  todos os testes seguiram por ele.

### Teste a teste

| # | Pergunta | Resultado | Muda o quê |
|---|---|---|---|
| 1 | Criar conversa com id nosso | **ACP:** `session/new` devolve o `sessionId` do agy (UUID), e não há parâmetro para escolher um. `session/load` com UUID inexistente → `{"code":-32002,"message":"Session not found: …"}`. A flag `--conversation <uuid-novo>` da TUI não foi testada | 2a: o core guarda o id que o agy devolve. Não há `new_session`; o `||` de "retomar, senão criar" vira "`session/load`; se `-32002`, `session/new`" |
| 2 | Ganchos: herdam o ambiente? `SessionStart` no resume? papel obedecido? stdout `{}` aceito? | Herdam **todo o ambiente do agy**: `EGEON_TARGET`, `EGEON_HOME`, `EGEON_NODE`, `EGEON_DECK`, mais `ANTIGRAVITY_CONVERSATION_ID`. Os ganchos do `.agents/` **disparam também no ACP**. `SessionStart` dispara **no 1º prompt** de uma conversa nova (não no `session/new`) e **não** no `session/load`/`resume`. O `systemMessage` injetado foi obedecido (resposta *"MORANGO ok"*) e aparece no transcript como `SYSTEM_MESSAGE` *"injected by a SessionStart hook"*. `{}` e `{"decision":"allow"}` foram aceitos. Ordem num turno com ferramenta: `PreInvocation(0)` → `PreToolUse` → `PostToolUse` → `PostInvocation(0)` → `PreInvocation(1)` → `PostInvocation(1)` → `Stop(NO_TOOL_CALL, fullyIdle=true)` | 1a via gancho comprovada, mas com o ACP **nem é preciso** (ver 2b). 2c, 3a e 3f comprovados. O plugin pode ter ganchos sem medo: fora do Egeon o `egeon hook` cala |
| 2b | System prompt pelo ACP | `initialize` anuncia `agentCapabilities._meta.antigravity.systemPrompt.append: true`. **`session/new` com `_meta: {"antigravity": {"systemPrompt": {"append": "…"}}}` funciona** (*"KIWI ok"*), e **persiste ao retomar** num processo novo com `session/resume`, sem reenviar (*"KIWI ok"* de novo). A forma `_meta.systemPrompt.append` (a do adaptador do Claude) é **ignorada** | 1a/1b/1c resolvidos sem gancho e sem gastar turno. É `_meta` de fornecedor, sem documentação: o `SessionStart` fica como plano B |
| 3 | `trustedWorkspaces` evita o diálogo de confiança? | **TUI não testada** (onboarding). No **ACP não há diálogo**: as sessões rodaram num workspace nunca confiado, e o `settings.json` nem foi criado | 7 deixa de existir no caminho ACP |
| 4 | Esforço × id com sufixo | **ACP:** o modelo é escolhido em dois eixos, `configOptions` `model` (família: `gemini-4-neon`, `claude-opus-5-5`…) e `thought_level` (`low`/`medium`/`high`/`xhigh`). `session/set_config_option {configId:"thought_level", value:"low"}` virou `modelName: "gemini-4-neon-low"` nos ganchos e `model: "gemini-4-neon-low"` no transcript. Também há `models.availableModels` com os ids sufixados (`session/set_model`). A flag `--effort` da TUI não foi testada | 4a/4b: o catálogo vem pronto no `session/new` (família + níveis por família), sem rodar `agy models`. O seletor de esforço do cabeçalho mapeia em `thought_level`. `max` não existe para nenhum modelo |
| 5 | Bracketed paste na TUI | **Não testado** (onboarding) | No caminho ACP não há injeção por pty |
| 6 | Permissão segurada | **ACP:** `run_command` em modo `default` gera `session/request_permission` com `toolCall` (`name`, `args.CommandLine`, `kind:"execute"`, `title`, `toolCallId`) e **só duas opções**: `{"optionId":"allow","kind":"allow_once"}` e `{"optionId":"deny","kind":"reject_once"}`. O cliente segurou **15 s** e o agy esperou calado; com `allow`, o comando rodou e veio `tool_call_update` `completed` com `rawOutput.output` e `exit_code`. O `PreToolUse` com `allow` delegou normalmente | 3c resolvido do jeito certo: só pergunta o que o agy perguntaria. **Não há "sempre permitir"** pelo ACP |
| 6b | `ask_question` (AskUserQuestion) | **Não é pedido do protocolo.** Chega como `tool_call` `name:"ask_question"`, `args.questions[{question, options[], is_multi_select}]`, que fica `pending`, mais um `agent_message_chunk` com a pergunta em texto (*"- [1] Maçã - [2] Pera"*), e o `session/prompt` **termina** com `end_turn`. A resposta é o próximo prompt | 3d: o Egeon detecta `ask_question` pendente no fim do turno, desenha os botões e manda a escolha como prompt |

### Outros fatos medidos no ACP

- **`initialize`:** `loadSession: true`; `sessionCapabilities` com `resume`,
  `close`, `load`, `list`, `fork` e `additionalDirectories`;
  `promptCapabilities` com `image: true`, `audio: false`,
  `embeddedContext: true`; `authMethods` `oauth-personal`, `oauth-business`,
  `gemini-api-key` e `agent-platform`.
- **`session/new`:** devolve `sessionId`, `models{availableModels,
  currentModelId}`, `modes` (`default`, `accept-edits`, `plan`; não há `auto`)
  e `configOptions` (`model`, `thought_level`, `mode`). Logo depois chegam
  `available_commands_update` (13 comandos, só `name` e `description`: `goal`,
  `compact`, `schedule`, `browser`, `plan`, `grill-me`, `teamwork`, `learn`,
  `boost`, `agy-customizations`, `antigravity-guide`, `run-workflow`, `swarm`)
  e `usage_update {used: 0, size: 1048576}`.
- **Durante o turno:**
  - `session_info_update {title}`: o título que o agy dá à conversa;
  - `config_option_update`;
  - `tool_call` e `tool_call_update` (`in_progress` → `pending` → `in_progress`
    → `completed`);
  - `agent_message_chunk`: chegou **inteiro, um chunk por mensagem**, sem
    streaming de tokens nos testes;
  - `usage_update {used, size}`: contexto usado e janela (1 048 576);
  - fim: `{"stopReason":"end_turn","usage":{"inputTokens","outputTokens",
    "cachedReadTokens","cachedWriteTokens","thoughtTokens","totalTokens"}}`.
- **`session/list {cwd}`:** `sessions[{sessionId, cwd, title, updatedAt}]`.
- **`session/load`:** **reenvia o histórico** como `user_message_chunk` e
  `agent_message_chunk` antes de responder. `session/resume` não reenvia.
- **Disco:** cada sessão ACP grava o mesmo `brain/<id>/…/transcript.jsonl` e
  `conversations/<id>.db` da TUI, na pasta de dados do agy.

## Desenho com ACP

Base para o ADR. Nada aqui é código; os nomes de arquivo são sugestão para o
terminal rust conferir com a skill `padrao-rust`.

### 1. O protocolo na prática

```
cliente (core)                                agy acp (stdio, JSON por linha)
initialize {protocolVersion:1,
  clientCapabilities:{fs:{…false}, terminal:false}}   →  capacidades, authMethods
session/new {cwd, mcpServers:[],
  _meta:{antigravity:{systemPrompt:{append: PAPEL}}}} →  sessionId, models, modes, configOptions
                                                  ←  session/update available_commands_update, usage_update
session/set_config_option {configId, value}        →  configOptions (model | thought_level | mode)
session/prompt {sessionId, prompt:[{type:"text"…}]}
                                                  ←  session/update tool_call / tool_call_update /
                                                     agent_message_chunk / usage_update / session_info_update
                                                  ←  session/request_permission {toolCall, options}  (pedido!)
  resposta {outcome:{outcome:"selected", optionId}} →
                                                  ←  resposta do prompt {stopReason, usage}
session/load | session/resume {sessionId, cwd, mcpServers}
session/cancel {sessionId}   (notificação) →  resposta do prompt com stopReason "cancelled"
```

Com `fs` e `terminal` desligados, o agy usa os próprios arquivos e o próprio
shell. Assim o cliente não precisa implementar `fs/*` nem `terminal/*`.

### 2. Ponto a ponto

**Passa a vir pelo ACP**

| Ponto | Como |
|---|---|
| 1a/1b/1c papel, regras, marcador | `_meta.antigravity.systemPrompt.append` no `session/new`; o texto é o mesmo `system_prompt_text`. A linha do AskUserQuestion cita `ask_question` |
| 2a/2b/2c conversa | `sessionId` do `session/new`, guardado no nó. Reabrir = `session/load`; se der `-32002`, `session/new`. `/clear` = novo `session/new`. Troca de conversa dentro do agy não existe sem TUI |
| 3a/3b fim de turno, falha | A resposta do `session/prompt` (`stopReason`: `end_turn`, `cancelled`…) ou um erro JSON-RPC. Não há gancho nem silêncio |
| 3c permissão | `session/request_permission` → `PermissionAsk` → bandeja do chat → resposta JSON-RPC. Sem prazo de gancho: o pedido vive até a resposta ou o cancelamento |
| 3d pergunta | `tool_call` `ask_question` pendente no `end_turn` → botões → a escolha vai como próximo prompt |
| 3e atenção | Pedido de permissão aberto, ou fim de turno com marcador `[[ED:ask]]`/`ask_question`. Determinístico, sem BEL nem regex de tela |
| 4a/4b/4c modelo e esforço | `configOptions` do `session/new` viram o `ModelCatalog` (família → níveis de `thought_level`). Trocar = `session/set_config_option`, **sem reiniciar processo** (no Claude, trocar mata e sobe o CLI) |
| 5 chat | `session/update` vira turnos e blocos, ao vivo; `session/load` repõe o histórico. O `transcript.jsonl` fica como fonte alternativa ou de reconciliação |
| 6a/6c consumo e contexto | `usage` no fim de cada prompt (`inputTokens`, `outputTokens`, `cachedReadTokens`, `thoughtTokens`) e `usage_update {used, size}` para o medidor; a janela vem pronta |
| 8c comandos de barra | `available_commands_update`. Faltam os da TUI (`/model`, `/clear`…), que no Egeon viram controles do cabeçalho |
| 9 pasta alternativa | `agy acp --gemini-dir <dir> [--app-data-dir <nome>]` **funciona com login** (medido): config, conversas e transcripts vão para `<dir>/config` e `<dir>/<nome>`. A conta é a mesma (o login fica fora da pasta): isola **dados**, não troca de **conta** |
| título | `session_info_update.title`, como nome sugerido do nó ou da conversa |

**Ainda precisa do plugin `egeon`** em `~/.gemini/config/plugins/egeon/`:

- **A skill `egeon` e o manual do maestro** (`skills/<nome>/SKILL.md`). O ACP
  não entrega skill; o papel no system prompt não basta (o motivo é o do
  ADR-054).
- **Nenhum gancho é necessário na 1ª entrega.** Tudo o que os ganchos davam
  vem pelo protocolo. Ficam documentados como plano B do papel (`SessionStart`
  → `injectSteps`), caso o `_meta` de fornecedor mude.
- **`egeon send`/`peek`/`trace` de dentro do agy:** o comando roda como filho
  do `agy acp` e herda `EGEON_*` (medido nos ganchos). A identidade sai do pid
  (ADR-040, `terminal/peer.rs::owner` sobe pelos pais): basta o core registrar
  o pid do `agy acp` como dono do nó. **Medido:** o `run_command` é filho
  **direto** do `agy acp` (`sh … ← agy acp ← cliente`), e os ganchos são netos
  (`hook.sh ← sh -c ← agy acp`). Não há servidor de linguagem à parte no
  caminho.
- **Marcadores `[[ED:…]]`:** continuam pelo system prompt. Leitura no texto
  final do turno (o último `agent_message_chunk`), não na tela.

**Deixa de fazer sentido** no nó ACP:

- injeção por pty, bracketed paste e `submitDelay`;
- ociosidade por silêncio e `warmup`;
- `attention.patterns` sobre a tela;
- diálogo de confiança (`trust_seeder`/`trust_dialog`);
- reiniciar o processo para trocar modelo ou esforço;
- ler o binário para catálogo e comandos;
- `--settings` e `--append-system-prompt`.

### 3. Onde cada peça mora (sem código)

- **Driver: processo com pipes.** O `ports/pty.rs` só abre processo atrás de
  terminal, e JSON-RPC por pty quebra (eco, `\r\n`, limite de linha do modo
  canônico). Proposta: uma porta nova em `ports/`, "processo com stdin/stdout
  e encerramento da árvore", com eventos por canal limitado como o
  `PtyChild::events`. A implementação fica no `egeon-driver` (Unix e Windows),
  porque lançar e matar árvore de processo é driver pela regra da casa.
- **Core: cliente ACP genérico.** Uma feature `acp` com:
  - `model.rs`: os tipos do protocolo, com serde e leitura tolerante, porque o
    agy manda chaves duplicadas (`loadSession` e `load_session`) e `_meta`;
  - `service.rs`: ids de pedido, pendências, roteamento de notificações e o
    estado da sessão (ocupada, pedidos abertos, comandos, opções de config).

  Genérica porque o ACP é padrão: outros CLIs têm adaptador, e a mesma peça
  serve a eles. O que é só do agy (`_meta.antigravity`, o nome `thought_level`,
  `ask_question`) fica em `features/agent/antigravity/`, como o Claude tem o
  submódulo `claude/`.
- **Core: perfil.** `AgentProfile` ganha um campo de transporte (ex.:
  `"transport": "acp"` com `command: ["agy","acp"]`). Continua sendo "trocar de
  agente é editar JSON" (ADR-009), e o migrador do `store.rs` converte o
  `antigravity` de fábrica.
- **Core: ator.** O nó ACP guarda, no lugar do `PtyChild`, o filho com pipes
  e a sessão ACP. O leitor de stdout só manda linhas ao ator (regras 3 e 5 da
  skill).
- **O que já existe e só ganha outra entrada:**
  - **`features/chat`:** `Turn` e blocos montados de `session/update` em vez
    do transcript; `chat.jsonl` e o diff de blocos para a UI ficam como estão.
  - **`features/permission`:** um `PermissionAsk::from_acp` e um "resolvedor"
    que responde JSON-RPC em vez de esperar o `GET /permission` do gancho. A
    rota da UI para responder é a mesma; "Sempre" some quando não há opção
    `allow_always`.
  - **`features/usage`:** `absorb` com o `usage` do prompt.
  - **`agent/model_catalog`:** construído de `configOptions`.
  - **`dispatch`/`queue`:** entregar = `session/prompt` quando a sessão está
    livre, e fila quando ocupada. Igual ao de hoje, só que o "livre" vem do
    protocolo.
- **Socket:** nenhuma rota nova é obrigatória na 1ª entrega. A vista do nó
  ganha o transporte (para a UI saber que não há terminal). O `egeon peek` de
  um nó ACP devolve as últimas linhas do chat em texto, e o `egeon send`
  entra pela fila.
- **UI:** reaproveitar `ui/lib/features/chat`:
  - `chat_thread_view` e `chat_block_view` para os turnos;
  - `chat_composer` e `completion_menu` (comandos do `available_commands_update`);
  - `permission_tray` para os pedidos;
  - `chat_header` para modelo e esforço;
  - `chat_activity_bubble` para "trabalhando".

  O card e a coluna do nó mostram a `ChatPage` no lugar do terminal, que é o
  que o `home_page.dart` já escolhe por coluna. Para o `tool_call` do agy
  (`run_command` com `CommandLine`, `write_file`, `edit_file`), os blocos
  precisam de um mapeamento de ferramenta (o `chat/blocks.rs` hoje conhece as
  do Claude).

### 4. Riscos e o que fica de fora

**Riscos**

- **`_meta.antigravity.systemPrompt` é extensão sem doc.** Pode mudar numa
  versão. Mitigação: conferir a capacidade no `initialize` e, sem ela, cair no
  `SessionStart` do plugin (testado).
- **Sem "sempre permitir" no ACP.** O usuário aprova o mesmo comando várias
  vezes. Mitigação: o modo `accept-edits` por nó e as regras `permissions` do
  agy (globais; não há `--settings` no `acp`, a medir).
- **`ask_question` termina o turno.** Se o usuário não responder, o agente
  fica parado sem pedido aberto. O Egeon precisa tratar como "precisa de você".
- **Login.** Sem login válido, o ACP pede `authenticate`. O Egeon precisa de
  um caminho para isso: abrir um terminal com `agy` ou `agy acp --login`.
  Nesta máquina o login vem do sistema, mas o onboarding da TUI ainda pede o
  aceite dos termos num `HOME` novo.
- **Perde-se a TUI:** `/rewind`, `/fork` visual, painel de swarm, `/btw`,
  imagens coladas no terminal. Quem quiser isso abre um terminal comum com
  `agy`.
- **Streaming:** nos testes veio um chunk por mensagem. O chat "ao vivo" mostra
  ferramentas e mensagens inteiras, não token a token.
- **Um processo por nó:** cada `agy acp` tem ~290 MB de binário mapeado (só o
  que é tocado vai para a memória). Existe `--process-per-session` e o
  multi-sessão num processo só, mas fica para depois.
- **Identidade pelo pid:** resolvido (o `run_command` é filho direto do
  `agy acp`). O risco que sobra é o modo assíncrono: comando longo o agy manda
  para o fundo (`WaitMsBeforeAsync`, `NotificationTimeoutSeconds`), e falta ver
  se ele continua na árvore do `agy acp`.

**Fora da 1ª entrega**

- `session/fork`, `session/list` na UI (escolher conversa antiga), imagens no
  prompt, `mcpServers` do Egeon no `session/new` (uma via futura para dar
  ferramentas `egeon` nativas ao agente);
- processo compartilhado entre nós;
- painel de cota (`agy usage --json`) e `--gemini-dir` por nó;
- os ganchos do plugin (só a skill vai);
- o caminho TUI + ganchos para quem prefere terminal: o perfil `agy` simples
  da fase 1 continua existindo, sem integração.

## Proposta de fases (revista para o ACP)

1. **Perfil básico** (feito/em curso no terminal rust): `agy` como terminal
   simples. Corrigir o comentário "não há flag de esforço" (há `--effort`),
   filtrar `ANTIGRAVITY_*` do ambiente e poupar o daemon `remote-control`.
2. **ADR + porta de processo com pipes** (driver) **+ feature `acp`** (core),
   testada contra um agente ACP falso em teste: handshake, prompt, update,
   pedido de permissão e cancelamento.
3. **Nó ACP do agy:** perfil com transporte `acp`, papel via `_meta`, conversa
   por `sessionId` (load → new), fim de turno, marcador, fila e `egeon send`,
   e o chat com turnos e blocos (mapeamento das ferramentas do agy).
4. **Permissão e pergunta:** `session/request_permission` na bandeja do chat;
   `ask_question` como botões.
5. **Cabeçalho e consumo:** modelo e esforço por `configOptions`, uso e
   medidor de contexto, comandos de barra.
6. **Plugin `egeon`:** a skill dos vizinhos e o manual do maestro em
   `~/.gemini/config/plugins/egeon/skills/`. Ganchos só se o `_meta` falhar.

O que precisa de decisão no `3-proposta.html`: o nó sem terminal (ADR novo), a
porta de processo com pipes e a extensão do ADR-054 ao plugin do agy (já
aprovada pelo usuário). As três entradas foram redigidas como perguntas
abertas #85–87, no formato do `3-proposta.html`, para o maestro registrar:
este terminal só edita este documento.

## Itens em aberto, medidos

Rodados em 2026-12-04 pelo `agy acp`, nas mesmas condições da seção de testes
(`HOME` temporário, nada em `~/.gemini`), com 4 turnos curtos. Evidência em
`/tmp/agytest/logs/b1-identidade-cancel.jsonl`, `ancestry-*.txt` e
`b2-geminidir.jsonl`.

| Item | Resultado | O que muda |
|---|---|---|
| Identidade do `egeon` chamado de dentro do agy | Cadeia de `/proc` do comando do `run_command`: `ancestry.sh` → **`agy acp`** → cliente. Do gancho: `ancestry.sh` → `hook.sh` → `sh -c` → **`agy acp`**. Os dois herdam `EGEON_*` | O core registra o **pid do `agy acp`** como dono do nó, no lugar do pid do shell do pty, e o `terminal/peer.rs::owner` acha o nó sem mudança. `egeon send/peek/trace` e as guardas de cadeia funcionam de dentro do agy |
| `session/cancel` no meio do turno | Mandado 8 s depois de o `sleep 40` começar. Volta na hora: `tool_call_update` `status:"failed"`, `rawOutput {output:"Command was terminated by signal or canceled…", exit_code:-1}`, e a resposta do prompt com **`stopReason:"cancelled"`** (com `usage`). No transcript, o passo fica `GENERIC` `status:"CANCELED"` | Parar o nó = notificação `session/cancel`, sem matar o processo; a sessão continua utilizável (o prompt seguinte rodou). O comando em curso é morto pelo agy |
| `/compact` como texto no `session/prompt` | **Executado como comando**, não lido pelo modelo como texto: nenhuma `agent_message_chunk`, `end_turn` com `usage` (≈580 tokens de saída, o resumo) e, no transcript, um passo novo **`CHECKPOINT`** (*"Resuming from a compaction…"*) depois do `USER_INPUT` "/compact". `usage_update.used` subiu de 9 831 para 11 340 | Os comandos do `available_commands_update` vão como texto `/<nome>` no prompt, como o padrão do ACP. O leitor do transcript precisa conhecer o tipo `CHECKPOINT`. O chat precisa mostrar "conversa compactada", porque não vem mensagem |
| `--gemini-dir` com login | `agy acp --gemini-dir /tmp/agytest/gdir/.gemini --app-data-dir no1`: respondeu (*"MORANGO ok"*), e tudo foi para `gdir/.gemini/config/` (skills, plugins, `config.json`) e `gdir/.gemini/no1/` (conversas, `brain/`, log). O `HOME` não recebeu nenhum arquivo novo | Dá para isolar os dados por nó ou por bancada, mas **não troca de conta**: o login é o mesmo. Se o Egeon usar `--gemini-dir`, o plugin `egeon` vai em `<dir>/config/plugins/egeon/`, e não só em `~/.gemini/config/`. Os ganchos de `.agents/` do workspace continuam valendo |

Continua de fora o onboarding da TUI num `HOME` novo, que depende da resposta
do usuário sobre a caixa de coleta de dados.

Dois fatos novos para o desenho: o comando longo vira **assíncrono** sozinho
(`WaitMsBeforeAsync`, `NotificationTimeoutSeconds` nos `args` do
`run_command`), e o agente pode reportar o fim depois. E o tipo de passo
`CHECKPOINT` entra no leitor do transcript.

## Modo automático e regras de permissão, medidos

Rodados em 2026-12-06 com o `agy` 1.5.24 pelo `agy acp`, um `HOME`
temporário por cenário (nada no `~/.gemini` real), Linux x86_64. Em cada
cenário, dois turnos: um comando inofensivo (`echo sonda-ok`) e um arriscado
(`rm lixo.txt` de um arquivo da pasta). O script aprovava o que fosse pedido e
anotava cada `session/request_permission`.

| Cenário | Modo anunciado | Pediu permissão? |
|---|---|---|
| Nada configurado | `default` (lista: `default`, `accept-edits`, `plan`) | `echo` e `rm` |
| `"agentMode": "auto"` no `~/.gemini/antigravity-cli/settings.json` | `default`, sem `auto` na lista | `echo` e `rm` |
| O mesmo, com `agy acp --sandbox` | `default`, sem `auto` | `echo` e `rm` |
| `session/set_mode` `auto` e `session/set_config_option` `mode=auto` | — | erro `-32602` *"Auto mode is not available: it needs the OS terminal sandbox and may not be rolled out to you yet"* |
| `set_config_option` `mode=accept-edits` | `accept-edits` (vem `current_mode_update` e `config_option_update`) | `echo` e `rm` |
| `set_config_option` `mode=plan` e de volta a `default` | aceitos | — |
| `"permissions": {"allow": ["command(echo)"]}` | `default` | `echo` e `rm`: a regra não valeu |
| Outras grafias (`command(echo *)`, `command(echo:*)`, `command(echo sonda-ok)`, `run_command(…)`), também com `"toolPermission": "request-review"` | `default` | `echo` e `rm` |
| `"toolPermission": "always-proceed"` | `default` | nada: os dois rodaram |
| `agy acp --dangerously-skip-permissions` | `default` | nada: os dois rodaram |

O que isso diz:

- **O `auto` não existe para esta conta**, nem pelo settings, nem pelo
  protocolo. O erro do agy aponta duas causas: o sandbox de terminal do
  sistema e um lançamento gradual. Nesta máquina o sandbox também não subiria:
  o kernel restringe user namespaces sem privilégio
  (`kernel.apparmor_restrict_unprivileged_userns = 1`, o padrão do Ubuntu), e
  `unshare -Ur` falha. Quando a conta e o sistema tiverem o `auto`, ele chega
  na lista do seletor `mode` e o Egeon o mostra sem mudança.
- **As regras `permissions.allow` do settings não valem pelo ACP** no 1.5.24,
  ao contrário do que a documentação diz. O settings é lido (o
  `toolPermission` vale), mas a regra não.
- **O que tira as perguntas hoje aprova tudo**: `toolPermission:
  always-proceed` ou `--dangerously-skip-permissions`, os dois sem distinção
  entre `echo` e `rm`. Usar um deles é decisão do usuário (proposta nova), e
  o Egeon não grava no settings dele.
- **`accept-edits` não muda os comandos**: continua perguntando `echo` e
  `rm`. Aprova só edição de arquivo na pasta.

No Egeon, o seletor de modo do nó ACP mostra os modos que o agente anuncia
(com a descrição de cada um), troca por `session/set_config_option` na mesma
conversa e grava a escolha no nó, que a reaplica ao retomar. O modo que o
agente troca sozinho (`current_mode_update`, o fim de um plano) aparece no
seletor. Agente que só anunciasse `modes`, sem o seletor `mode` nos
`configOptions` (o `session/set_mode` do ACP), fica sem seletor: o `agy` traz
os dois.

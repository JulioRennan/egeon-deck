# Contrato do socket — skills (decisão 93)

O maestro é o dono deste contrato. `core` implementa e grava os exemplos em
`rust/crates/egeon-core/fixtures/protocol/` (comandos e o tópico); `ui` lê os
mesmos exemplos nos testes de contrato. Mudança aqui passa pelo maestro.

O design está no canvas "Egeon — Skills: criação e vínculo" (artboards Main,
NovaSkill, Vincular, Bancada, BancadaSkill, Terminal).

## Em disco (só o core conhece)

```
~/.egeon-next/skills/
├─ library/<nome>/SKILL.md      o frontmatter (name, description) é o core que escreve
├─ library/<nome>/<outros>.md   arquivos que o SKILL.md cita
├─ library.json                 {"global": ["nome", …], "looks": {"nome": {"item", "color"}}}
└─ mounts/<bancada>/<nó>/.claude/skills/<nome>  → link para library/<nome> (cópia no Windows)
```

Vínculos moram na bancada (o arquivo da bancada que o core já grava):
`skills: {linked: [...], off: [...]}` na bancada e em cada nó de agente.
`off` da bancada só vale para skill global; `off` do nó vale para a global, a
vinculada à bancada, a `imported` e a `repo` — só naquele agente.

O que vale para um agente = linked(nó) + (linked(bancada) − off(nó)) +
(globais − off(bancada) − off(nó)) + (imported e repo − off(nó)). Shell não
recebe skill. Mudou o vínculo, a biblioteca ou a
bancada: o core recalcula as pastas `mounts/` dos nós afetados (o Claude Code
recarrega sozinho no próximo turno). Nó removido: a pasta dele sai.

Entrega por perfil: campo novo `skills_dir` no `AgentProfile` (Claude:
`["--add-dir", "{dir}"]`, `{dir}` = `mounts/<bancada>/<nó>`). Perfil sem ele
recebe, no system prompt da subida, um índice: nome, descrição e o caminho do
`SKILL.md` na biblioteca. Nó com comando próprio (sem as flags do perfil): não
recebe nada.

Bloqueio na subida: campo novo `skill_deny` no `AgentProfile` (Claude:
`["--disallowedTools", "Skill({name})"]`; a parte com `{name}` se repete uma
vez por skill). O nó sobe proibindo off(nó) + off(bancada), menos o que vale
nele. É o único bloqueio das `imported` e `repo` (o CLI as acha sozinho); as
`egeon` já saem da pasta e do índice e entram por garantia. Só vale ao
reiniciar o terminal. Medido no Claude Code 2.1.346: a ferramenta `Skill`
naquela skill é recusada e as outras seguem; o `/<nome>` digitado direto na
TUI ainda passa (o do composer vira "use a skill", que é barrado).

Só leitura, listadas mas não montadas (o CLI já carrega sozinho):
- `imported`: `<config do nó>/skills/*`, menos `egeon` e `egeon-maestro`;
- `repo`: `<raiz da bancada>/.claude/skills/*`.

## Tópico `skills/<bancada>`

Empurrado ao assinar e a cada mudança (biblioteca, vínculos, nós da bancada).

```json
{
  "library": [
    {"name": "revisao-de-pr", "description": "Revisa diffs antes de abrir PR…",
     "source": "egeon", "global": false, "files": ["SKILL.md", "checklist.md"],
     "elsewhere": ["egeon-site", "api/claude"]},
    {"name": "escrever-testes", "description": "Testes primeiro…",
     "source": "imported", "global": true, "config": "/Users/x/.claude-personal",
     "files": ["SKILL.md"]},
    {"name": "rust-ffi", "description": "…", "source": "repo", "global": false,
     "files": ["SKILL.md"]}
  ],
  "workbench": {"linked": ["flutter-widgets-egeon"], "off": ["docs-pt-br"]},
  "nodes": [
    {"node": "claude", "kind": "agent", "linked": ["revisao-de-pr"],
     "off": ["escrever-testes"], "delivery": "live",
     "effective": [
       {"name": "revisao-de-pr", "from": "node"},
       {"name": "flutter-widgets-egeon", "from": "workbench"},
       {"name": "commits-convencionais", "from": "global"},
       {"name": "rust-ffi", "from": "repo"}
     ],
     "conflicts": [],
     "pending": ["revisao-de-pr"],
     "used": ["commits-convencionais"],
     "restart": ["escrever-testes"]},
    {"node": "sh", "kind": "shell", "linked": [], "off": [], "delivery": "none",
     "effective": [], "conflicts": [], "pending": [], "used": [], "restart": []}
  ]
}
```

- `source`: `egeon` | `imported` | `repo`. Só `egeon` se edita, apaga, vincula
  ou desliga.
- `elsewhere`: as OUTRAS bancadas em que a skill está vinculada, pelo nome:
  `"bancada"` (vínculo da bancada) ou `"bancada/nó"`. Vazia = sem vínculo em
  lugar nenhum fora desta. Só `egeon` tem; as outras vêm com `[]`.
- `nodes`: os agentes e os shells da bancada (web e fila ficam de fora).
  `kind`: `agent` | `shell`; o shell vem com `delivery: "none"` e listas vazias.
- `pending`: skills que entraram, saíram, ligaram ou desligaram nesse agente
  e que ele ainda não recebeu. Marca quando a conta do que vale muda (vínculo,
  biblioteca, bancada); limpa quando o core entrega a próxima mensagem ao nó
  (entrega `live`: chat, `egeon send`, voz ou o gancho de prompt do CLI) ou
  quando o terminal sobe de novo (qualquer entrega). Agente com `delivery:
  "none"` não pende.
- `used`: skills que o agente usou na conversa atual dele (a do
  `conversationId` do nó), pelos turnos que o chat já leu e pelo turno ao vivo.
- `restart`: skills `imported`/`repo` desligadas ou religadas nesse agente
  depois que o terminal subiu: o bloqueio (ou o desbloqueio) está na linha de
  comando e só vale quando ele reiniciar. Some na subida. Só agente cujo perfil
  tem `skill_deny` (hoje o Claude); nos outros vem `[]`. `effective` já mostra
  o estado novo.
- `delivery`: `live` (pasta de skills, tempo real) | `index` (no system prompt,
  vale ao reiniciar) | `none` (comando próprio).
- `conflicts`: skills `egeon` que valem ali e têm o mesmo nome de uma
  `imported` ou `repo` daquele nó.

- `library[].look` (`{"item": "lupa", "color": "sand"}`, decisão 120) é o item e
  a cor escolhidos para a skill do Egeon; sem escolha o campo não vem, e a UI dá
  um automático pelo nome. O core não conhece a lista de itens: guarda o texto.

## Comandos (`/ui`, `{"id", "cmd", …}`; resposta `{"re", "ok", …}`)

| cmd | campos | resposta |
|---|---|---|
| `skill_read` | `name` | `{name, description, global, source, files: [{path, text}], look?}` — `SKILL.md` sem o frontmatter |
| `skill_save` | `name`, `previous?` (renomear), `description`, `global`, `files: [{path, text}]`, `look?: {item, color}` | ok. Sem `look`, o item fica como está. Cria ou edita. O `SKILL.md` vem sem frontmatter; o core escreve `name`/`description`. Nome: `^[a-z0-9][a-z0-9-]{0,63}$`. Renomear leva os vínculos |
| `skill_look` | `name`, `item`, `color` | ok. Só o item e a cor da skill do Egeon, sem mexer nos arquivos dela |
| `skill_delete` | `name` | ok. Tira de todos os vínculos |
| `skill_link` | `workbench`, `name`, `node?` | ok. Sem `node` = bancada inteira. Shell: erro |
| `skill_unlink` | `workbench`, `name`, `node?` | ok |
| `skill_toggle` | `workbench`, `name`, `node?`, `on` | ok. Sem `node`: global, `imported` ou `repo` (de algum agente da bancada) — desliga em todos os agentes dela. Com `node`: também a vinculada à bancada — desliga só naquele agente |

Erros em português, do ponto de vista de quem usa ("já existe uma skill
'x'", "terminal shell não recebe skill", "skill desconhecida 'x'").

Desligar o que não pode: "a skill 'x' não se desliga aqui: na bancada só a
global; no agente, também a da bancada, a importada e a do repositório".

## No chat

### Uso de skill no turno

Quando o agente chama a ferramenta de skill (no Claude Code, `tool_use` com
`name: "Skill"` e `input.skill`), o passo vira um bloco próprio no tópico
`chat/<bancada>` (e `chat/<bancada>/<nó>`), fora da capa que recolhe os outros
passos:

```json
{"id": "b|u9|2", "message_key": "r|u9", "kind": "skill",
 "from": {"id": "front", "address": "deck/front", "is_agent": true, "role": null},
 "name": "revisao-de-pr", "first": false, "last": true, "depth": 0, "bubble": 1}
```

No histórico (`chat.jsonl`) o passo fica como os outros, com `glyph: "✦"`,
`text: "Usou a skill <nome>"` e `skill: "<nome>"`.

### Aviso de mudança

Link, unlink e toggle que mudaram algo (e o vínculo automático do `/skill`,
abaixo) viram uma linha discreta na conversa da bancada, na hora em que
aconteceram:

```json
{"id": "n|1", "message_key": "n|1", "kind": "skills_note",
 "text": "você adicionou revisao-de-pr a front · vale na próxima mensagem dele",
 "action": "added", "skills": ["revisao-de-pr"], "node": "front",
 "at": "2026-12-13T14:02:11.000Z", "first": true, "last": true, "depth": 0}
```

- `action`: `added` | `removed` | `on` | `off`. `node` ausente/`null` = a
  bancada inteira.
- Textos: "você adicionou X a codex · vale na próxima mensagem dele" (entrega
  `index`: "· vale quando ele reiniciar"; `none`: "· ele roda com comando
  próprio e não recebe skill"), "você adicionou X à bancada · vale na próxima
  mensagem de cada agente", "você tirou X de codex", "você tirou X da bancada",
  "você ligou X em codex · …", "você desligou X em codex", "você desligou X na
  bancada". Ligar ou desligar uma `imported`/`repo` num agente que bloqueia na
  subida leva "· vale quando ele reiniciar" ("você desligou X em claude · vale
  quando ele reiniciar").
- Na conversa de um nó aparecem os avisos dele e os da bancada.
- Ficam na memória do core até a conversa ser limpa; não vão para o
  `chat.jsonl`.

### `/` no composer

`chat_complete` com `/` traz primeiro as skills do agente, `kind: "skill"` (as
que valem nele, inclusive `imported` e `repo`), depois as da biblioteca que ele
não tem, `kind: "skill:library"`, e por fim os comandos do CLI (sem repetir
nome de skill). `detail` é a descrição. Vale para qualquer CLI: agente sem
lista de comandos recebe só as skills.

Ao mandar (`chat_send`), mensagem que começa com `/<skill>` vai como
`use a skill <skill>: <resto>` (sem resto, só `use a skill <skill>`). Skill da
biblioteca que o agente não tem é vinculada ao nó antes (com o aviso). Agente
com entrega `index` ou `none` recebe também onde está o arquivo:
`use a skill <skill> (o SKILL.md está em <caminho>): <resto>`. `/` que não é
skill passa como está.

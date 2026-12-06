# Roadmap do Egeon Deck

O que está pensado para as próximas versões, e por quê. Nada aqui é promessa de
data: é o rumo, aberto para quem quiser acompanhar, comentar ou contribuir.

Cada item tem um estado:

| Estado | Quer dizer |
|---|---|
| **ideia** | o rumo, ainda sem desenho |
| **proposta** | desenho pronto, esperando decisão |
| **decidido** | vai ser feito; a decisão está em [`docs/01-decisoes.md`](docs/01-decisoes.md) |
| **feito** | saiu numa versão; está no [`CHANGELOG.md`](CHANGELOG.md) |

Quer discutir um item ou sugerir outro? Abra uma
[issue](https://github.com/JulioRennan/egeon-deck/issues).

---

## A skill do Egeon entregue na subida do agente, sem mexer na sua config

**Estado:** proposta

### O problema

Nenhum CLI de agente sabe que o Egeon existe. Para um agente falar com os
vizinhos da bancada, ele precisa de duas coisas:

- o comando `egeon` no PATH, que o Egeon já põe em todo terminal;
- uma **skill** que ensine quando e como usá-lo: a dos vizinhos e o manual do
  maestro.

A skill é o que faz o agente acionar o terminal ao lado quando você diz
"pede pro revisor olhar isso", em vez de abrir um subagente escondido do
próprio CLI. Instrução no início da conversa não basta: vinte mensagens
depois ela já se diluiu (ADR-054).

Cada CLI só carrega skill das próprias pastas de configuração, e hoje cada um
recebe a do Egeon de um jeito diferente:

| CLI | Hoje |
|---|---|
| Claude Code | recebe a skill numa pasta de config do próprio Egeon; o seu `~/.claude` fica intocado |
| Antigravity CLI (`agy`) | em integração ([PR #15](https://github.com/JulioRennan/egeon-deck/pull/15)): o plugin `egeon` iria para o seu `~/.gemini` |
| Codex | sem skill: as instruções entram como primeira mensagem |
| OpenCode | sem skill: as instruções entram como primeira mensagem |

### A proposta

O Egeon deixa de instalar qualquer coisa na sua config. Cada agente sobe
apontado para uma pasta que o Egeon monta na hora, com uma cópia da sua config
e a skill do Egeon por cima:

```
a sua config do CLI                 ← o Egeon só lê
        │ cópia seletiva, a cada agente que sobe
        ▼
pasta do Egeon para aquele CLI      ← a cópia + a skill egeon
        ▲
o agente sobe apontado para cá
```

Como cada CLI recebe a pasta:

| CLI | Como apontar | Onde a skill entra |
|---|---|---|
| Claude Code | `CLAUDE_CONFIG_DIR` | `skills/` |
| Antigravity (`agy acp`) | `--gemini-dir` | `config/plugins/egeon/` (o `agy` só lê skill de plugin) |
| Codex | `CODEX_HOME` | `skills/` |
| OpenCode | a confirmar | `skills/` |

O texto da skill é um só para todos; muda apenas para onde ele vai.

### O que muda para quem usa

- **A sua config nunca é escrita.** O CLI que você abre fora do Egeon continua
  exatamente como você deixou.
- **As suas skills, plugins, regras e ajustes continuam valendo** dentro do
  Egeon, pela cópia.
- **Codex e OpenCode passam a receber a skill**, e falam com os vizinhos tão bem
  quanto o Claude Code.
- **O que você mudar no CLI dentro do Egeon não volta para a sua config.**
  Instalar um plugin ou trocar um ajuste por dentro de um nó vale só ali; para
  valer sempre, mude na sua config, que a próxima subida copia.

### Cuidados do desenho

1. **A cópia é seletiva:** skills, plugins, regras e ajustes. Conversas não são
   copiadas; cada lado fica com as suas.
2. **O login não é copiado.** No Claude Code e no Codex a pasta de config também
   guarda a conta, e uma cópia do token sairia de sincronia na renovação,
   derrubando uma das sessões. O login aponta para o original, e existe uma
   credencial só. No `agy` isso não acontece, porque o login fica no chaveiro do
   sistema.
3. **Cópia, não link.** Com a pasta inteira ligada, o que o CLI gravasse dentro
   do Egeon iria para a sua config. A cópia também funciona igual no Windows.
4. **Plugins ligados.** Se a sua config do `agy` liga plugins por uma lista
   explícita, o `egeon` é ligado só na cópia.

### Mais de uma conta

| CLI | Contas |
|---|---|
| Claude Code | uma pasta de config por conta (`~/.claude*`), como já é hoje |
| Codex | o mesmo molde, com `CODEX_HOME` (`~/.codex*`) |
| Antigravity | **ainda não.** O `agy` guarda um login só no chaveiro, o mesmo para qualquer `--gemini-dir` ([issue #1833](https://github.com/google-antigravity/antigravity-cli/issues/1833) do `agy`). Há relatos de variáveis não documentadas que gravam o login na pasta, mas sem garantia entre versões. Entra quando o `agy` oferecer um jeito oficial |
| OpenCode | a levantar |

### Em aberto

- Confirmar no código de cada CLI os caminhos de skill e como apontar a pasta do
  OpenCode.
- Montar a cópia a cada agente que sobe ou uma vez por abertura do app.

### Passos

1. Antigravity: sobe com `--gemini-dir` numa pasta do Egeon, já neste molde.
2. A regra geral, por perfil de CLI.
3. Codex e OpenCode no mesmo molde.
4. Claude Code passa da pasta própria de hoje para a cópia da sua config.

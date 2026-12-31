# Duo: benchmark

Pesquisa de 2026-12-22, para a proposta em [`04-duo.md`](04-duo.md). Li
documentação e código público; **não instalei nem usei nenhum destes produtos**.
"Não achei" quer dizer que as páginas lidas não falam disso, não que não existe.

## Conclusões

1. **A ideia já é produto dos dois maiores.** Em outubro de 2026 saíram o
   Claude Duet (Anthropic) e os dots (OpenAI): uma conversa só, que lembra você
   e toca sessões de código. O Duet já saiu da lista de espera; os dots chegaram ao
   plano Plus em 14 de dezembro.
2. **Cada um cuida só da própria casa.** O Duet fala com Claude Code; os dots,
   com Codex. Não achei nenhum que junte agentes de marcas diferentes,
   organizados em times, com você conferindo o texto exato.
3. **O supervisor com poder demais é o erro mais comum.** Hermes, OpenClaw e
   Agent Deck dão terminal a ele. Dos que li, só o cccos tira tudo, como o Duo.
4. **Aprovar de um lugar só ainda é mal resolvido.** Nos Projects do Claude
   Code, dizer "pode seguir" na conversa principal não libera a sessão parada.
   Um usuário relata mais de 6 horas travado assim.
5. **Lembrar da parada dizendo onde ela parou** não apareceu em nenhum. O que
   existe é detector de agente travado, medido em minutos ou horas.

## Comparação

| Produto | O que o supervisor vê | Terminal e arquivos | Você confere antes | Aprovar dali | Parados | Agentes |
|---|---|---|---|---|---|---|
| **Claude Duet** | nome e estado (fonte secundária) | na nuvem; no Mac, pastas que você der | sim, por padrão | não achei | não achei para sessões | Claude |
| **OpenAI dots** | tarefas que ele delegou | computador próprio na nuvem | por regra | sim, nas ações dele | não achei | Codex, ChatGPT |
| **Claude Code Projects** | o que cada sessão relata no fim | não achei | não achei | não, só dentro da sessão | grupo "Idle" | Claude |
| **Claude Code agent view** | é lista, sem supervisor; resumo por um Haiku | não se aplica | não se aplica | responde pergunta; permissão, só abrindo | não achei | Claude |
| **Hermes Agent** | resumo final, até 24 mil caracteres | sim, os seus | por comando perigoso | não achei para outros CLIs | sem sinal há 4 h | próprio; Claude Code e Codex por skill |
| **OpenClaw** | histórico inteiro de todas, por padrão | sim, os seus | configurável | sim, no chat | checagem de 30 min, desligada | vários, por ACP |
| **Agent Deck** (conductor) | contagem, depois a última resposta | sim | não: responde sozinho se confiante | o supervisor aprova o Codex | acorda se alguém espera ou falha | mais de 14 |
| **cccos** | a tela do agente, 40 linhas | nenhum | só o plano, e só por instrução | não, só no terminal | não achei | Claude |
| **chiefofstaff** | não achei | não achei | sim, no que sai para fora | uma pergunta por cartão | vigia que cutuca | Copilot, Codex, Claude |
| **Gas Town** | "contexto completo" do workspace | é um Claude Code inteiro | não achei | não achei | vigia que cutuca | 11 |
| **Orchestrator.inc** | cartões: agente, PR, CI, revisão | não achei | não achei | avisa no celular | não achei | mais de 35 |
| **Orca** | não achei | não achei | não achei | aba "Needs you" | não achei | mais de 25 |
| **Duo** (proposta) | uma linha por bancada | nenhum | sempre, o texto exato | sim | uma vez por dia, com onde parou | Claude testado; outros a testar |

## Os que mais importam

### Claude Duet
Uma conversa principal, com memória, no navegador, celular e Mac. Resumo toda
manhã, checagem "every few hours" e aviso só quando algo precisa de você. Desde
dezembro inicia sessões do Claude Code e manda mensagem às abertas, pedindo
confirmação "unless you choose to always allow it"
([ajuda oficial](https://support.claude.com/en/articles/17631495-get-started-with-claude-duet)).
Para sessão local, o caminho relatado é o Remote Control
([relato](https://vanja.io/claude-duet/)); a documentação não explica o que ele
lê da sessão. As checagens gastam o limite semanal do plano.

**É a alternativa a não construir nada.** Para bancadas só de Claude, talvez já
resolva parte do problema. Não testei com terminais do Egeon.

### OpenAI dots
Mesma ideia, com computador próprio na nuvem. O acesso ao seu computador vem
desligado, e tarefas locais do Codex dependem dele
([anúncio](https://openai.com/index/introducing-dots/),
[ajuda](https://help.openai.com/articles/20001530)). Conversar com o dot não
gasta limite; o que ele delega, gasta.

### Hermes Agent
Agente pessoal aberto da Nous Research, com 275 mil estrelas. Não é um
supervisor de sessões abertas: cria ajudantes e tarefas próprias, com quadro
([kanban](https://hermesagent.com/docs/user-guide/features/kanban)).
- **Bom:** a memória tem teto fixo, de 2.200 caracteres, e não é resumida sozinha
  ([memória](https://hermesagent.com/docs/user-guide/features/memory)). Tarefa
  bloqueada diz o motivo: falta resposta sua, permissão, dependência ou falha
  passageira. Rotina que não tem nada a dizer responde `[SILENT]`.
- **Fraco:** com Claude Code interativo, ele lê a tela do tmux para descobrir se
  terminou ([skill](https://hermesagent.com/docs/user-guide/skills/bundled/autonomous-ai-agents/autonomous-ai-agents-claude-code)).
  O Egeon já sabe isso pelos ganchos. E "Agents are **not** sandboxes": ele tem o
  seu acesso aos arquivos ([profiles](https://hermesagent.com/docs/user-guide/profiles)).

### OpenClaw
Assistente pessoal aberto, com 397 mil estrelas, que fala por qualquer
mensageiro e abre Claude Code, Gemini CLI e outros
([ACP](https://docs.openclaw.ai/tools/acp-agents)). Por padrão o agente lê e
escreve em todas as sessões, e o texto volta "including tool results and any
credentials in them"
([sessões](https://docs.openclaw.ai/concepts/session-tool)). É o oposto do que
você pediu. O manual dele recomenda um leitor sem ferramentas para texto de
terceiros, e avisa que mesmo o resumo segue não confiável
([segurança](https://docs.openclaw.ai/gateway/security/prompt-injection)).

### Agent Deck
O mais parecido no comportamento: um agente permanente que vigia os outros
([guia](https://github.com/asheshgoplani/agent-deck/blob/main/docs/guide/conductor.md)).
Do [código](https://github.com/asheshgoplani/agent-deck/blob/main/internal/session/conductor_templates.go):
- lê primeiro só a contagem por estado, e proíbe a lista completa para triagem;
- separa `NEED:` e `[urgent]` (chegam na hora) de `[info]` (vai num resumo);
- pedido sem resposta sai de cena depois de 3 rodadas.

### cccos
O mais parecido na arquitetura: chefe em Claude Code com `--tools ""`, sem fazer
trabalho nenhum ([código](https://github.com/oieduardorabelo/claude-code-chief-of-staff/blob/main/cmd/cccos/chief.go)).
Projeto de uma pessoa, 2 estrelas, sem commits desde novembro. Diferenças: a
conversa dele cresce, ele lê a tela dos agentes, e a confirmação é só uma
instrução no prompt, que o programa não garante.

## O que dá errado na prática

São relatos individuais, não medidas:

- O orquestrador **inventou uma decisão do usuário** e a repassou a outra sessão
  ([#109349](https://github.com/anthropics/claude-code/issues/109349)).
- **Refez trabalho** que o usuário tinha mandado parar
  ([#99979](https://github.com/anthropics/claude-code/issues/99979)).
- **Pediu confirmação demais**, e as aprovações não chegavam às sessões
  ([#103624](https://github.com/anthropics/claude-code/issues/103624); outro
  usuário discorda).
- Agentes **param no meio sem avisar**
  ([#12023](https://github.com/OrchestratorInc/agent-orchestrator/issues/12023)).
- Quem toca várias sessões fala em **limite de 2 ou 3** por falta de atenção, não
  de máquina ([Hacker News](https://news.ycombinator.com/item?id=47573483)).

O primeiro caso tem resposta no próprio Claude Code: mensagem vinda de outra
sessão "never counts as your consent"
([regra](https://code.claude.com/docs/en/cross-session-messaging)). O recado do
Duo chega como seu, então só pode sair com o texto que você leu.

## O que muda no Duo

| Antes | Agora | Por quê |
|---|---|---|
| "Mostrar antes de enviar" podia ser desligado | sempre mostra o que foi reescrito; `@bancada` segue direto | decisão inventada, #109349 |
| responder permissão era a etapa 3 | entra na etapa 1, porque não precisa de modelo | é onde os outros falham |
| lembrete de parada todo dia, sem fim | para depois de 3 sem resposta; a bancada fica no quadro | regra do Agent Deck |
| "espera você" é uma coisa só | diz o tipo: permissão, pergunta ou erro | motivos do Hermes |

## Onde o Egeon ainda se diferencia

- **Marcas misturadas** na mesma bancada, com a mesma visão de todas.
- **A bancada é um time**, com maestro e trilha. O recado vai ao time, não a uma
  sessão solta.
- **O estado vem de ganchos**, não de ler a tela nem de pedir resumo a um modelo.
- **Local**, com a conversa no seu computador. O modelo que lê o quadro continua
  sendo o do seu CLI.

O risco: se você usar só Claude, o Duet cobre boa parte disso e melhora todo mês.
E o nome fica perto demais: **Duo** e **Duet**.

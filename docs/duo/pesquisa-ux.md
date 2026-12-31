# Duo: pesquisa de interface (supervisão de agentes autônomos)

2026-12-29. Complementa [`05-duo-benchmark.md`](../05-duo-benchmark.md). Li documentação
pública; **não usei nenhum produto**. **Doc** = a página diz. **Inferência** = leitura minha
para o Egeon. **[resumo]** = veio de resumo automático de página longa, conferir antes de
citar. As páginas foram lidas por agentes leitores; não reli o original.

## 1. Como mostram que um item está com um agente

- **Linear:** o agente não é o responsável. É um campo à parte, *delegate*, e a pessoa
  continua dona ([doc](https://linear.app/docs/assigning-issues)). Há visões filtradas e
  relatórios por delegado ([doc](https://linear.app/docs/agents-in-linear)). Avatar do agente
  ao lado do humano: só em fonte secundária.
- **Claude Code agent view:** ícone por estado (animado trabalhando, amarelo "precisa de
  você", verde, vermelho, cinza), grupos Pinned / Ready for review / Needs input / Working /
  Completed, filtros `s:`, `a:` (agente), número de PR colorido na direita da linha
  ([doc](https://code.claude.com/docs/en/agent-view)).
- **Copilot:** sessões num painel e numa aba "Agents"; commit é do Copilot com a pessoa como
  coautora ([doc](https://docs.github.com/en/copilot/concepts/agents/cloud-agent/agent-management)).
- **Jira:** agente é atribuível no item e há seção "Agents" nele **[resumo]**
  ([doc](https://support.atlassian.com/jira-software-cloud/docs/collaborate-on-work-items-with-ai-agents/)).
- **Não achei:** borda ou cor de moldura para "item sob comando de agente" em nenhum.
  Tratamento de Cursor, Codex, Factory e Conductor para essa distinção também não achei.

## 2. Assumir e devolver; digitar no meio

| Produto | Assumir / devolver | Mensagem no meio |
|---|---|---|
| Devin ([doc](https://docs.devin.ai/work-with-devin/devin-session-tools)) | para a sessão, usa o IDE, retoma e **conta o que mudou** | há "side chat" só de leitura, que não interrompe |
| Cursor ([doc](https://docs.grok.com/build/agents-window/cloud-agent/capabilities)) | assume o desktop remoto e devolve "a qualquer momento" | não achei |
| OpenAI dot ([doc](https://help.openai.com/en/articles/20001530)) | "Take control" no navegador, depois "Return control" | não achei |
| Claude agent view ([doc](https://code.claude.com/docs/en/agent-view)) | anexa (recebe um recap do que houve) e desanexa sem parar | entra na **fila**, não interrompe; `/stop` para já |
| Copilot ([doc](https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/track-copilot-sessions)) | parar preserva os commits | aplicada ao fim da chamada de ferramenta atual |
| Linear ([sinais](https://linear.app/developers/agent-signals)) | "Send stop request"; troca ou remove o delegado | vira `prompt` na sessão; fila ou interrupção não dito |

- **Não achei** trava que impeça pessoa e agente de escreverem ao mesmo tempo. O Devin só
  recomenda pausar antes, para evitar "conflicting changes".
- **Inferência:** no Egeon o terminal é o mesmo para os dois. "Digitar no meio" precisa de
  regra explícita: tecla da pessoa = o Duo para de injetar **naquela bancada**, mostra
  "você assumiu", e só volta com "Devolver ao Duo", que leva um resumo do que mudou. As
  outras bancadas seguem.

## 3. Tarefa longa: plano, bloqueio, resultado, caixa única

- **Linear:** plano é lista de passos com `pending / inProgress / completed / canceled`;
  estados de sessão `pending, active, error, awaitingInput, complete, stale`, derivados da
  última atividade ([doc](https://linear.app/developers/agent-interaction)). Sem sinal em
  10 s = "unresponsive"; sem atividade em 30 min = *stale*
  ([doc](https://linear.app/developers/agent-best-practices)).
- **Claude:** a linha bloqueada mostra **a própria pergunta** e há quanto tempo espera
  ("waiting 3m") ([doc](https://code.claude.com/docs/en/agent-view)). `/goal` mostra
  condição, tempo, turnos, gasto e o último motivo do avaliador
  ([doc](https://code.claude.com/docs/en/goal)).
- **Factory:** plano em funcionalidades agrupadas em marcos; "Mission Control" mostra quem
  faz o quê ([doc](https://docs.factory.com/docs/missions/running-cli)). A página de Missions
  está marcada como obsoleta, trocada por "workstreams".
- **Devin:** manda o plano curto antes de executar
  ([doc](https://docs.devin.ai/work-with-devin/testing-and-recordings.md)); agrupa ações
  repetidas com contador ([doc](https://docs.devin.ai/work-with-devin/devin-session-tools)).
- **Caixa:** a visão "Scheduled" do Codex "acts as your inbox" para rodadas, com marcador de
  não lido **[resumo]** ([doc](https://learn.chatgpt.com/docs/automations?surface=app)).
  O agent-inbox da LangChain dá quatro respostas a um agente parado: aceitar, editar,
  responder, ignorar ([repo](https://github.com/langchain-ai/agent-inbox), arquivado).
- **Não achei** caixa única que junte vários assistentes, tarefas e rotinas.

## 4. Autonomia sem pedir a cada passo

- **Níveis:** Factory tem Off / Low / Medium / High, pelo risco máximo sem aprovação, com
  teto do admin ([doc](https://docs.factory.com/cli/user-guides/auto-run)). Claude tem modos,
  entre eles `dontAsk`: o que pediria permissão é negado
  ([doc](https://code.claude.com/docs/en/permission-modes)).
- **Revisor de permissão:** no Codex um agente separado aprova ou nega; se não consegue
  concluir, a ação não roda **[resumo]**
  ([doc](https://learn.chatgpt.com/docs/agent-approvals-security)).
- **Sem resposta humana** (o ponto crítico para "não travar"):
  - Claude auto mode **[resumo]**: prompt com contagem de 2 min; estourou, nega e **segue**
    ([doc](https://code.claude.com/docs/en/permission-modes)). Mas `AskUserQuestion` sempre
    pergunta, e uma rotina pode parar esperando
    ([doc](https://code.claude.com/docs/en/routines)).
  - Duet: termina outras partes da tarefa e traz a aprovação depois
    ([doc](https://support.claude.com/en/articles/17631495-get-started-with-claude-duet)).
  - Jules: **aprova o plano sozinho** após um temporizador se a pessoa sai
    ([doc](https://jules.google/docs/review-plan)).
- **Limites:** `/goal` aceita "pare após 20 turnos", pausa após 3 retentativas e em limite de
  uso ([doc](https://code.claude.com/docs/en/goal)). Devin tem teto por automação (bateu,
  "the session stops") e 50 rodadas/hora
  ([doc](https://docs.devin.ai/product-guides/automations.md)).
- **Não achei** orçamento de tempo ou dinheiro **por tarefa** no Claude Code nem no Codex.

## 5. Rotinas

- **Histórico:** Claude cloud marca cada rodada Succeeded / Failed / Cancelled e explica sob
  "History" por que não rodou; verde não prova que fez
  ([doc](https://code.claude.com/docs/en/routines)).
- **Perdidas e sobrepostas:** Claude Desktop faz **uma** rodada de recuperação (últimos 7
  dias) e registra o motivo do pulo: computador dormindo, rodada anterior em andamento ou
  outras rotinas rodando ([doc](https://code.claude.com/docs/en/desktop-scheduled-tasks)).
- **Falha:** Devin tem estado "Error" após falhas seguidas e aviso "só em falha" por padrão
  ([doc](https://docs.devin.ai/product-guides/scheduled-sessions.md)); enfileirar é opcional,
  com estado "Queued" ([doc](https://docs.devin.ai/product-guides/automations.md)).
- **Silêncio:** Codex só leva à caixa rodada com achado **[resumo]**
  ([doc](https://learn.chatgpt.com/docs/automations?surface=app)). Há relato de rodada
  interrompida e arquivada sem fazer nada
  ([issue](https://github.com/openai/codex/issues/19742), não conferido).
- **Memória:** automações do Cursor têm notas persistentes entre rodadas
  ([doc](https://docs.grok.com/build/agents-window/cloud-agent/automations)).

## 6. Vários assistentes

- **Devin Bots** é o mais próximo: vários coordenadores persistentes, cada um com conexões,
  segredos, memória e acesso próprios, escolhidos numa seção da barra lateral
  ([doc](https://docs.devin.ai/work-with-devin/bots.md)).
- **dots:** um por pessoa ([doc](https://help.openai.com/en/articles/20001530)).
  **Duet:** canais com a mesma memória (só fonte secundária).
- **Não achei** visão que ponha todos os assistentes lado a lado com o estado de cada um.

## 7. Revisar sem ler código

- **Vídeo:** Devin testa depois do CI verde e anexa a gravação
  ([doc](https://docs.devin.ai/work-with-devin/testing-and-recordings.md)). Cursor anexa
  screenshots, vídeos e logs ao PR
  ([doc](https://docs.grok.com/build/agents-window/cloud-agent/capabilities)).
- **Validador separado:** na Factory, critérios de sucesso são definidos **antes do código** e
  validadores rodam ao fim de cada marco, com teste de uso da aplicação
  ([doc](https://docs.factory.com/docs/missions/planning)).
- **Revisor:** o `/review` do Codex usa um revisor dedicado que não altera a árvore
  **[resumo]** ([doc](https://learn.chatgpt.com/docs/code-review?surface=app)). Devin Review
  publica um status no commit
  ([doc](https://docs.devin.ai/work-with-devin/devin-review.md)).
- **Prontidão:** a aba Checks do Conductor junta git, PR, CI, deploy, comentários e pendências,
  e pode segurar o merge ([doc](https://www.conductor.build/docs/reference/checks)).
- **Coordenador:** o Devin coordenador abre filhos, é acordado quando um termina ou precisa de
  algo, e compila o resultado; papel de revisor dos filhos **não** é descrito
  ([doc](https://docs.devin.ai/work-with-devin/advanced-capabilities.md)).

## Padrões que valem para o Egeon (inferência, com a fonte que a inspira)

1. **Dono e delegado separados.** A bancada continua sua; o Duo aparece como delegado, com
   avatar e nome ("com o Duo Loja"). Filtro por Duo na barra lateral.
   [Linear](https://linear.app/docs/assigning-issues)
2. **Grupos por estado, não por Duo:** Precisa de você / Para revisar / Trabalhando /
   Feito. O Duo é etiqueta e filtro. [agent view](https://code.claude.com/docs/en/agent-view)
3. **A linha parada mostra a pergunta e há quanto tempo.**
   [agent view](https://code.claude.com/docs/en/agent-view)
4. **Assumir é um estado visível; devolver leva um resumo do que mudou.**
   [Devin](https://docs.devin.ai/work-with-devin/devin-session-tools)
5. **Recado durante trabalho entra em fila visível e cancelável; "Parar" é ação à parte.**
   [Claude web](https://code.claude.com/docs/en/claude-code-on-the-web)
6. **Pergunta não trava o resto:** estaciona só aquele passo, segue com o que não depende dele.
   [Duet](https://support.claude.com/en/articles/17631495-get-started-with-claude-duet)
7. **Prazo com padrão seguro por risco:** reversível segue; irreversível é negado, nunca
   aprovado por tempo. [auto mode](https://code.claude.com/docs/en/permission-modes)
8. **Plano em marcos com critérios de aceite escritos antes**, e quem valida não é quem fez.
   [Factory](https://docs.factory.com/docs/missions/planning)
9. **Entrega é um cartão de evidências:** critério a critério, check, screenshot ou vídeo e
   "não verificado" explícito. [Devin](https://docs.devin.ai/work-with-devin/testing-and-recordings.md),
   [Conductor](https://www.conductor.build/docs/reference/checks)
10. **Rotina em pista própria:** sessão separada, mesma memória; não sobrepõe a si mesma,
    recupera no máximo uma rodada perdida e registra por que pulou.
    [Desktop tasks](https://code.claude.com/docs/en/desktop-scheduled-tasks)
11. **Silêncio não é sumiço:** sem achado não notifica, mas a rodada fica no histórico; falha
    repetida vira item na caixa. [Devin](https://docs.devin.ai/product-guides/scheduled-sessions.md)
12. **Vivo e parado são calculados pelo app** (ganchos, tempo sem atividade), não declarados
    pelo modelo. [Linear](https://linear.app/developers/agent-best-practices)

## 5 erros a evitar

1. **Pergunta interativa numa execução sem ninguém olhando.** `AskUserQuestion` pergunta mesmo
   sem permissões ([doc](https://code.claude.com/docs/en/permission-modes)). Inferência: o
   maestro de bancada tocada por Duo precisa perguntar ao Duo, não abrir diálogo no terminal.
2. **Aprovar por decurso de prazo** o que não se desfaz
   ([Jules](https://jules.google/docs/review-plan) auto-aprova o plano).
3. **Tratar "concluído" como "entregue".** Claude e OpenAI avisam que rodada verde ou
   "completed" precisa ser conferida ([Claude](https://code.claude.com/docs/en/routines),
   [dot](https://help.openai.com/en/articles/20001530)).
4. **Arquivar rodada sem resultado junto com rodada que quebrou**
   ([relatos no Codex](https://github.com/openai/codex/issues/19742)).
5. **Pessoa e Duo escrevendo no mesmo terminal sem posse definida**
   ([Devin](https://docs.devin.ai/work-with-devin/devin-session-tools) manda pausar antes).

## O que não achei

- Produto que seja "maestro de maestros" **sem acesso ao código** (Devin coordenador e
  Factory têm o repositório).
- Marca visual de "sob comando do agente" na moldura do item.
- Visão única de vários assistentes, e caixa única entre eles.
- Trava técnica de posse entre pessoa e agente.
- Rotinas e tarefas com cota de concorrência separada, documentada como garantia.
- Nota de confiança e tempo de espera por resposta no Devin (páginas não lidas ou erradas).
- Docs oficiais do Agent HQ "mission control" (a busca só trouxe blogs).

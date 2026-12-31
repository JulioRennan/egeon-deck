# O motor do Duo

**Estado:** proposta (2026-12-29). Nada construído. Vence `04-duo.md` e `07-duo-rascunhos.md` onde houver conflito. As peças e o comportamento em vigor estão em [`maquina.md`](maquina.md), que vence este.

**[F]** é fato conferido: no código desta branch, na documentação oficial ou em teste.
**[P]** é proposta; todo número marcado assim é ponto de partida, não medida.
Caminhos partem de `rust/crates/egeon-core/src/`. A branch está 138 commits atrás da `main`; o que só existe lá está dito.

## Correções depois da crítica (2026-12-29)

Estas valem sobre o resto do documento:

1. **Branch por tarefa.** Etapa aceita entra nela sozinha e libera a seguinte. O sim do Julio só no merge para a principal. Sem isso, toda dependência esperaria por ele.
2. **Vagas sem círculo.** Etapa que espera revisão devolve a vaga; revisão tem vaga própria; cada Duo tem 1 garantida dentro do teto geral.
3. **Sem teto de 6 h.** Mede-se falta de avanço. Espera por cota, pessoa ou sono não conta. Ao estourar, replaneja antes de desistir.
4. **`impedida` e `com_voce` não prendem as dependentes.** O Duo replaneja uma vez; depois, botões para o Julio. Esc só interrompe: quem muda a posse é o botão Assumir. `com_voce` ganha lembrete diário.
5. **Começar só com Claude Code.** Codex e OpenCode não têm os ganchos de que a seção 4 depende. Cada motor novo precisa da matriz sinal × saída preenchida e testada.
6. **Dois prazos de pergunta.** Bancada para o Duo: 5 min. Duo para o Julio: o que estiver no cartão, e sem volta nunca vence sozinho.
7. **Verificação com prazo por comando**, matando a árvore de processos. Revisor em toda mudança de código, não só acima de 50 linhas.
8. **Sem limites por padrão** (Julio, 2026-12-29): sem corte de 70%, sem teto de bancadas ao mesmo tempo nem por dia. São opções por Duo, desligadas. As vagas da correção 2 só valem quando um teto está ligado. Seguem as travas contra volta infinita e falta de avanço.

## O desenho em cinco frases

1. **Quem espera é o core, nunca o modelo.** O Duo é uma sequência de chamadas curtas; entre uma e outra não há processo vivo para travar.
2. **O estado mora em disco, não na conversa do CLI.** Cada chamada nasce limpa e recebe do core o que precisa saber.
3. **Toda espera tem dono, prazo e saída padrão.** Quando o prazo vence, o core decide e o resto do trabalho segue.
4. **Conversa, trabalho e rotina têm vagas separadas.** Nenhuma usa a vaga da outra.
5. **O Duo não lê código.** Ele define o aceite, aciona o maestro da bancada e julga as evidências que o core juntou.

"Não travar" aqui quer dizer: nenhum problema em uma bancada para as outras, a conversa ou as rotinas. Não quer dizer que todo trabalho termina (veja o fim da seção 4).

## 1. O que o core já tem e o que falta

| Peça | Onde [F] | Serve para |
|---|---|---|
| Estado de cada agente | `features/activity/model.rs:7-29` | saber quem trabalha, pergunta, falhou ou morreu |
| Recado que espera a pergunta aberta | `features/dispatch/service.rs:211` | mandar trabalho sem virar resposta por engano |
| Recado que responde a pergunta aberta | `features/dispatch/service.rs:200` | responder a bancada |
| Nova tentativa após erro de API | `features/dispatch/failure.rs:56-66` | falha passageira |
| Mesa de permissões e respostas | `features/permission/service.rs:140,166,229` | decidir permissão e pergunta sem tela |
| Maestro aprova o time | `features/maestro/permissions.rs:18-25` | menos pedidos chegam ao Duo |
| Trilha por bancada | `features/trace/store.rs:39` | o que cada agente disse que fez |
| Criar worktree e bancada | `features/worktree/routes.rs:121`, `runtime/actor/node_commands.rs:714` | uma frente isolada por tarefa |
| Reiniciar agente mantendo a conversa | `runtime/actor/node_commands.rs:341` | recuperar CLI pendurado |
| Chamar CLI sem terminal, com prazo | `ports/runner.rs:40-44`; usado em `runtime/actor/bench_naming.rs:171-174` | base das chamadas do Duo |
| Processo com canos, em stream | `ports/pipe.rs:93` | acompanhar e cancelar uma chamada |
| Origem pelo pid, não pelo texto | `features/terminal/peer.rs:18`, `runtime/actor.rs:368` | saber que quem pediu foi o Duo |
| Gravação atômica | `features/json_file.rs:53-81` | memória e trabalhos |
| Consumo por bancada | `features/usage/ledger.rs:25` | conta do trabalho |
| Suspender e acordar agente | só na `main`: `runtime/actor/suspend.rs` (decisão 108) | bancada parada sem gastar memória |

**Falta** [F, procurado no código]: tarefa com prazo e dependência; qualquer relógio de rotina; posse da bancada; origem "Duo"; teto para agente que trabalha sem fim; coleta de diff e de teste; teto de tempo no git.

Quatro comportamentos de hoje que derrubariam o Duo se ninguém mexer [F]:
- **Permissão espera ~23 dias** (`features/agent/claude/hooks.rs:46`). E o maestro não aprova o próprio pedido: ele fica esperando o Julio.
- **Agente com gancho fica em "trabalhando" para sempre** se o `Stop` não vier: o estado segue `turn_in_flight`, sem teto (`features/dispatch/target.rs:678-679`).
- **A fila de entrega vive só em memória**, e ao abrir o app só a bancada da frente sobe (`runtime/actor.rs:331-335`).
- **Quem chama o socket sem ser de um terminal é tratado como o Julio**, sem guardas (`features/dispatch/service.rs:236`). O processo do Duo cairia aí.

## 2. As sessões

"Sessão" aqui é uma **raia** do Duo, com id próprio e presa à pasta dele. Não é uma conversa aberta no CLI. [P]

| Raia | Nasce | Morre | Vagas por Duo |
|---|---|---|---|
| **Conversa** | o Julio escreve | na resposta, teto de 2 min | 1, só dela |
| **Trabalho** (uma por trabalho) | evento: entrega, pergunta, impedimento, prazo | ao decidir o próximo passo, teto de 5 min | 2 |
| **Rotina** | o relógio dispara | ao entregar, teto de 10 min | 1, só dela |
| **Curadoria** | memória perto do teto | ao propor a limpeza, teto de 2 min | usa a vaga de trabalho |

Quem fica oito horas trabalhando é a bancada; o Duo acorda umas quinze vezes, um minuto cada.

**Por que não retomar a mesma conversa do CLI** (`--resume`):

- **Perde dado calado.** Testei duas retomadas simultâneas da mesma sessão: as duas saíram com 0, e na seguinte uma das informações tinha sumido [F]. A [documentação](https://code.claude.com/docs/en/sessions.md) avisa que mensagens podem faltar.
- **Cresce até compactar**, e aí quem decide o que esquecer é o CLI.
- **Prende ao motor.** Cada CLI retoma de um jeito.

O preço é reenviar o contexto a cada chamada (teto na seção 3). As **bancadas** continuam retomando a conversa delas.

**Isolamento, testado [F]:** com uma chamada presa numa ferramenta, outra respondeu em 2 s. As raias são processos separados e o ator só recebe o resultado. O que elas dividem é o limite do plano.

**Conversa durante o trabalho.** "Como está o Pix?" é respondido com o estado em disco, sem interromper ninguém. "Para o Pix" vira comando do core, que vale mesmo com o modelo fora do ar. A UI precisa de botões para parar, pausar e retomar que não passem pelo modelo.

## 3. Uma memória por Duo

```
<pasta do app>/duos/<id>/
  duo.json                 nome, projetos, motor, limites, pausado
  memoria.jsonl            fatos e decisões, só anexa: a fonte
  memoria.json             o retrato em vigor, refeito a partir do jsonl
  diario.jsonl             o que cada raia fez, numerado
  conversa.jsonl           as falas com o Julio
  trabalhos/<id>.json      plano, aceite, tarefas, prazos, tentativas
  trabalhos/<id>/          pacotes de entrega e registros de verificação
  rotinas.json             quando, o quê, próxima hora, falhas seguidas
```

**Cada fato:** `seq`, hora, raia, tipo (`fato`, `decisão`, `preferência`), texto de até 280 letras, origem (`julio`, `duo`, `de fora`) e, se corrige outro, qual. [P]

**Quem escreve é só o core.** A raia pede por ferramenta (`anotar`, `corrigir`). O ator já é o dono único do estado, então os pedidos entram em ordem e ganham `seq`. Uma tarefa gravadora por Duo cuida do disco, no molde do `saver` de `runtime/mod.rs:210`.

**Escritas que se cruzam:**
- Anotar nunca conflita: só anexa.
- `corrigir` leva o `seq` que a raia leu. Se já mudou, o core recusa e devolve o valor novo.
- Acionar bancada exige que a tarefa seja da raia. Duas raias não mandam na mesma bancada.

**Como uma raia sabe o que a outra fez:** o começo de cada chamada traz as últimas linhas do diário. Além disso, toda resposta de ferramenta traz as novidades desde o início da chamada. O atraso máximo é um passo do modelo.

**O que entra em cada chamada** [P, em letras]:

| Bloco | Teto | Conversa | Trabalho | Rotina |
|---|---|---|---|---|
| papel e regras | 4.000 | sim | sim | sim |
| memória em vigor | 6.000 | sim | sim | sim |
| quadro das bancadas | 5.000 | todas | só as da tarefa | só o que ela pede |
| diário recente | 3.000 | sim | sim | sim |
| últimas falas | 8.000 | sim | só as ligadas ao trabalho | não |
| ficha do trabalho | 8.000 | resumo de cada um | inteira | não |

São no máximo 34 mil letras, perto de 10 mil tokens. O que passar do teto o core corta por idade; o modelo busca o resto com `procurar`.

**Compactar.** O core nunca depende do modelo para caber. Perto do teto, a curadoria **propõe** junções e o core aplica. Se ela falhar, saem do retrato os fatos mais antigos que o Julio não fixou. Nada é apagado: o jsonl fica, e a busca o alcança.

**Reinício.** Anexar, `fsync`, depois trocar o retrato por `rename`. Última linha cortada ao meio é descartada na leitura. Retrato perdido se refaz pelo jsonl.

**O que muda da proposta antiga:** fatos e decisões do trabalho entram sem pedir. **Preferência do Julio e texto de fora continuam pedindo.** Ele vê e corrige tudo nos ajustes.

## 4. Nunca travar

Regra do core, com teste automático: **nenhuma tarefa existe num estado de espera sem prazo e sem saída padrão.** A única exceção é "com você" (seção 7), que não segura mais ninguém.

`na fila → preparando → trabalhando → conferindo → aceita`, com os desvios `corrigindo`, `impedida`, `com você` e `desistida`.

Tarefa **impedida** devolve a vaga na hora. O que não depende dela continua, e o Julio vê uma lista só do que ficou para ele. Os prazos abaixo são [P]; os sinais são [F] quando têm arquivo e linha.

| Jeito de travar | Sinal | O core faz sozinho | Desiste quando |
|---|---|---|---|
| **Permissão pendente** | `pending_at` e `opened_at` (`permission/service.rs:229`) | aplica as regras do passe; sem regra, espera 2 min e nega dizendo "siga por outro caminho" | 3 negativas da mesma ação: impedida |
| **Pergunta sem resposta** | `Activity::Asking`; opções em `permission/model.rs:194` | uma chamada do Duo responde pelo aceite e pela memória; sem resposta em 5 min, manda "escolha o que dá para desfazer e registre" | 3ª pergunta sobre o mesmo ponto, ou algo sem volta |
| **CLI da bancada pendurado** | `Working` e transcript parado; saída na tela não prova nada, pode ser só o relógio da TUI | 15 min sem avanço e sem processo filho: Esc; depois, reinicia mantendo a conversa. Com filho vivo (build), espera 60 min | 2 reinícios: impedida |
| **Agente morto** | `Activity::Dead` (`dispatch/target.rs:669`) | reinicia e manda continuar | 2 vezes |
| **Chamada do Duo pendurada** | relógio do core | mata a árvore no teto da raia e refaz uma vez | 2ª falha: adia 10 min; na 3ª, impedida |
| **Limite de uso** | `Retrying` ou `Failed`; hora da volta no `rate_limit_event` | segura **o motor inteiro** até a hora informada; sem hora, tenta de hora em hora. Troca de motor só se o Julio autorizou | não desiste: retoma quando voltar |
| **Erro passageiro de API** | `failure.rs:46-52` | as 3 tentativas de hoje, depois uma por hora | 6 h: impedida |
| **Login ou cobrança** | `Failed`, tipo sem volta (`failure.rs:50`) | pausa o que usa aquela conta e avisa | na hora: só o Julio resolve |
| **Disse que terminou e não terminou** | parou sem entrega válida (seção 9) | pede a entrega uma vez, com o que faltou | 2ª vez: conta como volta de correção |
| **Dependência circular entre tarefas** | o core confere o grafo ao criar e ao mudar o plano | recusa o plano e devolve o ciclo ao modelo | 2 planos ruins: pergunta ao Julio |
| **Agentes esperando um ao outro** | ciclo em `Activity::Awaiting(nomes)` | após 5 min, avisa o maestro para decidir | 2º ciclo: reinicia a tarefa |
| **Laço infinito** | tetos da tarefa: 30 acordadas, 6 h, gasto; e mesmo commit com a mesma falha 2 vezes | para, resume o que tentou e troca a abordagem uma vez. Entre maestro e time não há limite de mensagens hoje (`maestro/links.rs:12-13`) | estourou o teto: impedida |
| **Contexto cheio na bancada** | `context_tokens_at` (`agent/claude/transcript.rs:966`) | o CLI compacta; se encher de novo sem avanço, conversa nova com aceite, trilha e estado do git | 2 conversas novas |
| **Máquina dormindo** | salto maior que 60 s entre tiques; o cronômetro já descarta isso (`workbench/clock.rs:90-93`) | desconta o sono dos prazos, reconfere tudo e só então cobra | nunca |
| **App reiniciado** | ficha "trabalhando" sem agente de pé | reabre as bancadas do Duo, retoma e reenvia só o que não consta no transcript | 2 falhas ao subir |
| **Git ou worktree** | erro da rota ou do `git`; conflito no merge | branch ocupada: usa a próxima livre (`worktree/service.rs:70`). Conflito: vira tarefa da bancada. Git parado: mata em 2 min | 2 tentativas |
| **Fila cheia** | vagas ocupadas; 1.024 mensagens no ator (`runtime/mod.rs:54`) | a tarefa espera **em disco**, por ordem de chegada entre Duos | sem limite: mostra o motivo e a posição |

**Armadilhas do código atual** [F]:
- Responder à bancada tem de usar o caminho **ao vivo**. O `dispatch_queued` espera a própria pergunta que deveria responder.
- A negativa de hoje diz sempre "Negado pelo usuário" (`permission/model.rs:298`). Precisa aceitar um motivo, senão o agente não sabe o que fazer.
- `git` roda sem prazo (`worktree/git.rs:77-81`), e as 3 tentativas no limite de uso somam 42 min (`failure.rs:61`), quando a janela do plano é de horas.

**O que não dá para garantir:**
- **Avanço com o computador desligado ou dormindo.** Pedir ao sistema para não dormir ajuda na tomada, não com a tampa fechada.
- **Avanço com o plano esgotado ou o login vencido.** Vaga reservada não cria cota: os Duos e o Julio dividem o mesmo limite.
- **Fechar o Egeon e continuar.** Hoje o core morre com a janela (decisão 21). Sem mudar isso, "sozinho" é "com o app aberto".
- **Fazer uma ação externa uma vez só.** Se cair entre o `git push` e o registro, o core confere antes de repetir, mas nem toda ação dá para conferir.
- **Distinguir lento de preso.** 15 min é palpite: vai matar algum trabalho bom e esperar demais por algum ruim.
- **Um defeito do próprio core.** O ator é um só. Se ele parar, para tudo; falta um vigia de fora.
- **Que o aceito esteja certo.** A evidência reduz o erro, não o elimina.

## 5. O passe: a autonomia que o core segura

Cada Duo tem um **passe**, que só o Julio edita. O modelo não o altera, e todo pedido é conferido no core. [P]

| Limite | Padrão |
|---|---|
| Projetos | os dele; cada projeto tem um Duo só |
| Bancadas trabalhando ao mesmo tempo | 2 por Duo, 4 no total |
| Bancadas novas por dia | 6 |
| Agentes por bancada | 4 |
| Fatia da janela de uso | para de começar tarefa quando ela passa de 70% |
| CLIs e modelos | lista escolhida |

- **Livre:** criar bancada em worktree nova, acionar o maestro, responder, corrigir, abrir revisão, reiniciar agente, anotar fato.
- **Precisa de sim:** merge na branch principal, push nela, release, deploy, migração em banco real, apagar worktree com trabalho não salvo, falar com pessoas, projeto novo, mudar o passe.

O sim vale para **aquela ação com aqueles dados** e não segura a fila: a tarefa fica impedida e o resto anda.

**Como o core segura de fato:**
- **O Duo:** sem terminal e sem arquivos, só com as nossas ferramentas. Os processos dele ganham origem própria, `Duo(id, raia)`, pelo pid registrado ao lançar.
- **As bancadas:** aqui a cerca é mais fraca. O agente tem shell e as credenciais do Julio. O core sobe essas bancadas com regras de negação para push, deploy e afins, mas um script pode contornar. **A barreira real é fora:** branch protegida no GitHub e token sem permissão de deploy.
- **Buraco a fechar antes:** pela leitura de `peer.rs:12-14`, um processo que se solta do terminal vira "o Julio" para o socket [F no código, não testei]. As rotas do Duo e as de aprovar devem exigir a conexão da UI, não a ausência de origem.

**Texto de estranhos.** O core marca a chamada que leu issue, e-mail ou web. Dali em diante, **aquela chamada** perde o "livre": só responde e propõe. A marca segue na tarefa que nascer dela. Para uma rotina de issues andar sozinha, o Julio aprova antes uma **receita**: projeto, pedido fixo, texto da issue entrando como citação e bancada sem push. Isso reduz o risco, não zera.

## 6. As rotinas

**O relógio decide a hora; o executor usa a vaga dele.** São peças separadas, e nenhuma passa pela fila de trabalho. [P]

- **Vaga reservada:** 1 por Duo. Rotina que precisa de bancada **cria um trabalho e termina**; não espera por ele.
- **Sobreposição:** se a anterior ainda roda, a nova é pulada e registrada. Nunca duas da mesma.
- **Hora perdida:** ao voltar, roda **uma vez** se ainda estiver na validade (padrão: mesmo dia). Dez horas perdidas não viram dez execuções.
- **Falha:** nova tentativa em 5 min. Três seguidas pausam **aquela** rotina e avisam.
- **Vários Duos às 9:00:** o core espalha em até 3 min.
- **Plano no limite:** a sem modelo roda; a com modelo é adiada dentro da validade.
- **Gravar antes de rodar:** a próxima hora vai ao disco antes do disparo. Cair no meio não repete.
- **Hora local:** rotina guarda "9:00", não um instante. Horário de verão e viagem não a deslocam.

**Não usar o agendador do Claude Code** [F]: o da sessão só dispara com ela aberta e ociosa e [não recupera as horas perdidas](https://code.claude.com/docs/en/scheduled-tasks.md). As [da nuvem](https://code.claude.com/docs/en/routines.md) têm intervalo mínimo de 1 h e rodam fora da máquina. E amarraria a um motor só.

## 7. A posse da bancada

Campo novo e opcional em `WorkbenchConfig` (`features/workbench/model.rs:279`) [P]:

```json
"duo": { "id": "loja", "trabalho": "t-3f9a", "desde": "…", "estado": "tocando" }
```

`estado`: `tocando`, `com_voce` ou `devolvida`. **A verdade é a ficha do trabalho;** o campo é o espelho que a UI lê. Uma versão antiga do app que regrave o arquivo perderia o campo, e o core o refaz.

| Quem | Pode escrever na bancada do Duo |
|---|---|
| o Duo dono | sim, pela raia daquele trabalho |
| o Julio | sempre |
| os agentes dela | entre si, pelas ligações |
| outro Duo | não: o core recusa |

**Quando o Julio digita ali:**

1. **Mensagem comum:** a bancada recebe na hora e a posse não muda. O core avisa o Duo do que ele disse, que passa a valer como instrução. O Duo segura os próprios recados até o turno fechar.
2. **Interrompeu (Esc) ou clicou em Assumir:** vai para `com_voce`. O Duo para de escrever, libera a vaga e segue com o resto.
3. **Devolver:** um botão. O Duo relê o estado do git e a trilha e continua dali.

O sinal do teclado existe: `dispatch_user_typed` (`runtime/actor/dispatch_commands.rs:524`), por onde a injeção não passa [F]. O envio pelo chat precisa do mesmo aviso.

**Fim do trabalho:** a posse vira `devolvida`, com o nome do Duo guardado como histórico. A bancada fica. A worktree só é oferecida para apagar se estiver limpa e com o merge feito.

**O maestro** hoje só o Julio liga, e o plano recusa o campo (`maestro/plan.rs:359`) [F]. A bancada criada pelo Duo precisa nascer com ele ligado pelo core.

## 8. O que o CLI permite

### Claude Code (2.1.358)

| Preciso de | Como | Conferido |
|---|---|---|
| rodar sem terminal, com eventos | [`-p --output-format stream-json --verbose`](https://code.claude.com/docs/en/headless.md) | doc e teste |
| só as minhas ferramentas | [`--tools "" --strict-mcp-config --setting-sources ""`](https://code.claude.com/docs/en/cli-reference.md) | teste: apareceram só as três minhas |
| ação não liberada não prender | `--permission-prompts none` | teste: negou, contou e seguiu |
| resposta em formato fixo | `--json-schema` | teste |
| teto de voltas e de gasto | `--max-turns`, `--max-budget-usd` | teste: saída 1, com o motivo no `subtype` |
| ferramenta pendurada | [`MCP_TOOL_TIMEOUT`](https://code.claude.com/docs/en/env-vars.md): o padrão é ~28 h, mais 30 min de silêncio | teste: cortou em 5 s |
| saber o limite do plano | `rate_limit_event`: uso das janelas de 5 h e 7 dias e a hora da volta | teste; **não achei na documentação** |
| fim do turno e falha na bancada | [ganchos `Stop` e `StopFailure`](https://code.claude.com/docs/en/hooks.md) | já usados no core |

**O que muda o desenho:**
- **Não achei teto de tempo total** na documentação. Com limite de 25 s por ferramenta, a chamada durou 54 s, porque o modelo tentou de novo. O relógio tem de ser do core.
- **Não ligar** `CLAUDE_CODE_RETRY_WATCHDOG`: ele espera o limite de uso [sem prazo](https://code.claude.com/docs/en/env-vars.md), com o processo preso.
- **Não usar `--bare`:** ele [ignora o login do plano](https://code.claude.com/docs/en/headless.md). A documentação diz que será o padrão do `-p`; fixar as opções e testar a cada versão.
- **Gasto:** o `-p` [consome o limite do plano](https://support.claude.com/en/articles/15036540).
- **Distribuir o Egeon:** a Anthropic [não permite](https://code.claude.com/docs/en/legal-and-compliance.md) que terceiros ofereçam login do Claude.ai nem encaminhem pedidos pelo plano dos usuários. Permite que a pessoa entre no Claude Code original com a conta dela. De que lado o Duo fica, em público, precisa ser confirmado com eles.

### Outros motores (só documentação, nada testado)

- **[Codex](https://learn.chatgpt.com/docs/non-interactive-mode):** formato fixo, sim; mas o modo [somente leitura ainda lê arquivos](https://learn.chatgpt.com/docs/agent-approvals-security), e o canal com aprovação externa é experimental.
- **[OpenCode](https://opencode.ai/docs/permissions/):** parte de tudo liberado; dá para negar tudo e liberar as nossas. Não achei formato fixo.
- **[Antigravity](https://antigravity.google/docs/cli/headless/):** tem formato fixo e teto de tempo, mas sai com 0 mesmo com ação negada.

Por isso o core só conta com **mandar texto, receber texto e matar o processo**. Tetos, prazos, memória e formato são conferidos nele. Motor que não fique sem arquivos e sem terminal não serve para o Duo; para as bancadas, qualquer um serve.

## 9. Revisar sem ler código

**Antes de começar**, o Duo escreve de 3 a 7 critérios de aceite, cada um com a prova esperada. Sem critério, o core não aciona a bancada. [P]

**A entrega** é um comando novo do maestro, `egeon entrega`: para cada critério, estado e prova; mais o que falta e os riscos. É o que separa "terminei" de "parei".

**O pacote que o core junta**, preso ao commit; se o commit mudar, ele caduca:

| Evidência | Quem produz | Confiança |
|---|---|---|
| commit, branch, pasta limpa, arquivos e linhas alteradas | core, pelo git | alta |
| build, lint e testes: comando, saída, últimas 40 linhas | **core**, com os comandos que o Julio registrou no projeto | alta para "passou"; não diz se o teste é bom |
| testes apagados ou desligados | core, pelos nomes no diff | média |
| prints | bancada | média: é imagem escolhida por ela |
| critérios e trilha | bancada | é a palavra dela |

O Duo recebe nomes de arquivo e números, nunca o conteúdo.

**Quem revisa**, por regra do core:

| Entrega | Revisão |
|---|---|
| só texto, ou até 50 linhas com testes passando | o Duo, pelo pacote |
| código comum | **revisor dentro da bancada**: conversa nova, sem ser o autor, só aponta |
| login, pagamento, dados, migração, permissões, mais de 500 linhas ou junção de várias bancadas | **bancada de revisão**: worktree própria no mesmo commit, de preferência outra marca de modelo |

O revisor devolve um veredito em formato fixo: cada critério, problemas e gravidade. O Duo julga o veredito, não o código.

**Voltas:** 2 correções com o mesmo agente, depois 1 com outro agente e conversa nova. Se ainda falhar, impedida, com o que foi tentado. Falha **idêntica** duas vezes pula direto para o outro agente.

**Aceita não é publicada.** O merge continua pedindo o sim do Julio.

## Ordem para construir

1. **Fundação:** origem `Duo`, buraco do socket, ficha em disco, prazos, posse. Sem modelo.
2. **Vigia das bancadas:** permissão, pergunta, agente preso, limite, reinício. Já melhora o Egeon de hoje.
3. **Raias de conversa e trabalho**, com memória, uma bancada por vez.
4. **Entrega, pacote e revisão.** Só depois disso, várias bancadas em paralelo.
5. **Rotinas**, e então o segundo e o terceiro Duo.

**Prova de cada etapa:** um motor falso que pendura, mente, erra e cai em cada ponto, com relógio simulado. O core já recebe a hora como parâmetro.

## O que o Julio precisa decidir

1. **O core continua com a janela fechada?** Recomendo sim, como opção. Sem isso, trabalho longo e rotina dependem do app aberto.
2. **Merge na principal sempre pede sim?** Recomendo sim no começo.
3. **Permissão sem regra é negada depois de 2 min?** Recomendo sim nas bancadas do Duo. Nas outras, nada muda.
4. **Quanto do plano o Duo pode usar?** Recomendo parar de começar tarefas aos 70% da janela, para sobrar para você.

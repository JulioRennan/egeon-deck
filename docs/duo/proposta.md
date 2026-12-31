# Duo: proposta revisada

**Estado (2026-12-31):** o MVP é a decisão 147; as melhorias depois dele, as decisões 153 a 162. O que ficou para depois
está em [O que há hoje](#o-que-há-hoje). O texto descreve o Duo inteiro. Vence
`04-duo.md` e `07-duo-rascunhos.md` onde houver conflito.

**Telas:** [Duo: proposta nova](https://claude.ai/artifact/GPmAcmx7DLFTC6HTCfv5K1). Os dados são inventados.
**Base:** [`motor.md`](motor.md) (código e testes) e [`pesquisa-ux.md`](pesquisa-ux.md).

## A ideia

O Duo é um **maestro de maestros**. Você pede, ele divide em tarefas, abre bancadas, aciona
o maestro de cada uma e revisa a entrega. Ele não vê nem toca o código.

```mermaid
flowchart LR
  voce["Você"] --> duo["Duo"] --> tarefa["Tarefa"] --> etapa["Etapa"] --> bancada["Bancada<br/>maestro e time"]
  bancada -->|entrega com provas| duo
```

## O que muda da proposta anterior

| Antes | Agora |
|---|---|
| levava recados, cada um com o seu sim | toca tarefas sozinho, dentro de limites que o app segura |
| o modelo dormia até você falar | acorda quando uma bancada entrega, pergunta ou passa do prazo |
| bancada do Duo era igual às outras | mostra quem está tocando, e você pode assumir |
| "terminou" encerrava | só encerra depois da revisão |

## Você só conversa com o Duo

Pedido do Julio (2026-12-29): passar o dia falando só com o Duo, em linguagem simples, e ter
um Duo mais autônomo e outro mais normal.

O Duo **traduz nos dois sentidos**. O seu pedido vira um recado completo para o maestro, com
objetivo e critérios de pronto. O que a bancada faz volta como status em português simples.
"Hoje são estas 3 tarefas, uma bancada para cada" já é o sim: ele monta e começa. O recado
que saiu fica a um clique, para você conferir a tradução. Pedido ambíguo, ele pergunta antes.

**Sem modo para escolher.** A autonomia se combina na conversa:

- **O padrão:** ele faz o que você pediu, pergunta quando a escolha é sua e só aquela etapa espera.
- **"Essa pode tocar sozinho":** vale para aquela tarefa. O que dá para desfazer, ele decide e
  registra.
- **"Na Loja, pode sempre seguir para a próxima":** vai para a Memória daquele Duo.

O que ele guarda aparece na hora, "Guardei na memória: …", com Desfazer, e fica na Memória, onde
você apaga. Quem guarda e confere é o app, não a lembrança do modelo. Só a sua fala entra ali:
texto de issue, e-mail ou bancada, nunca. Os limites da tabela "Precisa do seu sim"
não mudam por conversa.

As regras de prazo abaixo que decidem no seu lugar valem só onde você soltou.

## Maestro do Egeon

Pedido do Julio (2026-12-31): quem dá um workspace ao Duo dá tudo o que há nele. Ele vê todas as bancadas dos projetos
dele, as suas e as dele, e age em qualquer uma.

| Ele faz sozinho, quando você pede | Só com o seu clique |
|---|---|
| dizer o que está rolando em cada bancada, olhando de perto antes de responder | pôr trabalho na principal |
| mandar um recado a qualquer agente e contar o que voltou | apagar uma bancada |
| responder, por você, um pedido de permissão ou uma pergunta | release e deploy |
| parar, reiniciar, criar ou mudar agentes; dar nome e tirar das abertas | |

A exceção é a bancada que nasceu com uma tarefa: quando a tarefa entra na principal, ele a apaga, com a pasta e a branch
daqui. Se sobrou nela algo que não está na principal, ela fica e ele diz o quê. O registro da tarefa fica no histórico, no
dia em que fechou, até você o tirar.

**Ver o resultado.** Quando a tarefa mexe em algo que se vê, a entrega traz o que abrir. Você clica, ou diz "me mostra", e
a página abre ao lado da conversa; se o site parou, a bancada o sobe antes. Junto vêm até 5 pontos para conferir, se
quiser: o seu sim não espera por eles.

Nas suas bancadas ele só mexe quando você manda. O que ele lê é a conversa dos agentes, a trilha e o git; código, não.

**Deixar uma bancada com ele.** Vale para uma que já existe, pela conversa ou pelo menu dela. Nada nela para nem
recomeça: se está trabalhando, ele conta no que deu quando ela acabar. Sem pedido, ela fica **em espera**, com ele, sem
gastar nada; o próximo pedido começa ali, com quem já conhece o assunto. Também dá para pedir uma nova que já nasça em
espera.

**Fechar é com você.** "Está bom", "pode fechar": ele fecha, mesmo que a lista tenha item sem conferir, que fica escrito
como aceito por você. Se o trabalho já está na principal, a tarefa encerra na hora; se falta entrar, aparece o botão do
seu sim.

## Quem está tocando a bancada

Toda bancada é tocada por **você** ou por **um Duo**. Nunca pelos dois.

- **O rosto do Duo no canto da bancada**, em toda lista. A cor continua sendo da bancada, e o
  ponto continua sendo o estado. Os Duos têm rostos só deles, 24 em dois
  grupos, que não aparecem na escolha de avatar dos componentes (decisão 140). **Criaturas**
  (`rostos-duo/`): dragão, hidra, unicórnio, kitsune, grifo, kraken, fênix, pégaso, cérbero, minotauro,
  coruja lunar, esfinge, yeti, gárgula, cocatriz e jackalope, com roupa e um objeto na mão.
  **Bichinhos**, que eram dos componentes: caranguejo, slime, água-viva, nuvem maga, besouro, cogumelo,
  fantasminha e dragãozinho.
- **Uma faixa no topo da bancada:** "Egeon está tocando", a tarefa e o botão **Assumir**.
- **A fala do Duo tem o rosto e o nome dele.** Nunca parece uma mensagem sua.
- **O menu lateral é uma lista só**, no lugar do trilho mais a gaveta (desenho aprovado em 2026-12-30),
  na hierarquia do app do Claude. Em cima, com ícone e nome: Procurar, Skills, Componentes e Templates
  (em contorno liso, com tema medieval; só o dragão dos Duos e o ovo de criar um são coloridos, em
  `packages/egeon_ds/assets/menu/`). No meio,
  três seções que abrem e fecham e rolam juntas. Embaixo, fixo: Contas e configurações.
- **Duos:** cada um com as bancadas que toca, com o projeto embaixo do nome; a que
  espera você vem primeiro e as da fila viram um número que abre com um clique. Fechada, a seção mostra quantas coisas esperam você.
  Só vem aberto o Duo em que você está; os outros mostram o rosto, o nome e o número.
- **Suas bancadas:** as 3 últimas em que você mexeu, no card do app de hoje (iniciais, nome na cor dela, projeto), sem o
  preço e com o sinal de estado no lugar dele; depois, "Ver todas". Repetem as de Workspaces de
  propósito: é o atalho para voltar aonde você estava.
- **Workspaces:** todos, com a foto (ou a inicial), e dentro deles todos os projetos, mesmo os sem bancada. O projeto
  guarda todas as bancadas dele, as suas e as dos Duos (estas com o rosto do Duo). A ordem é fixa, nunca pela
  atividade; projeto fechado mostra a contagem e um ponto quando algo ali espera você.
- **Respiro:** linhas altas, espaço largo entre as seções e um sinal por linha. As iniciais coloridas só
  aparecem em "Suas bancadas" e no menu recolhido.
- **Os filtros** ficam ao lado do Procurar e valem para as três seções; a janela é a do app de hoje, sem mudança.
  Agrupar por "Última atividade" fecha Workspaces e mostra todas as suas bancadas.
- **Assumir não muda a bancada de lugar:** ela segue embaixo do Duo, marcada "com você".
- **Recolhido**, o menu guarda a mesma ordem: os Duos com as bancadas deles, as suas bancadas e as fotos
  dos workspaces, que abrem o menu. Sem nenhum "+": criar é só no menu aberto.
- **Sem nenhum Duo**, o lugar dele mostra um ovo de dragão rachando: clicar cria o
  primeiro. Quando ele nasce, o rosto dele ocupa esse lugar.

Falar com o maestro, ou interromper com Esc, não tira a bancada do Duo: ele lê e leva em
conta. Só o botão **Assumir** tira. Aí ele para de escrever ali e segue com o resto.
**Devolver** faz ele ler o que mudou e continuar. Terminou à mão?
**Terminei, pode conferir** manda direto para a revisão. Assumiu e esqueceu? Ele lembra uma
vez por dia.

## A tela do Duo

Usa o que você já conhece da bancada, um nível acima:

- **Uma tela só:** a conversa à esquerda; Tarefas, Rotinas, Memória e Diário à direita.
- **O pedido mora na tarefa** (Julio, 2026-12-29): a pergunta ou o merge aparece dentro do cartão
  da tarefa, com os botões. As tarefas que esperam você vêm primeiro, e a aba Tarefas mostra em
  laranja quantos pedidos há, mesmo com outra aba aberta. O cartão não muda de lugar ao ser
  respondido. Na conversa, o Duo só avisa; responder escrevendo também vale.
- **Voz** (pedido do Julio, 2026-12-31): o campo tem o microfone para ditar e, vazio, o botão azul
  para conversar falando, com as mesmas peças do chat com os agentes: a esfera, interromper, mudo,
  encerrar e a escolha de voz.
- **Ele chama você onde você estiver:** com a conversa fora da vista, cada fala do Duo vira uma
  notificação, que diz se ele precisa de você e, no clique, abre a conversa (decisão 151).
- **Seus Duos:** em cima, uma lista só com tudo o que espera você nos três: perguntas, merges,
  etapas impedidas e sugestões de rotina. Embaixo, os Duos lado a lado, com o que cada um decidiu sozinho e a
  próxima rotina. O número no rosto soma tudo o que espera você: perguntas e merges.

**A bolha da bancada.** Sempre que o Duo fala de uma bancada, ela vem na conversa: os rostos do
time, a última fala, as provas, o estado e o botão de abrir. Ela é viva: atualiza no lugar, sem mandar outra mensagem. Só a mais recente
de cada bancada fica viva; as antigas viram uma linha com o que valia na hora. Quem monta a
bolha é o app, com o estado real. O modelo só diz qual bancada mostrar.

**Sem botão Pausar** (Julio, 2026-12-29). Para segurar o Duo, você fala: "para tudo" ou "para a
do Linux". Quem executa é o app, na hora, sem esperar o modelo responder.

## Quanto falta em cada tarefa

Pedido do Julio (2026-12-30): toda tarefa mostra em que ponto está.

**Toda tarefa é uma lista**, com os critérios de pronto de todas as etapas, em português simples. O Duo não
lê código, então ela é escrita a dois:

1. **O Duo escreve os resultados**, só com o seu pedido e a memória: "conversa antiga abre sem perder turno".
2. **O maestro lê o código e completa**, antes de alterar qualquer coisa: o que falta para chegar lá, os
   riscos e como provar cada item. "Migrar as conversas antigas" nasce aqui.
3. **O Duo confere com o pedido:** tudo o que você pediu está lá, nada sobra, e cada item tem uma prova que
   dá para ver sem ler código. Item técnico demais volta para virar resultado. Aí o trabalho começa.

Até lá o cartão diz "Montando a lista", sem número. O maestro pode propor item novo no meio do caminho, mas
não tira nem reescreve um item do Duo sem ele aceitar. Se a mudança altera o que você pediu, ele pergunta a você.

O andamento é a conta dela: **"4 de 8"**, uma barra
com um traço por item e o que acontece agora ("A revisora está lendo"). Sem porcentagem e sem previsão de hora, que seriam chute.

- **Só conta o que foi conferido, ou o que você aceitou.** O maestro avisa que fez; o item segue azul, "Feito, falta o Egeon
  conferir". Fica verde quando a prova existe: teste rodado pelo app, print, leitura da revisora.
- **Quem guarda e conta é o app.** O maestro marca pelo comando `egeon`; o Duo aceita ou devolve. O
  modelo nunca escreve o número.
- **A lista pode crescer, e isso aparece.** Item novo entra com o motivo ("entrou na revisão"). Item
  que saiu fica riscado, também com o motivo. A conta nunca muda calada.
- **Um lugar só.** O cartão da tarefa, a bolha da bancada e a resposta na conversa leem a mesma lista.
  Ela substitui o antigo "Ver a revisão": a prova de cada item está nela.
- **O item de agora se vê sem abrir a lista.** Quem diz é a bancada, ao começar; mais de um, aparecem todos. Se ela não
  disse, o cartão diz só "Trabalhando".
- **Parado não parece andando.** Com a bancada parada, nenhum item aparece em andamento, e o cartão diz se ela espera o
  Duo, uma resposta, ou se só parou. Sem sinal da bancada, vale a regra de prazo de "Por que ele não trava".

**Como os outros fazem** (conferido em 2026-12-30):

| Quem | Lista interna? | O que mostra |
|---|---|---|
| Hermes, na sessão ([código](https://github.com/NousResearch/hermes-agent/blob/main/tools/todo_tool.py)) | sim, `todo_list`: pendente, fazendo, feito, cancelado, com subitens. Pede um item por vez e "feito" só depois de verificado. Os abertos voltam ao contexto depois de um resumo | painel com a lista e "(2/4)" |
| Hermes, no quadro ([doc](https://hermes-agent.nousresearch.com/docs/user-guide/features/kanban)) | cartões com filhos | "N/M" filhos prontos; sinal de vida com recado, como "4 de 8 arquivos" |
| Claude Code ([doc](https://code.claude.com/docs/en/agent-sdk/todo-tracking)) | só nos modelos até Opus 4.7, Sonnet 4.6 e Haiku 4.5; nos novos vem desligada | pendente, fazendo, feito |
| Codex ([código](https://github.com/openai/codex/blob/main/codex-rs/protocol/src/plan_tool.rs)) | `update_plan`: passos com três estados | o plano |
| Manus ([texto](https://manus.im/blog/Context-Engineering-for-AI-Agents-Lessons-from-Building-Manus)) | um `todo.md`, reescrito a cada passo para não perder o objetivo | itens marcados |

Por isso a lista é do Egeon, e não a de cada CLI: nos modelos novos do Claude ela nem existe por padrão, e em
todos quem marca "feito" é o próprio agente.

## O que o Duo responde na conversa

Texto simples e cartões. O Duo escolhe qual mostrar; o app preenche com o estado real.

| Cartão | Quando aparece | O que traz |
|---|---|---|
| **Como está** | "como estão as coisas?" | uma linha por tarefa: agora, barra e "4 de 8" |
| **Tarefa** | "falta muito no histórico?" | a lista, com a prova de cada item |
| **Bancada** | ele fala de uma bancada | time, última fala, provas e "4 de 5" |
| **Entrega** | uma tarefa ficou pronta | o que mudou para você, a conta fechada e o que ainda depende de você |
| **Rotina** | criou ou mudou uma rotina | quando roda e a próxima vez |
| **Bancadas** | "o que está rolando no workspace?" | as bancadas de que ele fala, com quem cuida e o que fazem agora |
| **Recado** | ele falou com um agente | para quem foi, o que ele mandou e o que voltou |
| **Remover** | você pediu para apagar uma bancada | o botão: quem apaga é você |

Você também manda **fotos**, na conversa: ele vê, e escolhe quais a bancada precisa receber. Pergunta e merge continuam na tarefa; a conversa só avisa. Os cartões são vivos: atualizam no lugar.

## Criar um Duo

Sem nenhum Duo, "Criar um Duo", no alto do menu lateral, abre um convite. Os próximos nascem pela mesma janela. São
três passos curtos, e o resto já vem preenchido:

1. **Quem é ele:** nome, rosto e jeito de falar, com uma fala de exemplo.
2. **Do que ele cuida:** a árvore workspace > projeto, com busca. Só isso: o resto fica na configuração.
3. **Que agente ele usa:** a mesma escolha da tela de componente: cartões de CLI com o logo,
   modelo, esforço e conta. Os CLIs que ainda não passaram no teste aparecem apagados. A janela diz o que já vem ligado antes de criar.

**Ele só nasce se responder** a uma pergunta de teste naquela conta. Cancelar não deixa nada pela
metade. Depois a conversa abre com ele se apresentando, um cartão de rotinas para ligar ou pular,
e a pergunta "Por onde a gente começa?". A primeira bancada sai dali.

## A configuração do Duo

Abre pelo botão de ajustes no topo do Duo. As mudanças valem na hora.

**Um lugar só** (Julio, 2026-12-29): o que você escolhe na criação ou diz na conversa aparece
aqui, e o que muda aqui vale na conversa. "Fala mais acolhedor" troca o tom na tela. O que não
tem campo próprio vai para a Memória. Uma por Duo:

- **Nome, rosto e tom.** O tom vale só com você; o recado para o maestro não muda.
- **Agente:** igual à tela de componente (CLI, modelo, esforço e conta), mais o modelo das
  rotinas e o dos maestros que ele abrir.
- **Conta:** o Claude Code já pode ter mais de uma nesta máquina. Um Duo em outra conta gasta
  o plano dela, não o seu.
- **Escopo** (pedido do Julio, 2026-12-29): de quais projetos ele cuida, na mesma árvore
  **workspace > projeto** de Nova bancada. Marcar o workspace inclui os projetos novos dele, menos
  os que já são de outro Duo; dá para marcar só alguns.
  **Projeto é cerca do app:** o Duo não vê nem abre bancada em outro. O resto ("não mexe no
  site") se diz na conversa e vai para a Memória, sem campo na tela. Rotina e tarefa que ele mesmo
  sugere seguem o mesmo escopo.
- **Bancadas trabalhando ao mesmo tempo:** 3 por padrão, de 1 a sem limite. Crie quantas quiser: as que passam do
  limite esperam a vez. Teto de gasto e de bancadas novas por dia ficam para
  depois, e começam em "Sem limite".
- **Memória:** o que você disse na conversa e ele segue, a mesma lista da aba. Cada linha se apaga ali.
  O que ele sempre pergunta antes aparece embaixo, e não se desliga.
- **Apagar** diz o que some antes de confirmar. As bancadas ficam com você.

Rotinas não moram aqui: têm a aba delas.

## Criar uma rotina

De dois jeitos, com o mesmo resultado: pedindo na conversa ("todo dia às 8, vê se chegou issue
nova"), e ele devolve o cartão preenchido para você criar; ou em **Rotinas → Nova rotina**.

São cinco perguntas: o que ela faz, quando, o que pode olhar, o que faz se achar algo (só avisa,
sugere uma tarefa ou abre a tarefa) e o que faz sem novidade (o padrão é ficar quieta). A tela
resume tudo numa frase antes de criar. **Testar agora** roda uma vez e mostra o resultado, sem
abrir tarefa nem avisar ninguém. Rotina só lê; rotina que leu texto de estranhos só sugere,
mesmo marcada para abrir tarefa.

## Webhooks (em estudo)

O Julio ainda está pensando nesta parte. O desenho abaixo segue o que ele pediu em 2026-12-29.

**A ideia:** o Egeon recebe os avisos de outros serviços e os guarda. O webhook só diz **de onde
é** e **quem tem acesso**. O que fazer com o aviso fica no Duo ou no maestro.

- **Onde fica:** uma seção **Webhooks** nas Configurações do Egeon, ao lado de Acesso remoto,
  agrupada por workspace, com os últimos avisos embaixo.
- **Nome obrigatório.** Pode haver vários do mesmo serviço: "GitHub Loja", "GitHub Blog".
- **Workspace e projeto.** Todo webhook é de um workspace. Vale para ele inteiro ou para um
  projeto só.
- **Quem tem acesso:** liga e desliga por Duo, e uma chave para os maestros das bancadas daquele
  workspace ou projeto. Sem ninguém, o aviso fica só guardado e não gasta modelo.
- **No Duo:** a configuração mostra os webhooks que ele pode usar e adiciona ali mesmo, um que já existe
  ou um novo (pedido do Julio, 2026-12-31). Tirar dali só corta o acesso; apagar é nas Configurações. A rotina ganha "Por webhook"
  em Quando, só com esses. É ali que se escolhe o aviso e o que fazer.
- **Webhook genérico não diz antes o que manda.** O GitHub tem uma lista conhecida de avisos. No
  genérico, o Egeon mostra os campos do primeiro que chegar, e na rotina cada campo pode virar
  filtro ("resultado ≠ ok"). O filtro é conta do app, sem gastar modelo.

**O que falta no relay:** uma entrada HTTP (hoje só há WebSocket, para computador e celular) e
uma fila curta, porque ele não guarda nada e um aviso com o computador desligado se perderia.

**Cuidados:** o segredo de cada webhook é conferido no computador, não no relay. O relay consegue
ler o aviso ao recebê-lo, ao contrário da conversa com o celular; dá para cifrar antes de pôr na
fila. O texto do aviso é de estranhos: entra como informação, nunca como ordem. Avisos repetidos
viram um só.

**A decidir:** por quanto tempo guardar; se um aviso pode abrir uma bancada nova; com várias
bancadas abertas no mesmo projeto, qual maestro recebe.

## Por que ele não trava

**Quem espera é o app, nunca o Duo.** Entre uma decisão e outra não há processo do Duo vivo
para travar. Toda espera tem prazo e uma saída já definida.

- **Pergunta para só a etapa dela.** O cartão diz o que segue andando e o que acontece se
  você não responder.
- **Dá para desfazer? Ele decide no prazo e registra.** Não dá? A etapa fica parada, e o
  silêncio nunca vira um sim.
- **Agente preso, erro ou limite:** o app tenta de novo, reinicia ou adia, um número contado
  de vezes. Depois marca a etapa como impedida.
- **Etapa impedida não prende a tarefa.** O Duo refaz o plano uma vez para contornar. Se não
  der, você vê o que foi tentado, com botões: tentar de novo, mudar o pedido ou desistir.
- **Etapas se juntam sem você.** Cada tarefa tem uma branch própria. Etapa aprovada entra
  nela e a seguinte começa dali. O seu sim só é preciso no fim, para ir à principal.
- **Conversa, tarefas, revisão e rotinas andam separadas.** Nenhuma espera a outra. Pedidos que não dependem um do
  outro andam juntos, cada um na sua bancada e na sua branch. A que fica na fila diz por quê, e a que espera você
  libera o lugar.
- **As prontas entram uma por vez.** Cada uma com o seu sim. A que ficou para trás traz o que entrou e é conferida de
  novo antes de pedir outro.
- **Tarefa longa não tem hora para acabar.** O que conta é ficar sem avançar. Espera por você
  ou pelo limite do plano não entra nessa conta.

São dois prazos diferentes. A **bancada pergunta ao Duo** e tem resposta em 5 minutos. O
**Duo pergunta a você** num cartão, e só há prazo onde você soltou. A pergunta nunca fica
aberta no terminal, senão o agente para nela: ele recebe "siga com o que não depende disso".
Se tudo depender, o cartão diz que a etapa está parada.

Os 17 jeitos de travar, com sinal e saída, estão no [`motor.md`](motor.md#4-nunca-travar).

**O que não dá para garantir:** andar com o computador dormindo, com o plano esgotado ou com
o login vencido. E, enquanto o core fechar junto com a janela, "sozinho" quer dizer "com o
Egeon aberto".

## Uma memória por Duo

As sessões não guardam nada. Tudo mora em disco, numa pasta por Duo, e só o app escreve.
Cada chamada nasce com a memória, o diário recente e a ficha da tarefa. Assim a conversa sabe
o que a rotina achou, e a rotina sabe o que você pediu.

Não usa o `--resume` do Claude Code para isso: num teste com duas retomadas ao mesmo tempo da
mesma sessão, uma informação sumiu sem erro.

Ele anota fatos e decisões do trabalho sozinho. Preferência sua e texto de fora ainda pedem
o seu sim.

**O diário é um diário** (Julio, 2026-12-29). Uma página por dia, em aba própria, escrita pelo
Duo em primeira pessoa: o que você pediu, o que ele decidiu e por quê, o que deu errado e o que
fica para amanhã. A de hoje vai crescendo; a do dia anterior fica fechada. Dia parado tem uma
linha.

O **registro com hora** continua existindo por baixo, escrito pelo app, a um clique. É dele que
a página nasce, e é ele que as sessões leem para decidir. O diário é para você ler: se o texto
sair torto, nada no trabalho muda.

## Como ele revisa sem ler código

1. **Antes de começar**, fecha com o maestro a lista da tarefa, com 3 a 7 critérios de pronto por etapa. Sem
   ela, ninguém altera código.
2. **Na entrega**, o app roda os testes do projeto, com prazo, e lista os arquivos alterados.
   O maestro responde critério por critério. Projeto sem testes aparece como "sem teste
   automático", nunca como aprovado.
3. **Um agente que não escreveu** lê o código, em toda mudança, e dá o veredito. Em mudança arriscada (login,
   pagamento, dados), quem lê é outra bancada.
4. **O Duo compara com o pedido** e aceita ou devolve com o motivo. São até 3 voltas, a
   última com outro agente. Depois disso, a etapa fica impedida e você vê o que foi tentado.

## Os limites

| Faz sozinho | Precisa do seu sim |
|---|---|
| abrir bancada em worktree nova, juntar etapas na branch da tarefa | merge na principal (a do servidor, quando há um), release |
| acionar, responder e corrigir o maestro | deploy e migração em banco real |
| reiniciar agente preso | apagar trabalho não salvo |
| pedir revisão; comentar em issue e PR, a não ser que a Memória diga o contrário | |

**Sem limite de gasto** (decidido pelo Julio, 2026-12-29), nem de bancadas novas por dia. Trabalhando ao mesmo tempo são
3, e você muda na configuração (2026-12-31). O que continua valendo não é limite, é trava contra volta infinita: até 3 voltas na revisão e parar
quando não há avanço. O limite do próprio plano do Claude também continua existindo.

**A cerca do Duo é forte; a das bancadas, não.** Os agentes delas têm terminal e as suas
credenciais, e um script pode contornar uma regra. Para merge e deploy, a proteção de verdade
é a branch protegida no GitHub e um token sem permissão de deploy.

**Texto de estranhos** (issue, e-mail) tira a autonomia daquela chamada: ela só propõe.

## O motor de cada Duo

Você escolhe o motor, mas a primeira versão sairia **só com Claude Code**. O "não trava"
depende de saber quando o agente parou, perguntou ou bateu no limite, e isso só foi conferido
nele. Outro motor entra quando passar no mesmo teste.

## Ordem para construir

1. **Fundação, sem modelo:** posse da bancada, prazos, ficha em disco.
2. **Vigia das bancadas.** Já melhora o Egeon de hoje, mesmo sem Duo.
3. **Um Duo, uma bancada por vez**, com memória e a tela dele.
4. **Rotinas**, por hora marcada. Entram no MVP (Julio, 2026-12-30).
5. **Entrega e revisão.** Aqui o MVP fecha.
6. **Bancadas em paralelo**, as que já existem e o alcance no workspace inteiro (decisões 153 a 155).
7. **Vários Duos**, cada um com os seus projetos (decisão 159).
8. Depois: rotina por webhook.

## O que há hoje

Ok do Julio em 2026-12-30 (decisão 147 em `docs/migracao/3-proposta.html`): o Duo só trabalha com o Egeon aberto,
o merge na principal pede sempre o seu sim (design, plano, pesquisa e protótipo se concluem
sem ele, e o que fizeram fica guardado), e nas bancadas do Duo a permissão que nenhuma regra cobre é negada em
2 minutos.

**No app hoje:** criar o Duo em três passos (rosto, projetos, Claude Code), conversar, com fotos, várias tarefas ao mesmo
tempo, a lista conferida, a revisão, o merge com o seu sim, uma por vez, fechar pela conversa, Assumir e Devolver, deixar
com ele uma bancada que já existe, ver e agir em todas as dos projetos dele, a memória, as rotinas por hora marcada, que
olham bancadas e issues e PRs, a configuração e vários Duos, cada um com os seus projetos.

**Ainda não:** outros CLIs, webhooks, diário, teto de gasto, a rotina que olha os testes do projeto e a
revisão por outra bancada em login, pagamento e dados. O detalhe está em [`maquina.md`](maquina.md#detalhes-de-hoje).

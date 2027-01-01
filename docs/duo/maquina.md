# A máquina do Duo

As peças internas do Duo, o que cada uma faz e o comportamento combinado. É a referência para construir e para
mudar: **toda mudança no Duo passa pela seção [Ao mudar o Duo](#ao-mudar-o-duo)**.

**Estado (2026-12-31):** o MVP é a decisão 147. Várias bancadas, as que já existem, o alcance e o fechar pela conversa são
as decisões 153 a 155; ver o resultado e a bancada que sai sozinha, 157 e 158; vários Duos, a memória, falar com pessoas e a
configuração, 159 a 162. Todas com o ok do Julio.
Os números (prazos, tetos) são ponto de partida, não medida. O que está menor do que as regras pedem está em
[Detalhes de hoje](#detalhes-de-hoje).

| Peça | No código (`rust/crates/egeon-core/src/features/duo/`) |
|---|---|
| Ficha, Tarefas, Lista | `model.rs`, `step.rs`, `task.rs` |
| Despertador | `Task::tick` e `office/clock.rs`, chamado pelo app; `office/opening.rs` (a tarefa que espera a vez) e `office/setbacks.rs` (as novas tentativas) |
| Decisor, Portaria | `decider.rs` (o que vai ao modelo e o que ele pode pedir), `office/thinking.rs` e `office/calls.rs` (as chamadas), `office/deciding.rs` (confere) e `office/steps.rs` (executa) |
| Posse | `book.rs`, `office/holding.rs` e `office/scope.rs` (os projetos de cada um) |
| Vigia | `office/reports.rs`, `office/clock.rs` e `office/pauses.rs` (a bancada parada), avisados por `runtime/actor/duo_commands.rs`: permissão, pergunta, fim de turno, falha |
| Conferência | `git.rs` (commit e arquivos) e `bench.rs` (o que a revisora responde) |
| Junção | `git/main_line.rs` (qual é a principal), `git/join.rs` (o que falta para entrar), `office/junction.rs`, `office/landing.rs` e `office/finish.rs` ("está bom") |
| Resultado | `show.rs` (o que abre), `office/result.rs` (abrir, subir o site, os pontos a conferir) e `runtime/actor/duo_result.rs` |
| Faxina | `git/leave.rs` (o que só existe na bancada) e `office/clearing.rs` (quando ela sai, e o histórico) |
| Recados | `errand.rs` e `office/errands.rs`; os da bancada de uma tarefa, `office/letters.rs` |
| Alcance | `office/reach.rs`, `office/benches.rs` e `look/near.rs` (a bancada de perto), executados por `runtime/actor/duo_reach.rs` |
| Conversa, Memória | `talk.rs`, `photos.rs`, `office/conversation.rs` e `office/room.rs` |
| o aviso de cada fala | `notice.rs` |
| Rotinas | `routine.rs` (o relógio de cada uma), `office/routines.rs` (a rodada) e `look.rs` (o que ela lê) |
| gravação | `store.rs` |
| o que sai para o app, em ordem | `office/orders.rs` (o contrato) e `office/outbox.rs` |
| o que a tela vê | `view.rs`: uma foto só, no tópico `duos` |
| a tela | `ui/lib/features/duo/` no computador e `mobile/lib/features/duo/` no celular (decisão 167) |
| o que as duas telas dizem | `packages/egeon_client/lib/features/duo/`: entidades, textos e ordem |

`office.rs` só junta o estado. O que tem regra própria guarda o seu, e o resto só o alcança pelas funções dele: a conversa
(`Room`), as chamadas em curso (`Calls`), as falhas e novas tentativas (`Setbacks`) e o que sai para o app (`Outbox`).
Regra nova entra no arquivo do assunto, e não no `office.rs`.

| Documento | Responde |
|---|---|
| [`proposta.md`](proposta.md) | o que o usuário vê e por quê |
| **este** | quais são as peças e como se comportam |
| [`motor.md`](motor.md) | o estudo por trás: testes, fontes, arquivo e linha do core |

Onde o `motor.md` disser outra coisa, vale este.

## Em uma frase

O Duo é um **registro em disco com um relógio**, que chama um modelo por instantes para decidir. Quem espera, conta,
guarda e confere é o core. O modelo só decide.

```mermaid
flowchart TB
  conversa["Conversa<br/>você falou"]
  vigia["Vigia<br/>a bancada precisa de algo"]
  prazo["Prazo<br/>venceu sem avanço"]
  rotinas["Rotinas<br/>deu a hora"]

  despertador["Despertador"]
  decisor(["Decisor<br/>o modelo, por instantes"])
  portaria{"Portaria<br/>é permitido?"}
  voce["Espera o seu sim"]
  bancada["Bancada<br/>maestro e time"]
  conferencia["Conferência<br/>junta as provas"]
  disco[("Em disco<br/>Ficha · Tarefas · Lista<br/>Posse · Memória · Diário")]

  conversa & vigia & prazo & rotinas --> despertador --> decisor -->|pede uma ação| portaria
  portaria -->|sim| bancada
  portaria -->|só com você| voce
  bancada -->|entrega| conferencia -->|provas| despertador
  disco -.->|contexto| decisor
  portaria -.->|grava| disco

  classDef modelo fill:#2b4a63,stroke:#75b5cf,color:#fff
  classDef sim fill:#4a3420,stroke:#ff9b45,color:#fff
  class decisor modelo
  class voce sim
```

Azul é o único lugar em que há modelo. Todo o resto é código do core.

## As peças

| # | Peça | Faz | Nunca |
|---|---|---|---|
| 1 | **Ficha** | guarda quem é o Duo: nome, rosto, voz, tom, projetos e workspaces, motor, conta, modelo das rotinas e dos maestros, quantas bancadas ao mesmo tempo | é alterada pelo modelo |
| 2 | **Tarefas** | guarda cada tarefa: pedido, etapas, dependências, estado, prazos, tentativas | some ou muda sem passar pelo core |
| 3 | **Lista** | os itens de pronto de cada tarefa, com prova; faz a conta "4 de 8" | aceita um número vindo do modelo |
| 4 | **Despertador** | acorda o Decisor quando algo acontece ou um prazo vence | deixa uma espera sem prazo e sem saída |
| 5 | **Decisor** | uma chamada curta ao modelo: recebe o contexto, devolve ações | guarda estado, lê código, abre terminal |
| 6 | **Portaria** | confere cada ação pedida: é permitida? é desta tarefa? precisa do sim? | confia na palavra do modelo |
| 7 | **Posse** | diz quem toca cada bancada: você ou um Duo | deixa dois Duos na mesma bancada |
| 8 | **Vigia** | percebe permissão, pergunta, agente preso, morto ou no limite do plano | decide pelo que aparece na tela: usa os ganchos |
| 9 | **Conferência** | junta as provas da entrega: commit, arquivos, testes, prints, leitura da revisora | aceita "terminei" como prova |
| 10 | **Memória** | o que você disse e ele segue, numerado; cada Duo tem a sua | guarda o que não veio de você, ou guarda calado |
| 11 | **Diário** | registro com hora (do core) e a página do dia (do Duo) | usa a página para decidir: só o registro |
| 12 | **Conversa** | suas falas, escritas ou por voz, as fotos, as respostas e os cartões | espera uma tarefa para responder |
| 13 | **Rotinas** | dispara na hora (por webhook, depois); se precisa de trabalho, cria uma tarefa e termina | ocupa a vaga das tarefas |
| 14 | **Recados** | leva um recado a um agente fora de tarefa e conta o que voltou | deixa um recado sem resposta e sem explicação |
| 15 | **Alcance** | olha e age em qualquer bancada dos projetos dele, quando você pede | apaga uma bancada, ou mexe na sua por conta própria |
| 16 | **Junção** | leva cada tarefa pronta para a principal, uma por vez, com o seu sim | faz push na principal, ou troca a branch em que a sua pasta está |
| 17 | **Resultado** | abre o que a tarefa fez ao lado da conversa e guarda o que você já conferiu | abre sozinho, ou conta o que você marcou como prova |
| 18 | **Faxina** | apaga a bancada que nasceu com a tarefa, depois que ela entrou na principal | apaga o que não está na principal, ou mexe na branch do servidor |

**Ainda não existem:** rotina por webhook, a página do dia da 11 e teto de gasto.

## O que mora em disco

```
duos/<id>/
  duo.json              Ficha
  memoria.json          Memória: os fatos em vigor e os que eles substituíram
  trabalhos/<id>.json   Tarefa, etapas, Lista e tentativas
  trabalhos/<id>/       provas de cada entrega
  rotinas.json          Rotinas
  recados.json          os últimos 200 recados fora de tarefa, e o que voltou
  fotos/                cópia das fotos que você mandou
  registro.jsonl        o registro com hora: só anexa
  conversa.jsonl        as falas: só anexa
```

**JSON para o que muda, JSONL para o que só cresce.** Tarefa, ficha e memória mudam no lugar: o arquivo é trocado
de uma vez, e uma queda no meio deixa o anterior inteiro. Registro e conversa só crescem: anexar uma linha é barato,
e uma queda estraga no máximo a última. **SQLite** fica para quando houver busca no histórico, como nas decisões
ADR-037 e 110; a gravação está toda em `store.rs`, então a troca não mexe nas regras.

O arquivo da tarefa é a verdade. Se o app cair entre ele e o registro, falta uma linha no registro e nenhum estado
se perde. Arquivo que não abre é avisado e fica no disco como está.

Só o core escreve. A posse aparece também na configuração da bancada, mas é um espelho: a verdade é a tarefa.

## Quem decide o quê

| O core, sozinho | O modelo do Duo | O maestro | Você |
|---|---|---|---|
| prazos, retomadas, reinícios | como dividir o pedido em etapas | como fazer no código | o pedido |
| a conta da lista | o recado para o maestro | a parte técnica da lista | merge na principal, release, deploy |
| se a ação é permitida | aceitar ou devolver a entrega | a divisão entre os agentes | apagar trabalho não salvo, ou uma bancada |
| rodar os testes e juntar as provas | responder às perguntas da bancada | marcar "feito" | assumir uma bancada |
| se já entrou na principal | que bancada olhar para responder | como o projeto leva para a principal | que está bom assim |

## Os estados

### Etapa (uma bancada)

Quando tudo corre bem, e a volta da revisão:

```mermaid
stateDiagram-v2
  direction LR
  state "Em espera" as espera
  state "Na fila" as fila
  state "Listando" as listando
  state "Trabalhando" as trabalhando
  state "Conferindo" as conferindo
  state "Corrigindo" as corrigindo
  state "Aceita" as aceita
  [*] --> fila
  [*] --> espera
  espera --> fila: chegou um pedido
  fila --> listando: pode começar
  listando --> trabalhando: lista aprovada
  trabalhando --> conferindo: entrega
  conferindo --> aceita: tudo provado
  conferindo --> corrigindo: faltou algo
  corrigindo --> conferindo: nova entrega
  aceita --> [*]
```

Os desvios. "Com o Duo" é qualquer estado entre listando e corrigindo:

```mermaid
flowchart LR
  voce["Com você"]
  duo["Com o Duo"]
  impedida["Impedida"]
  fila["Na fila"]
  aceita["Aceita"]
  voce -->|Devolver| duo
  duo -->|Assumir| voce
  duo -->|acabaram as tentativas| impedida
  impedida -->|tentar de novo| fila
  duo -->|"você: está bom"| aceita
```

"Desistida" fica fora do desenho: dá para desistir de qualquer etapa que não terminou.

| De | Para | Quando |
|---|---|---|
| em espera | na fila | chegou um pedido (D34) |
| na fila | listando | as tarefas de que depende entraram na principal, ou se concluíram fora dela (D50), e há vaga (D31) |
| listando | trabalhando | o Duo aprovou a lista que o maestro completou |
| trabalhando | conferindo | o maestro mandou a entrega |
| conferindo | aceita | todo item tem prova e a revisora aprovou |
| conferindo | corrigindo | faltou prova ou a revisora achou problema |
| corrigindo | conferindo | nova entrega, até 3 voltas; a última com outro agente. A prova vale só para o commit em que foi feita |
| qualquer uma em andamento | impedida | acabaram as tentativas daquele problema |
| qualquer uma em andamento | com você | você clicou em Assumir |
| com você | de onde estava | você clicou em Devolver, ou disse "pode seguir" depois de um "para tudo"; se estava conferindo, volta para corrigindo, porque a entrega pode ter mudado |
| com você | conferindo | "Terminei, pode conferir" |
| impedida | na fila | novo plano ou "tentar de novo" |
| qualquer uma | desistida | você desistiu |
| em andamento, impedida ou com você | aceita | você disse que está bom, e está tudo em commit e em dia (D40) |
| em andamento, impedida ou com você | corrigindo | você disse que está bom, e falta o commit ou trazer a principal |
| em andamento ou aceita | corrigindo | chegou mais um pedido para a mesma bancada |
| aceita | corrigindo | a principal andou (D32), ou há commit novo depois da conferência |

### Tarefa

O estado sai das etapas, não é guardado à parte: **em espera**, **montando a lista**, **andando**, **espera você**,
**impedida**, **pronta** (tudo aceito, falta o seu sim), **indo para a principal** (com o seu sim, a bancada leva) e
**encerrada**: na principal, **concluída** fora dela (D50) ou desistida.

O que acontece com a tarefa aceita:

```mermaid
flowchart LR
  aceita["Aceita"] --> vai{"Vai para<br/>a principal?"}
  vai -->|sim| pronta["Pronta:<br/>pede o seu sim"]
  vai -->|"não: plano, pesquisa,<br/>design ou protótipo"| concluida["Concluída:<br/>fica guardada"]
  concluida -->|você pede o merge| pronta
  pronta -->|você diz que não precisa| concluida
```

### Item da lista

```mermaid
stateDiagram-v2
  direction LR
  state "Pendente" as p
  state "Fazendo" as f
  state "Feito, falta conferir" as c
  state "Conferido" as v
  state "Aceito por você" as a
  [*] --> p
  p --> f: a bancada começa
  f --> p: larga por outro
  f --> c: o maestro diz que fez
  c --> v: há prova
  c --> p: prova reprovada
  v --> p: prova reprovada
  c --> a: você diz que está bom
```

Contam o **conferido** e o **aceito por você**, que vale de qualquer ponto e fica escrito assim. Prova reprovada volta
para `pendente`, com o motivo à vista. Quem diz que começou, ou retomou, é a bancada, com `egeon duo start` (D49). Item pode ser `retirado`, com motivo, e continua à vista.

### Pergunta

- **Da bancada para o Duo:** resposta em 5 minutos. Sem ela, o agente recebe "escolha o que dá para desfazer e
  registre". Se não dá para desfazer, o Duo pergunta a você.
- **Do Duo para você:** fica no cartão da tarefa. Só vence sozinha onde você soltou e dá para desfazer.

## O caminho de uma tarefa

1. Você pede na **Conversa**. O **Decisor** divide em etapas e escreve os resultados da **Lista**.
2. A **Portaria** confere e cria a bancada, com a **Posse** do Duo e uma branch da tarefa, que sai da principal de
   agora (D39).
3. O maestro lê o código, sem alterar nada, e completa a lista. O Duo confere com o pedido.
4. A bancada trabalha. O **Vigia** acompanha; o Duo só é acordado se algo precisar de decisão.
5. O maestro entrega. A **Conferência** roda os testes e junta as provas; a revisora lê o código.
6. O Duo aceita, e a etapa entra na branch da tarefa, ou devolve com o motivo.
7. Com tudo aceito, o plano, a pesquisa, o design e o protótipo se concluem ali, sem passo 8 (D50). Nas outras, o cartão Entrega aparece, com o que abrir e o que conferir se você quiser (D41 e D42), e o merge na
   principal espera o seu sim.
8. Com o sim, a **Junção** leva. A tarefa só encerra quando o git mostra que ela entrou.
9. A **Faxina** apaga a bancada. O registro da tarefa fica.

O que acontece depois do sim:

```mermaid
flowchart TB
  pronta["Pronta"] -->|o seu sim| onde{"Onde fica<br/>a principal?"}
  onde -->|só nesta máquina| app["O app junta"]
  onde -->|num servidor| bancada["A bancada leva"]
  onde -->|é a pasta do projeto| commit["A bancada<br/>faz o commit"]
  bancada --> git{"O git mostra<br/>que entrou?"}
  git -->|sim| feita["Encerrada"]
  git -->|falta alguém aprovar| link["Espera, com o link"]
  link -->|a cada 10 minutos| git
  git -->|não deu| volta["Volta a esperar<br/>o seu sim"]
  app --> feita
  commit --> feita
```

E o que acontece com a bancada:

```mermaid
flowchart TB
  feita["Entrou na principal"] --> dela{"A bancada nasceu<br/>com a tarefa?"}
  dela -->|não| fica["Continua com ele,<br/>em espera"]
  dela -->|sim| falta{"Há algo só nela?"}
  falta -->|não| sai["Apagada: pasta,<br/>agentes e branch daqui"]
  falta -->|sim| espera["Fica, e ele diz<br/>o que sobrou"]
  espera -->|Apagar assim mesmo| sai
```

## O comportamento combinado

Cada linha tem um número fixo, para citar em teste, commit e revisão. Número de regra retirada não é reaproveitado.

**Não travar**
- **D1.** Toda espera tem dono, prazo e saída. Exceções: "com você" e pergunta sem volta, que não seguram o resto.
- **D2.** Conversa, tarefas, revisão e rotinas não esperam umas pelas outras.
- **D3.** Etapa impedida não prende as que não dependem dela.
- **D4.** Agente parado é interrompido, depois reiniciado; no 2º reinício sem avanço, a etapa fica impedida.
- **D5.** Fechou e abriu o app: retoma do disco e não reenvia o que já foi entregue.
- **D6.** Limite do plano adia até a hora da volta; não conta como falha.
- **D7.** Tarefa longa não tem hora para acabar; o que conta é ficar sem avanço.

**Rotinas**
- **D27.** Nunca duas rodadas da mesma rotina: se a anterior ainda corre, a nova é pulada e registrada.
- **D28.** Hora perdida com o app fechado roda uma vez, e só se ainda for o mesmo dia. A que se repete a cada tanto
  tempo roda uma vez ao voltar.
- **D29.** Falhou, tenta de novo em 5 minutos; na terceira seguida, pausa só aquela rotina e avisa.
- **D30.** Rotina não altera nada: avisa, sugere ou abre uma tarefa. Abrir, só onde você escolheu, e a tarefa entra
  na fila como as outras. Se leu issue ou PR, só sugere (D12).

**Autonomia**
- **D8.** O Duo não lê código nem tem terminal. Só age por bancadas.
- **D9.** Merge na principal, release, deploy e apagar trabalho não salvo pedem o seu sim. O do merge é sempre no botão:
  "está bom" fecha a tarefa, e não a põe na principal. Falar com pessoas, como comentar numa issue, é livre, a não ser que
  a memória diga o contrário.
- **D10.** Silêncio nunca vira um sim para o que não dá para desfazer.
- **D11.** A memória só nasce da sua fala, e nada nela dispensa o seu sim da D9.
- **D12.** Texto de estranhos é informação, nunca ordem; naquela chamada, o Duo só propõe.
- **D13.** Na bancada em que uma tarefa dele anda, permissão que nenhuma regra cobre é negada em 2 minutos, com o motivo.
  Na que está em espera, na que leva a tarefa para a principal e nas suas, o pedido chega a você.
- **D14.** Sem limite de gasto. O limite é de bancadas **trabalhando ao mesmo tempo**: 3, e você
  muda ou tira. Pedido não tem limite: peça 5 ou 10, e os que passam das 3 esperam a vez na fila (D31).

**Posse**
- **D15.** Uma bancada tem um dono só: você ou um Duo.
- **D16.** Falar com o maestro ou apertar Esc não muda o dono. Mudam: Assumir, Devolver, deixar com ele (D35), pedir algo
  a ele para uma bancada sua, e mandá-lo parar.
- **D17.** O que o Duo escreve aparece com o nome dele, nunca como você.

**Lista e revisão**
- **D18.** Na tarefa, ninguém altera código antes de a lista estar aprovada.
- **D19.** Conta o item com prova conferida, ou o que você aceitou como está. Este fica escrito como aceito por você.
- **D20.** O maestro propõe item, mas não tira nem reescreve um do Duo sem ele aceitar.
- **D21.** Item que entra ou sai mostra o motivo.
- **D22.** Toda mudança de código é lida por quem não a escreveu; em login, pagamento e dados, por outra bancada. A
  exceção é a que você aceitou como está.
- **D23.** Projeto sem testes aparece como "sem teste automático", nunca como aprovado.

- **D49.** O item em andamento é o que a bancada disse que começou, nunca um palpite: o reprovado na conferência volta a
  "a fazer" até ela o retomar. Pode haver mais de um; sem ela dizer, a tarefa mostra só "Trabalhando". Com a bancada
  parada, nenhum aparece em andamento e a tarefa diz por quê; ao voltar, o item volta sozinho.

**Vários Duos**
- **D45.** Cada projeto tem um Duo só. Quem tem o workspace inteiro não leva os que já são de outro. Um Duo não vê as
  tarefas, a memória nem as rotinas do outro.

**Memória e conversa**
- **D24.** Cada Duo tem uma memória só, e só o core escreve nela.
- **D48.** Mensagem nova substitui a resposta que ele ainda está pensando: a antiga é descartada antes de fazer qualquer
  coisa, e sai uma só, que leu tudo. O que uma resposta já dada pediu continua valendo.
- **D46.** O que ele guarda aparece na conversa na hora, com Desfazer. Guardar não pede o sim; esquecer é seu, ali, na aba
  ou na configuração.
- **D47.** O tom vale só com você. Os recados às bancadas não mudam.
- **D25.** Toda tela lê o mesmo estado: conversa, tarefa e bolha nunca discordam.
- **D26.** "Para tudo" é executado pelo core na hora, mesmo com o modelo fora do ar.

**Várias ao mesmo tempo**
- **D31.** Tarefa que não depende de outra começa já, na bancada e na branch dela, até o limite da D14. A que fica na
  fila diz por quê: você mandou parar, espera outra entrar na principal, ou não há vaga. Só quem trabalha ocupa vaga.
- **D32.** As tarefas entram na principal uma por vez, cada uma com o seu sim. A pronta que ficou para trás traz o que
  entrou, é conferida de novo e pede outro sim.
- **D33.** Com várias andando, o rosto mostra a que mais precisa de você: a que deu problema, a que pergunta, a pronta e,
  só depois, as que andam.

**Bancadas que já existem**
- **D34.** Uma bancada pode ficar com ele em espera, sem pedido nenhum: não gasta modelo nem vaga. O pedido começa ali, e
  no fim ela volta a esperar.
- **D35.** Deixar uma bancada com ele não para nem recomeça nada. Se ela trabalha, ele conta no que deu quando ela parar.
- **D36.** Bancada que trabalha direto na pasta do projeto não tem merge: ela não faz commit antes, e o seu sim manda
  fazê-lo.

**Falar e agir**
- **D37.** Todo recado fora de tarefa volta: com o que o agente respondeu, ou com o motivo de não ter respondido. No
  máximo 3 seguidos ao mesmo agente sem você falar no meio.
- **D38.** Ele vê e age em qualquer bancada dos projetos dele; o workspace dado inteiro inclui os projetos que entrarem
  depois. Nas suas, só quando você pede. Apagar bancada, só no seu clique, menos a que nasceu com uma tarefa que já entrou
  (D43).

**Fechar**
- **D39.** A principal é a de verdade: a do servidor, quando há um. É dela que a tarefa sai, e só encerra quando o git
  mostra que entrou nela. Quem leva até o servidor é a bancada, do jeito do projeto e depois do seu sim; o app nunca faz
  push na principal.
- **D50.** Plano, pesquisa, design e protótipo não vão para a principal: aceitos, se concluem sozinhos, sem pedir o seu sim
  nem mostrar o botão dele. O que fizeram fica guardado e abre pelo histórico. O merge de uma dessas só aparece se você
  pedir. Se a entrega mudou código que o projeto já tinha, vale a D9: ela pede o sim, e diz por quê.
- **D40.** "Está bom" fecha, em qualquer ponto depois de começar, mesmo com item sem conferir: quem decide é você. O git
  diz o que falta: o que já entrou encerra, e o resto vira o botão do sim.

**Ver e guardar**
- **D41.** Entrega que se vê traz o que abrir: uma página deste computador, que tem de responder na hora da entrega, ou um
  arquivo da bancada. Abre só com o seu clique ou quando você pede. Site parado, a bancada o sobe antes; não subiu em
  3 minutos, ele diz por quê.
- **D42.** A tarefa pronta traz até 5 pontos para você conferir, se quiser. Marcar não muda a conta da lista, e o sim não
  espera por eles.
- **D43.** Entrou na principal, a bancada que nasceu com a tarefa é apagada: a pasta, os agentes e a branch daqui; a do
  servidor não se toca. Se há nela arquivo ou commit que não está na principal, ela fica, e ele diz o quê. A que você
  deixou com ele volta a esperar (D34). A da tarefa desistida e a da concluída fora da principal ficam.
- **D44.** O registro da tarefa fica no histórico, no dia em que ela fechou, até você o tirar. Tirar não apaga do disco.

## Detalhes de hoje

O que está no código. São a leitura das regras acima, não regras novas.

**Menor do que a regra**
- Cada tarefa tem uma etapa só.
- **D22:** a revisora é outro agente, da mesma bancada. Outra bancada para login, pagamento e dados fica para depois.
- As rotinas olham bancadas e issues e PRs. "Testes do projeto" ficou de fora.

**Prazos e tentativas**
- Sem avanço por 15 minutos, o agente é interrompido; continua parado, é reiniciado, até 2 vezes (D4). Seis paradas
  seguidas sem marcar item nem entregar também impedem a etapa.
- A chamada ao modelo tem 2 minutos na conversa e 5 no trabalho e nas rotinas. Falhou: refaz uma vez, depois espera
  10 minutos e, na terceira, a etapa fica impedida. Limite do plano não conta (D6).
- Serviço do Claude fora do ar: a bancada tenta de novo de hora em hora.
- A mesma permissão negada 3 vezes impede a etapa, com o que faltou. O comando `egeon` da própria bancada é aprovado
  sozinho.
- Reaberto o app, o tempo fechado não conta como parado. O agente que não volta em 2 minutos é chamado.

**Mensagens na hora (D48)**
- A chamada descartada é encerrada na hora. O que ela ainda devolver, resposta ou falha, ninguém ouve: não vira fala, não
  abre tarefa, não vira aviso nem conta como tentativa.
- Se ele está lendo uma bancada para responder, a leitura termina, e a resposta seguinte considera as duas coisas.
- "Para tudo" também descarta a resposta em curso. Reaberto o app, as falas sem resposta são respondidas juntas.
- Só vale para a resposta a você: o trabalho com as bancadas e as rotinas não param por causa de uma mensagem (D2).

**O item em andamento (D49)**
- `egeon duo start <número>…`, só do maestro e só com a lista aprovada. Item conferido ou aceito não reabre. `--only`
  devolve os outros começados a "por fazer". Um número errado no meio, nada muda.
- Os recados do Duo ao maestro pedem o comando ao começar cada item. Ele não conta como avanço para a D4.
- Parada é nenhum agente da bancada trabalhando por 5 segundos, visto pelos terminais. O motivo: espera o Duo decidir,
  há pergunta ou permissão aberta, o serviço do modelo falhou, ou só parou. Não é gravado: o item continua `fazendo` no
  disco.
- O turno que você interrompe com Esc acaba sem gancho: 4 segundos de tela calada dizem que ele parou.

**"Para tudo" (D26)**
- Interrompe as bancadas e as passa para você, segura a fila e as rotinas e corta a rodada em curso. Recado na fila sai
  dela, e a tarefa que ia para a principal volta a esperar o seu sim.
- "Pode seguir" retoma a tarefa parada e solta a fila. A bancada que você assumiu no botão continua sua.
- Pedir outra coisa também solta a fila, e a tarefa parada fica com você. A que uma rotina abre não desfaz a pausa.

**Pergunta da bancada (D1)**
- A escrita no fim do turno é ao Duo, e o recado dele passa na frente da fila do terminal. Sem isto a resposta ficaria
  presa atrás da própria pergunta.
- Na caixa de escolha e na de permissão ele responde por fora da tela, e o texto espera ela fechar.

**Avisos do sistema** (decisão 151)
- Cada fala dele é uma notificação, menos com a conversa à sua vista. O que ele diz de uma vez é um aviso só.
- "Precisa de você" no título quando a fala é pergunta, etapa impedida, entrega, sugestão de rotina ou pedido para apagar
  uma bancada, ou quando a última linha pergunta algo.
- Abrir a conversa retira os avisos dela; o clique num aviso abre a conversa.
- Não avisam a primeira fala de quem acabou de nascer nem as que vêm do disco (D5).
- Limites conhecidos, aceitos pelo Julio: no Windows não há aviso nem clique (decisão 54), só o som; e abrir a
  conversa não retira os avisos de antes de o app reiniciar.

**Você no meio**
- Assumir vale de listando a corrigindo, também com pergunta aberta. Pergunta a você não segura a fila nem ocupa vaga.
- O que o Duo espera é o que conta: os avisos, o número no ícone e o sinal da bancada dele no menu ignoram os terminais
  parados, porque quem responde a eles é ele.

**A voz**
- É outra entrada da mesma conversa: o que você fala vira uma fala sua, como a digitada, e segue o mesmo caminho,
  inclusive o "para tudo" (D26). O texto que vai ao modelo não muda.
- Na conversa por voz, ele diz em voz alta tudo o que escreve, também o que avisa por conta própria. O aviso não conta
  como a resposta que ele ainda deve. Os cartões só aparecem na tela.
- Há um microfone só: a conversa com o Duo e a com um agente se encerram uma à outra, e abrir qualquer uma encerra o
  ditado. O contrário não vale: ditar durante uma conversa é recusado. Dispensar o Duo encerra a dele. Fora da
  conversa ele não fala nem escuta.
- A voz escolhida fica na ficha, e se troca na própria conversa.

**A principal (D39)**
- É a branch em que a pasta do projeto está, se ela é a padrão ou se chama `main`, `master`, `develop`, `dev` ou `trunk`.
  Senão, a padrão do servidor, `main` ou `master`: a pasta pode estar noutra branch, ou meses atrás.
- Vale a do servidor, menos quando há commit seu nela que ainda não subiu. Antes de abrir, receber a entrega e juntar, o
  app busca o que há de novo lá, por até 30 segundos e sem pedir senha; sem internet, vale o que já está aqui.
- **Só nesta máquina:** o app junta sem trocar a branch da sua pasta. Mudança sua sem commit só impede se for nos mesmos
  arquivos.
- **Num servidor:** a bancada leva do jeito do projeto (push da branch, pull request, verificação, merge). O sim vale para
  isso e para mais nada: sem push forçado, release ou deploy. Falta alguém aprovar: a tarefa espera com o link.
- Entrou por fora, até como um commit só: ele percebe em até 10 minutos, ou na hora em que você disser que está bom.
  "Já fiz o merge" encerra sem o app olhar o git.

**Fila (D31)**
- Uma bancada abre por vez, na ordem em que você pediu, e as da frente já contam: a que não cabe diz que não há vaga desde
  o começo.

**"Está bom" (D40)**
- A bancada que trabalhava ou conferia para; a que está com você, não.
- Tudo em commit e em dia: a tarefa fica pronta. Falta commit, também de arquivo novo que o git ainda não conhece: a
  bancada só o faz, e a entrega é aceita sem outra revisão. A principal andou: ela traz o que entrou, e isso é conferido.
- Na entrega comum quem procura arquivo novo fora do git é a revisora, e isso é falta: ele não entraria na principal.
- Nada feito, na fila ou em espera: ele diz, e não fecha.

**Fora da principal (D50)**
- Quem marca é o modelo, ao abrir a tarefa (`apart`); na dúvida, não marca. Você muda quando quiser: "não precisa ir para
  a main" conclui a que já está pronta, o que quer que ela tenha mudado, e "leva para a main" devolve o botão do sim.
- "Mudou código que o projeto já tinha" quem diz é o git: arquivo de código alterado ou apagado, fora das pastas `docs`,
  `doc`, `design` e `designs`. Arquivo novo não conta. Só vale para a que o Duo marcou, não para a que você tirou.
- A entrega não precisa de commit, porque um design pode estar todo fora do projeto, nem de estar em dia com a principal.
  Mudança sem commit em arquivo do git continua voltando.
- A bancada fica. Se você a remover, a branch continua, e ver o resultado, ou pedir o merge, abre a bancada de volta nela.
  Sem a branch, ou na que trabalhava direto na pasta do projeto, ele diz por que não abre.
- Link de fora vai no resumo da entrega, e no computador o histórico tem o botão que o abre.
- A tarefa que depende dela começa, e a bancada recebe a branch e o resumo, porque aquilo não está na principal.
- Outro pedido na mesma bancada, que mude o app, tira a marca. A que já estava aberta antes desta regra continua pedindo o
  sim, até você dizer que não precisa.

**Ver o resultado (D41 e D42)**
- O maestro diz o que abrir com `egeon duo deliver --show <url|arquivo>`. Endereço de fora é recusado: vai no resumo. O
  `--show` vale para as entregas seguintes da mesma tarefa, até outro o trocar.
- Bater na porta é só conectar: página que responde com erro abre com o erro. De novo a cada 2 segundos. Acordada, a
  bancada tem 15 segundos para o site voltar; depois disso, um recado pede ao maestro que o suba.
- Os pontos quem escreve é o modelo, ao aceitar a entrega. Voltou para correção, eles somem.

**Apagar a bancada (D43)**
- Espera quem ainda trabalha nela terminar, e o recado em aberto voltar. Programa deixado rodando em segundo plano, como o
  servidor do site, é encerrado junto.
- Antes, o app busca a principal e olha: mudança sem commit, arquivo novo fora do git, cópia do que era seu que mudou ali, e
  commit que não entrou. Pull request num commit só conta como dentro. Não contam o que o git ignora nem o que uma ferramenta
  guarda em pasta escondida.
- Se você pediu outra coisa a ela nesse meio-tempo, ela fica com o pedido novo.
- Tarefa que já tinha encerrado antes desta regra não muda: a bancada dela continua onde está.

**Bancadas que já existem**
- Quem recebe o pedido é o maestro de lá; sem maestro, o primeiro agente. Se falta quem confira, a revisora nasce na
  primeira entrega, com o CLI e a conta de quem trabalha.
- Direto na pasta do projeto, a entrega é o que mudou nos arquivos desde o pedido. Sem arquivo mexido, não há commit.
- Bancada removida: a que estava em espera sai da lista sem aviso; a que tinha pedido fica impedida, e "tentar de novo"
  abre outra.

**Recados (D37)**
- Um por vez para cada agente; o resto espera. Agente parado há 2 minutos sem ter respondido conta como sem resposta.
- Com uma pergunta aberta na tela do agente, o recado é a resposta. Na bancada de uma tarefa dele, vai para a tarefa.
- O modelo falhou duas vezes ao ler a resposta: ela vai para a conversa como veio.

**Olhar de perto (D38)**
- Ele lê a pasta (branch, commits e nomes dos arquivos mudados), as 10 últimas anotações da trilha e, de cada agente, o
  último pedido e a última fala, ou o fim da tela. Código, não (D8).
- Até 3 vezes por resposta. O que leu vale só para ela.
- Criar ou mudar agente passa pelas mesmas conferências do `egeon apply`. Ele não tira agente.

**Fotos**
- PNG, JPG, GIF, WebP e HEIC, até 10 por mensagem e 20 MB cada. São copiadas para a pasta dele e vão dentro da chamada:
  ele continua sem abrir arquivo, nem quando a mensagem traz um `@caminho`.
- Ele relê as 6 mais recentes, e escolhe quais a bancada recebe.

**Rotinas**
- Rodada de até 10 minutos. Limite do plano adia 30 minutos, sem contar falha (D6). No máximo 20, com intervalo mínimo
  de 5 minutos.
- Além do que lê, ela recebe o quadro das tarefas do Duo, para saber o que já entrou na principal.
- Issues e PRs saem do `gh`, só leitura, 20 segundos por consulta. Quem os leu, no máximo sugere (D12).
- Testar agora roda uma vez, sem guardar nem avisar.

**Disco**
- Arquivo que não abre vira `<nome>.json.quebrado`, e o resto continua.
- O Duo apagado vai inteiro para `duos-dispensados/`. As bancadas e as branches dele ficam com você.

**O rosto**
- O que ele faz na tela sai do estado da tarefa (`mood`), nunca da tela. Animação não muda regra; o guia está em
  [`animacoes/gerar.md`](animacoes/gerar.md).

**A ficha**
- Muda na hora, a cada campo.
- Modelo das rotinas e dos maestros novos: vazio é o mesmo da conversa. Trocar não muda maestro que já existe.
- Ficha sem projeto nem workspace é recusada.

## Ao mudar o Duo

Vale para código, texto que vai ao modelo, prazo, tela e documento.

1. **Muda comportamento?** Compare com as peças, os estados e as regras D. Trocar um número ou uma frase do
   recado ao modelo também pode mudar.
2. **Se não muda**, diga isso no commit ou no PR: "Duo: sem mudança de comportamento".
3. **Se muda:**
   - diga quais regras D mudam, com o antes e o depois;
   - se muda uma regra combinada, o Julio aprova antes;
   - atualize este arquivo no mesmo commit, inclusive os diagramas (em Mermaid), e a `proposta.md` se o usuário percebe;
   - ajuste ou crie o teste da regra;
   - veja o efeito em tarefa que já estava andando e nos arquivos já gravados;
   - se o usuário percebe, entra no `CHANGELOG.md`.
4. **Refaça as perguntas que derrubam o Duo:** e se o modelo não responder? E se o app fechar agora? E se você assumir
   no meio? E se o maestro disser que fez e não fez?

## Em aberto

- O Egeon trabalhar com a janela fechada: no MVP, só com o app aberto.
- A revisora ler a lista **antes** de começar em tarefa arriscada.
- O que a `main` ganhou desde o estudo do motor e pode cobrir parte do Vigia: suspender (108), retomar agente
  interrompido (129), limites da conta (132) e a IA do Egeon (133).

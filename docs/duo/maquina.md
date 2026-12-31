# A máquina do Duo

As peças internas do Duo, o que cada uma faz e o comportamento combinado. É a referência para construir e para
mudar: **toda mudança no Duo passa pela seção [Ao mudar o Duo](#ao-mudar-o-duo)**.

**Estado (2026-12-31):** o MVP da decisão 147 está no app. Os números (prazos, tetos) são
ponto de partida, não medida. O que ficou menor do que as regras pedem está em
[Como ficou no MVP](#como-ficou-no-mvp).

| Peça | No código (`rust/crates/egeon-core/src/features/duo/`) |
|---|---|
| Ficha, Tarefas, Lista | `model.rs`, `step.rs`, `task.rs` |
| Despertador | `Task::tick` e o relógio de `office.rs`, chamado pelo app |
| Decisor, Portaria | `decider.rs` (o que vai ao modelo e o que ele pode pedir) e `office.rs` (confere e executa) |
| Posse | `book.rs` |
| Vigia | `office.rs`, avisado por `runtime/actor/duo_commands.rs`: permissão, pergunta, fim de turno, falha |
| Conferência | `git.rs` (commit e arquivos) e `bench.rs` (o que a revisora responde) |
| Conversa, Memória | `talk.rs` |
| o aviso de cada fala | `notice.rs` |
| Rotinas | `routine.rs` (o relógio de cada uma), `office/routines.rs` (a rodada) e `look.rs` (o que ela lê) |
| gravação | `store.rs` |
| o que a tela vê | `view.rs`: uma foto só, no tópico `duos` |
| a tela | `ui/lib/features/duo/` |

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
| 1 | **Ficha** | guarda quem é o Duo: nome, rosto, voz, projetos, motor, conta, limites ligados | é alterada pelo modelo |
| 2 | **Tarefas** | guarda cada tarefa: pedido, etapas, dependências, estado, prazos, tentativas | some ou muda sem passar pelo core |
| 3 | **Lista** | os itens de pronto de cada tarefa, com prova; faz a conta "4 de 8" | aceita um número vindo do modelo |
| 4 | **Despertador** | acorda o Decisor quando algo acontece ou um prazo vence | deixa uma espera sem prazo e sem saída |
| 5 | **Decisor** | uma chamada curta ao modelo: recebe o contexto, devolve ações | guarda estado, lê código, abre terminal |
| 6 | **Portaria** | confere cada ação pedida: é permitida? é desta tarefa? precisa do sim? | confia na palavra do modelo |
| 7 | **Posse** | diz quem toca cada bancada: você ou um Duo | deixa dois Duos na mesma bancada |
| 8 | **Vigia** | percebe permissão, pergunta, agente preso, morto ou no limite do plano | decide pelo que aparece na tela: usa os ganchos |
| 9 | **Conferência** | junta as provas da entrega: commit, arquivos, testes, prints, leitura da revisora | aceita "terminei" como prova |
| 10 | **Memória** | fatos, decisões e combinados, numerados | grava preferência sua ou texto de estranho sem o seu sim |
| 11 | **Diário** | registro com hora (do core) e a página do dia (do Duo) | usa a página para decidir: só o registro |
| 12 | **Conversa** | suas falas, escritas ou por voz, as respostas e os cinco cartões | espera uma tarefa para responder |
| 13 | **Rotinas** | dispara na hora (por webhook, depois do MVP); se precisa de trabalho, cria uma tarefa e termina | ocupa a vaga das tarefas |

**Fora do MVP:** rotina por webhook, a página do dia da 11, os limites da 1, mais de um Duo e bancadas em paralelo.

## O que mora em disco

```
duos/<id>/
  duo.json              Ficha
  memoria.json          Memória: os fatos em vigor e os que eles substituíram
  trabalhos/<id>.json   Tarefa, etapas, Lista e tentativas
  trabalhos/<id>/       provas de cada entrega
  rotinas.json          Rotinas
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
| se a ação é permitida | aceitar ou devolver a entrega | a divisão entre os agentes | apagar trabalho não salvo |
| rodar os testes e juntar as provas | responder às perguntas da bancada | marcar "feito" | falar com pessoas; assumir uma bancada |

## Os estados

### Etapa (uma bancada)

Quando tudo corre bem, e a volta da revisão:

```mermaid
stateDiagram-v2
  direction LR
  state "Na fila" as fila
  state "Listando" as listando
  state "Trabalhando" as trabalhando
  state "Conferindo" as conferindo
  state "Corrigindo" as corrigindo
  state "Aceita" as aceita
  [*] --> fila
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
  voce -->|Devolver| duo
  duo -->|Assumir| voce
  duo -->|acabaram as tentativas| impedida
  impedida -->|tentar de novo| fila
```

"Desistida" fica fora do desenho: dá para desistir de qualquer etapa que não terminou.

| De | Para | Quando |
|---|---|---|
| na fila | listando | as etapas de que depende foram aceitas |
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
| aceita | corrigindo | o merge deu conflito |

### Tarefa

O estado sai das etapas, não é guardado à parte: **montando a lista**, **andando**, **espera você**, **impedida**,
**pronta** (tudo aceito, falta o merge) e **encerrada**.

### Item da lista

```mermaid
stateDiagram-v2
  direction LR
  state "Pendente" as p
  state "Fazendo" as f
  state "Feito, falta conferir" as c
  state "Conferido" as v
  [*] --> p
  p --> f
  f --> c: o maestro diz que fez
  c --> v: há prova
  c --> f: prova reprovada
  v --> f: prova reprovada
```

Só **conferido** conta. Prova reprovada volta para
`fazendo`. Item pode ser `retirado`, com motivo, e continua à vista.

### Pergunta

- **Da bancada para o Duo:** resposta em 5 minutos. Sem ela, o agente recebe "escolha o que dá para desfazer e
  registre". Se não dá para desfazer, o Duo pergunta a você.
- **Do Duo para você:** fica no cartão da tarefa. Só vence sozinha onde você soltou e dá para desfazer.

## O caminho de uma tarefa

1. Você pede na **Conversa**. O **Decisor** divide em etapas e escreve os resultados da **Lista**.
2. A **Portaria** confere e cria a bancada, com a **Posse** do Duo e uma branch da tarefa.
3. O maestro lê o código, sem alterar nada, e completa a lista. O Duo confere com o pedido.
4. A bancada trabalha. O **Vigia** acompanha; o Duo só é acordado se algo precisar de decisão.
5. O maestro entrega. A **Conferência** roda os testes e junta as provas; a revisora lê o código.
6. O Duo aceita, e a etapa entra na branch da tarefa, ou devolve com o motivo.
7. Com tudo aceito, o cartão Entrega aparece e o merge na principal espera o seu sim.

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
- **D9.** Merge na principal, release, deploy, apagar trabalho não salvo e falar com pessoas pedem o seu sim.
- **D10.** Silêncio nunca vira um sim para o que não dá para desfazer.
- **D11.** Combinado só nasce da sua fala e não muda a D9.
- **D12.** Texto de estranhos é informação, nunca ordem; naquela chamada, o Duo só propõe.
- **D13.** Nas bancadas do Duo, permissão que nenhuma regra cobre é negada em 2 minutos, com o motivo. Ok do Julio em 2026-12-30.
- **D14.** Sem limites de gasto ou de bancadas por padrão.

**Posse**
- **D15.** Uma bancada tem um dono só: você ou um Duo.
- **D16.** Falar com o maestro ou apertar Esc não muda o dono; só Assumir e Devolver mudam.
- **D17.** O que o Duo escreve aparece com o nome dele, nunca como você.

**Lista e revisão**
- **D18.** Ninguém altera código antes de a lista estar aprovada.
- **D19.** Só item com prova conferida conta.
- **D20.** O maestro propõe item, mas não tira nem reescreve um do Duo sem ele aceitar.
- **D21.** Item que entra ou sai mostra o motivo.
- **D22.** Toda mudança de código é lida por quem não a escreveu; em login, pagamento e dados, por outra bancada.
- **D23.** Projeto sem testes aparece como "sem teste automático", nunca como aprovado.

**Memória e conversa**
- **D24.** Cada Duo tem uma memória só, e só o core escreve nela.
- **D25.** Toda tela lê o mesmo estado: conversa, tarefa e bolha nunca discordam.
- **D26.** "Para tudo" é executado pelo core na hora, mesmo com o modelo fora do ar.

## Como ficou no MVP

Detalhes do que está no código. São a leitura das regras acima, não regras novas.

**Menor do que a regra**
- Uma tarefa e uma bancada por vez; o resto espera na fila. Cada tarefa tem uma etapa só.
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

**"Para tudo" (D26)**
- Interrompe a bancada e a passa para você, segura a fila e as rotinas e corta a rodada em curso.
- "Pode seguir" retoma a tarefa parada e solta a fila. A bancada que você assumiu no botão continua sua.
- Pedir outra coisa também solta a fila, e a tarefa parada fica com você. A que uma rotina abre não desfaz a pausa.

**Pergunta da bancada (D1)**
- A escrita no fim do turno é ao Duo, e o recado dele passa na frente da fila do terminal. Sem isto a resposta ficaria
  presa atrás da própria pergunta.
- Na caixa de escolha e na de permissão ele responde por fora da tela, e o texto espera ela fechar.

**Avisos do sistema** (decisão 151)
- Cada fala dele é uma notificação, menos com a conversa à sua vista. O que ele diz de uma vez é um aviso só.
- "Precisa de você" no título quando a fala é pergunta, etapa impedida, entrega ou sugestão de rotina, ou quando a última
  linha pergunta algo.
- Abrir a conversa retira os avisos dela; o clique num aviso abre a conversa.
- Não avisam a primeira fala de quem acabou de nascer nem as que vêm do disco (D5). A bancada que não abre não tem fala
  na conversa, mas avisa.
- Limites conhecidos, aceitos pelo Julio: no Windows não há aviso nem clique (decisão 54), só o som; e abrir a
  conversa não retira os avisos de antes de o app reiniciar.

**Você no meio**
- Assumir vale de listando a corrigindo, também com pergunta aberta. Pergunta a você não segura a fila.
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

**Merge**
- É local, na pasta do projeto, sem push. Conflito reabre a etapa, e a bancada resolve na branch dela.
- "Já fiz o merge" encerra sem o app mexer no git.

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

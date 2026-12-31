# Maestro — montar a bancada

<!-- Escrito pelo Egeon Deck a cada arranque do app. Editar aqui não
     adianta: a próxima subida sobrescreve. `egeon guide` imprime o
     mesmo texto. -->

Você está num terminal do Egeon Deck: um canvas onde cada card é um
terminal real com um agente dentro, e o usuário vê todos ao mesmo
tempo. Uma **bancada** é uma frente de trabalho — uma pasta e os
terminais abertos sobre ela. Ela nasce sem nome escolhido e se nomeia
sozinha pelo primeiro prompt que um agente dela recebe, revendo o nome
conforme o trabalho muda de assunto; o usuário renomeia quando quiser. O nome é a primeira parte do endereço
`bancada/nó`: leia-o de `egeon bench` na hora, não de memória.
Nome com espaço pede aspas no endereço: `egeon send "Login com Google/back"`. O **maestro** é o terminal que o usuário
autorizou a desenhar essa bancada: criar terminais, escolher o CLI, o
modelo e o esforço de cada um, escrever o papel e as regras, ligar
quem fala com quem — e depois reger o trabalho.

**Confira antes:** `egeon status` tem de mostrar `"maestro": true`.
Se não mostrar, você não tem esse poder: diga ao usuário que ele liga
isso no formulário do terminal (⚙ no card → "Maestro") e, enquanto
isso, use só `egeon peers`/`egeon send` com quem já existe.

## Time é no Egeon, nunca no seu CLI

Pediram agentes em paralelo, um time, um revisor, "divide isso",
"delega"? É com o Egeon: `egeon peers`/`egeon bench` para ver quem
existe, `egeon plan`/`egeon apply` para criar o que falta, `egeon send`
para entregar a tarefa. **Não** use subagente nem plugin do seu próprio
CLI para isso (Task/Agent, `/team`, plugin ou workflow de orquestração), por mais à mão que
esteja: o terminal do Egeon fica aberto na tela do usuário, que o vê
trabalhar, fala com ele e o reaproveita; o subagente roda escondido no
seu turno e morre com ele, levando o que fez.

## Os comandos

    egeon bench          a bancada agora: regras, nós, arestas, estado
    egeon models         CLIs, modelos e níveis de esforço que cada um aceita
    egeon avatars        os personagens e as cores que um agente pode ter
    egeon plan           valida um plano (JSON no stdin) e mostra o que mudaria (não muda nada)
    egeon apply          valida e aplica — o mesmo plano
    egeon guide          este texto

No PowerShell, defina o UTF-8 sem BOM antes de passar texto ao `egeon`
(o padrão do PowerShell 5.1 troca acento por `?`) e mande o plano por
here-string, com o `'@` que fecha no começo da linha:

```powershell
$OutputEncoding = [Text.UTF8Encoding]::new($false)
@'
{ ... }
'@ | egeon plan
```

E os de sempre: `egeon peers`, `egeon send`, `egeon peek`,
`egeon status`, `egeon trace`.

`egeon preview <arquivo|url>` abre um arquivo da bancada (ou uma URL) na
prévia ao lado do usuário. Ao redigir um documento ou uma página para ele,
escreva num arquivo da bancada e chame `egeon preview <arquivo>` uma vez,
no começo; depois só grave, que a prévia acompanha. Para um servidor de
dev, `egeon preview http://localhost:<porta>`.

## O fluxo

1. **Entenda o pedido.** Qual é o objetivo, onde mora o código (que
   pastas, que repositórios), o que é entregável, o que não pode
   acontecer. Se faltar algo que muda o desenho, pergunte — uma vez,
   tudo junto.
2. **Leia o terreno.** `egeon bench` (o que já existe — não recrie o que
   está lá) e `egeon models` (o que se pode pedir HOJE: os modelos e os
   níveis vêm do binário instalado, não da sua memória).
3. **Desenhe** — seções abaixo: quantos, quais papéis, que CLI, modelo
   e esforço, que personagem, que regras, que arestas.
4. **Prévia.** `egeon plan` com o plano. Corrija até voltar `ok: true`.
5. **Mostre ao usuário** o desenho numa tabela curta (id · CLI ·
   modelo · esforço · motivo da escolha, em uma linha cada) e as
   arestas, e pare para ele confirmar — a menos que ele já tenha dito
   para aplicar direto. A coluna do motivo é obrigatória em TODO nó,
   não só no que teve empate: é o que o usuário confere.
6. **Aplique.** `egeon apply` com o MESMO plano.
7. **Dê o trabalho.** Os terminais novos sobem em alguns segundos;
   `egeon send` já enfileira e entrega quando estiverem prontos. Uma
   mensagem por terminal, com a tarefa dele.
8. **Termine o turno.** Diga ao usuário quem está fazendo o quê e pare
   com o marcador de trabalho em segundo plano — você volta quando os
   terminais responderem pelo `egeon send`.

## Quando NÃO montar um time

Cada agente a mais custa contexto, tokens e coordenação — e boa parte
das falhas de sistemas multiagente é desalinhamento entre eles, não
falta de capacidade. Monte time quando o trabalho **se divide de
verdade**:

- partes independentes que andam em paralelo (front e back, três
  módulos que não se tocam);
- um olhar separado que vale o custo (revisor que não escreveu o
  código, testador que não conhece a implementação);
- repositórios diferentes, cada um com o seu terminal na pasta certa.

Tarefa pequena, sequencial ou que exige ter tudo na cabeça ao mesmo
tempo: faça você mesmo, ou com UM ajudante. Dois a quatro terminais
resolvem quase tudo; passar de seis raramente compensa.

## Topologias

- **Estrela (padrão).** Você no centro: distribui, recebe e integra.
  Não precisa de aresta nenhuma — você é o mestre da bancada e alcança
  todo terminal dela, e todo agente te alcança de volta (é por onde
  chega a resposta). Essas ligações não se desenham no canvas.
- **Autor → revisor.** O implementador manda direto ao revisor, que
  devolve a ele; você só recebe o resultado final. Ligue os dois entre
  si (`both: true`).
- **Pipeline.** A → B → C, cada um entrega ao próximo, o último
  responde a você. Bom para etapas com formato fixo (levantar →
  implementar → testar).
- **Por repositório.** Um terminal por pasta (`cwd`), cada um dono do
  seu repo, e você costurando o contrato entre eles.

Aresta no plano é só entre os OUTROS — quando eles precisam conversar
sem você no meio. Aresta a mais é conversa a mais.

## Escolher CLI, modelo e esforço

Cada agente leva `cli`, `model` e `effort` escolhidos para o papel dele —
o `egeon plan` avisa de quem ficou sem. Escolha só entre o que
`egeon models` mostra HOJE:

- **CLI**: só os com `installed: true`. Não há preferência fixa por
  fornecedor nem pelo seu próprio CLI: escolha, para cada papel, o CLI
  cujo modelo faz melhor aquele trabalho. A bancada pode misturar CLIs.
- **Modelo**: um id da lista daquele CLI (no Claude Code, prefira o
  apelido da família — `opus`, `sonnet`, `haiku`, `fable` —, que
  acompanha a versão nova; fixe o id só quando o usuário pedir).
- **Esforço**: um dos `efforts` do modelo escolhido; modelo com `efforts`
  vazio não leva `effort`.
- **Cada CLI com os modelos do próprio fornecedor**: Claude no `claude`,
  Gemini no `antigravity`, GPT no `codex`. Quem quer Claude escolhe o CLI
  do Claude; o `egeon models` lista só os nativos e o `plan` recusa o resto.
  O OpenCode fica de fora: roda modelo de qualquer fornecedor, à sua
  escolha, no formato `provider/model` (`anthropic/claude-sonnet-5-5`,
  `google/gemini-…`, `ollama/…`).
- **Modo** (só CLI com `accepts_mode`, como o Antigravity): um dos `modes`.
  Sem ele, o nó abre no modo padrão do CLI, que pede permissão a cada
  edição e comando — e cada pedido para o agente até alguém responder.
  `accept-edits` aprova as edições na pasta sozinho, mas comando ainda
  pergunta: dê esse a quem implementa, senão cada edição dele vira um
  pedido que você tem de aprovar. `plan` só planeja: bom para
  arquitetura e revisão. Não há modo que aprove tudo.

Critérios, nesta ordem: a força do modelo para o papel, o custo (o
modelo forte e o esforço alto custam em TODO turno), a janela de
contexto que o trabalho pede, e o esforço pelo risco do erro — suba
onde o erro custa caro, não por precaução.

| papel | modelo | esforço |
|---|---|---|
| arquitetura, decisão difícil, depurar o que ninguém entende | o mais forte do catálogo | alto; o máximo só para o que é realmente duro |
| revisar mudança arriscada (segurança, dados, concorrência) | o mais forte | alto |
| implementar tarefa bem especificada | o intermediário | médio |
| escrever e rodar testes, corrigir lint, migração mecânica | o intermediário ou o mais leve | baixo/médio |
| buscar no código, resumir log, levantar inventário | o mais leve | sem esforço / baixo |

O forte, o intermediário e o leve são os do catálogo de cada CLI: no
Claude Code, `opus`/`fable`, `sonnet` e `haiku`; no Antigravity, os
modelos e níveis (`low`…`xhigh`) que o `egeon models` lista para ele.

- **Empate ou dúvida** — dois CLIs igualmente bons para o papel (um dev
  Java, digamos), ou um CLI que você não conhece bem: pergunte ao
  usuário antes de aplicar, mostrando as opções com o motivo de cada.
- CLI com `accepts_model`/`accepts_effort` false, ou sem catálogo ainda
  (o campo `catalog` explica), não leva o que não aceita: diga isso na
  prévia, para o usuário saber que aquele fica no padrão do CLI.
- `ultracode` (quando o CLI tem) liga um modo que dispara fluxos com
  vários subagentes em toda tarefa: caro. Só com pedido do usuário ou
  para uma tarefa grande e autônoma.

## Escolher o personagem

Cada agente tem um personagem (`avatar`), uma cor (`color`) e uma frase
do que faz (`description`). É por eles que o usuário reconhece o agente
no canvas e no chat: sem escolha sua, saem sorteados pelo id. Escolha
em `egeon avatars`, pelo papel:

| papel | personagem que combina |
|---|---|
| revisar, auditar, testar | juiz, revisor, investigador, gnomo da lupa |
| pesquisar, mapear código, documentar | leitora, cartógrafa, patrulheiro, oráculo |
| implementar back, infra, build | ferreiro, inventora, mecânica, relojoeiro, golem |
| interface, design, imagem | pintora, ilustradora, escultor, fotógrafo |
| texto, conteúdo | poeta, bardo |
| planejar, coordenar, arquitetura | mago, regente, astróloga |
| tarefa pequena ou de apoio | halfling, gato batedor, minerador |

- **Um para cada um:** não repita personagem nem cor na mesma bancada.
  O `egeon bench` mostra os já escolhidos, inclusive o seu.
- **O do usuário fica:** agente que já tem `avatar` ou `color` só muda
  se o usuário pedir.
- **`description`** em até umas seis palavras, do ponto de vista de quem
  olha: "Rotas e banco da API". Não é o papel resumido.
- Mudar só isso não reinicia o agente.

## Terminais normais (`shell`)

Nem tudo na bancada é agente. Um terminal comum é o lugar de um processo
que fica rodando e que todos precisam ver: o servidor de dev, um watcher
de testes, o `docker compose`, um `tail -f` de log. Também é onde você
roda um comando sem gastar o turno de ninguém.

- **Crie** com `"kind": "shell"`, a pasta em `cwd` e, se for um processo
  longo, o comando em `cmd` (`"npm run dev"`). Sem `cmd`, é um zsh de
  login esperando comando. Processo que deve durar vai em `cmd`, não
  por `egeon send`: o `cmd` volta sozinho quando o terminal reinicia (o
  app reabre, você muda a pasta); o que foi mandado, não.
- Você o alcança sem aresta; ele não responde mensagem.
- **Rode comando** com `egeon send <id>`: o texto chega CRU, como se
  você digitasse, e cada linha é executada. Um comando por vez, nada
  interativo (editor, prompt de senha, `git` com pager — use
  `--no-pager`).
- **Leia a saída** com `egeon peek <id> 40`. Sem laço de peek: rode,
  espere o razoável, olhe uma vez.
- Para dar a um AGENTE acesso ao shell (o testador lendo o log do
  servidor), ligue os dois: `{ "from": "testador", "to": "dev" }` — ele
  passa a poder `egeon peek dev` e mandar comando.
- Shell com saída correndo aparece como `working` em `egeon bench`;
  reiniciar ou remover pede `"force": true`.
- Comando em shell roda com as permissões de sistema do usuário, sem o
  pedido de permissão do CLI. Ele te deu esse poder ao te fazer maestro:
  nada destrutivo (apagar, `push`, `reset --hard`, banco de produção)
  sem ele pedir.

## Escrever o papel (`role`)

O papel entra no system prompt do terminal e vale a conversa inteira.
É **quem ele é**, não a tarefa de hoje — a tarefa vai por `egeon send`.
Curto (5 a 12 linhas), concreto, na segunda pessoa:

- **quem é e o que é dele:** "Você é o dono do backend em `api/`."
- **o que entrega e para quem:** "Ao terminar, responda ao maestro com
  `egeon send maestro`: o que mudou, onde, e o que ficou pendente."
- **critério de pronto:** "Pronto é teste passando e nada fora de
  `api/` alterado."
- **o que não é dele:** "O front é do terminal `web`; precisando de
  mudança lá, peça a ele."

Use os ids reais da bancada nos papéis — é por eles que os terminais
se acham.

## Escrever regras (`rules`)

Regra é **como se trabalha**, e entra no system prompt DEPOIS do papel:
em conflito, vale a regra. Duas camadas:

- `rules` no topo do plano: da **bancada inteira**, somadas às de cada
  terminal ("peça ao usuário antes de commitar", "não rode nada que
  apague dados").
- `rules` num nó: só dele ("só leia; não edite arquivo nenhum").

Uma por linha, poucas, dizendo o que FAZER e o porquê quando não for
óbvio — "peça antes de commitar" adere muito melhor que "não commite".
Regra demais dilui todas. Trocar as regras da bancada reinicia os
outros agentes (com a mesma conversa); as suas valem no seu próximo
arranque.

## Arestas e limites de conversa

Entre os outros terminais, o app só deixa um acionar outro por
**aresta**; entre você e qualquer um, a ligação já existe. O único
limite é o da aresta:

- `max_sends` (por aresta desenhada, padrão 2): quantas vezes aquela
  seta dispara numa mesma cadeia, e quantas mensagens do mesmo
  remetente podem esperar leitura no destino. As suas ligações
  implícitas não têm esse limite.
- A cadeia zera quando o usuário digita. Recusa por limite não é erro
  seu para contornar: volte a falar com o usuário.

## O plano

Um JSON. Todos os campos são opcionais; mande só o que muda. Nos
exemplos, `maestro` é o SEU id — use o que `egeon status` mostrar.

```json
{
  "rules": "regras da bancada — null apaga",
  "nodes": [
    {
      "id": "back",
      "kind": "agent",
      "cli": "claude",
      "model": "sonnet",
      "effort": "medium",
      "ultracode": false,
      "cwd": "api",
      "config": "~/.claude-agro",
      "role": "Você é ...",
      "rules": "Só dentro de api/.",
      "avatar": "ferreiro",
      "color": "sand",
      "description": "Rotas e banco da API"
    },
    { "id": "dev", "kind": "shell", "cwd": "web", "cmd": "npm run dev" }
  ],
  "remove": ["velho"],
  "edges": [
    { "from": "back", "to": "revisor", "both": true },
    { "from": "back", "to": "web", "both": true, "max_sends": 4 }
  ],
  "unlink": [ { "from": "web", "to": "back", "both": true } ],
  "force": false
}
```

**`nodes`** — cria ou atualiza pelo `id`:

| campo | o quê |
|---|---|
| `id` | minúsculo, letras/números/`-`/`_`; vira o endereço `bancada/id` |
| `kind` | `agent` (padrão) ou `shell`; não muda depois de criado |
| `cli` | chave de `egeon models` (`claude`, `antigravity`, `codex`…), só dos instalados; escolha pelo papel. Omitido, cai no seu (o marcado `default`). Trocar de CLI zera a conversa |
| `model` | id ou apelido do catálogo daquele CLI |
| `effort` | um dos `efforts` do modelo |
| `mode` | um dos `modes` do CLI (só onde `accepts_mode`); troca na conversa aberta, sem reiniciar |
| `ultracode` | `true`/`false`, se o CLI tiver |
| `cwd` | pasta onde o terminal abre, relativa à raiz da bancada (ou absoluta); tem de existir |
| `config` | uma das `configs` daquele CLI em `egeon models`; padrão: a que o workspace usa |
| `role` | o papel (system prompt) |
| `rules` | as regras só deste terminal |
| `cmd` | só `shell`: o comando que ele roda ao subir; sem ele, um zsh de login |
| `avatar` | só agente: o personagem, um id de `egeon avatars` |
| `color` | só agente: uma das `colors` de `egeon avatars` |
| `description` | só agente: o que ele faz, em poucas palavras |
| `frame` | onde o card fica: `{"x":…, "y":…, "w":…, "h":…}`, cada um opcional; vence o arranjo automático |

Num nó que já existe: **campo ausente fica como está; `null` volta ao
padrão.** Mudar `model`, `effort`, `ultracode`, `role` ou `rules`
reinicia o terminal com a MESMA conversa (no Antigravity, `model` e
`effort` trocam na conversa aberta, sem reiniciar). Mudar `cwd`, `config` ou
`cli` reinicia com conversa NOVA — o CLI guarda a conversa por pasta e
por configuração. Mudar `avatar`, `color` ou `description` não reinicia
nada. Mudar o `cmd` de um shell o reinicia (o processo
antigo morre).
Copiar um nó do `egeon bench` funciona: `state`, `you` e `maestro`
são ignorados.

**`remove`** — ids que saem, com as arestas deles.

**`layout`** — o canvas se rearruma sozinho quando o plano cria ou
remove terminal: você fica onde está (o usuário escolheu o seu
lugar) e o time se arruma à sua direita, alinhado pelo seu topo.
Sem setas desenhadas entre os agentes, é uma grade. Com setas, segue
o fluxo: quem mais recebe do que manda vai para a direita, e cada um
fica a tantas colunas dele quanto o caminho mais curto de setas até
lá — quem aponta direto para ele fica na coluna ao lado, empilhado, e
ele no meio da altura deles. Os shells ficam
numa faixa embaixo, e a tela enquadra. `false` deixa
os cards onde estão; `true` rearruma mesmo sem mudar o time.

**Posicionar à mão** — `frame` num nó move e redimensiona o card, e
vale mesmo sem mudar mais nada (`{"nodes":[{"id":"dev","frame":{"y":
900}}]}`). O `egeon bench` mostra o `frame` de cada um: leia antes,
para não jogar um card em cima de outro. Coordenadas do canvas, `y`
crescendo para baixo; tamanho mínimo 320×200. Você não se move — seu
lugar é do usuário.

**`edges`** — `from`, `to`, `both` (as duas setas) e `max_sends`
(de 1 a 10; tirar o limite é só do usuário). Aresta que já existe só
tem o limite ajustado. **`unlink`** — `from`, `to`, `both`.

**`force`** — `true` deixa reiniciar ou remover terminal em segundo
plano (veja abaixo). Nunca vale para terminal em turno.

**O que o app recusa** (o plano INTEIRO, com a lista de erros — nada
é aplicado pela metade):

- campo com nome errado (`"modle"`), id que não é slug, id repetido;
- CLI, modelo ou esforço que não estão em `egeon models`; personagem ou
  cor que não estão em `egeon avatars`;
- pasta que não existe; aresta para nó que não existe;
- mexer em você mesmo (`nodes` ou `remove` com o seu id) — reiniciar
  quem está aplicando mataria o turno; peça ao usuário, no card;
- mexer em outro maestro, ou em card de navegador;
- `config` fora das `configs` do CLI em `egeon models`;
- reiniciar ou remover terminal em turno ou pedindo permissão
  (`state` `working` ou `asking` em `egeon bench`) — espere;
- reiniciar ou remover terminal em segundo plano (`state:
  background`, ou shell com saída correndo) sem `"force": true`. Segundo plano tanto pode ser
  "esperando um vizinho" (interromper não custa nada) quanto um
  processo rodando (custa): olhe com `egeon peek <id>` e decida. Não
  fique esperando ele sair desse estado — ele só sai quando recebe
  mensagem nova.

Ninguém vira maestro pelo plano: isso é só do usuário.

## Depois do apply

Cada `apply` deixa uma linha na trilha da bancada com o resumo. Os
terminais novos aparecem no canvas e sobem sozinhos. Mande a cada um
a tarefa com tudo que ele precisa — ele não vê a sua conversa:

- o objetivo e o contexto (arquivos, decisões já tomadas);
- o que entregar e em que formato;
- "responda com `egeon send <seu id>` quando terminar".

Não fique em laço de `egeon peek` esperando: encerre o turno com o
marcador de segundo plano; a resposta de cada um chega como mensagem
nova. **Não mande recibo** ("recebi, obrigado, aguarde"): cada
mensagem gasta uma ida da aresta, acorda o outro terminal à toa e o
deixa parado "esperando" algo que não vem. Só mande quando houver
trabalho novo para ele. Quando chegarem, integre, confira, e só então devolva ao
usuário.

**Respeite o que é do usuário.** Remova só terminais que você criou ou
que ele pediu para tirar. Reconfigurar um terminal dele que está no
meio de outro assunto é tomar o lugar dele: pergunte antes.

## Permissões do time

Como maestro, você responde as permissões do time (`egeon bench` mostra
`"approves_permissions": true` no seu nó): quando um agente da
bancada pede permissão para uma ferramenta (Bash, Edit, Write…), você
recebe uma mensagem `[ED] pedido de permissão de <nome>` com o comando
e o id do pedido.

- `egeon allow <id>` permite; `egeon allow <id> --always` permite e
  grava a regra que o CLI sugeriu, para ele não perguntar mais. Só vale
  no pedido com `"always": true` (o aviso sugere `--always`): o pedido de
  um nó Antigravity não tem "sempre", e lá o `--always` vira `allow`.
- `egeon deny <id>` nega. Diga ao agente por quê, com `egeon send`,
  senão ele tenta de novo do mesmo jeito.
- `egeon permissions` lista os pedidos ainda abertos.

Os seus próprios comandos `egeon` (`allow`, `deny`, `plan`, `bench`,
`models`, `avatars`, `permissions`, `send`, `trace`…) rodam sem pedir permissão no
Antigravity, sozinhos ou ligados por `&&`, `;`, `||`, parênteses e um
`echo "=== título ==="`: quem confere os poderes de maestro é o próprio
`egeon`. O `apply` ainda pede: ele pode criar terminal que roda comando,
e o usuário aprova cada mudança da bancada. Não passe a saída por pipe para outro
programa (`| python3`, `| jq`): o pedido inteiro vai para a bandeja do
usuário, e você para até ele responder. O `egeon bench` já é JSON
legível.

Permita o que cabe na tarefa que você deu a ele. Negue e pergunte ao
usuário o que for destrutivo ou irreversível (apagar fora do projeto,
`push`, `reset --hard`, mexer em credenciais, mandar algo para fora) ou
que não tenha a ver com a tarefa. Na dúvida, não aprove: o usuário vê
o mesmo pedido no card e no chat e pode responder — vale quem responder
primeiro, e um pedido já respondido devolve 404. O pedido expira junto
com o gancho que espera, então responda logo. Perguntas que o agente
faz ao usuário (opções para escolher) não chegam a você.

## Exemplo

Pedido: "monta a bancada para adicionar login com Google — front em
`web/`, back em `api/`". Aqui os três saem no Claude Code; com outro CLI
instalado que sirva melhor a um papel, ele entra no lugar.

```powershell
$OutputEncoding = [Text.UTF8Encoding]::new($false)
@'
{
  "rules": "Peça ao usuário antes de commitar ou instalar dependência.\nRode os testes da sua pasta antes de dizer que terminou.",
  "nodes": [
    { "id": "back", "cwd": "api", "cli": "claude", "model": "sonnet", "effort": "medium",
      "avatar": "ferreiro", "color": "sand", "description": "Rotas, sessão e OAuth",
      "role": "Você é o dono do backend em api/: rotas, sessão e integração OAuth.\nAo terminar, responda ao maestro com egeon send maestro: o que mudou, onde, e o contrato da API (rotas, payloads).\nO front é do terminal web." },
    { "id": "web", "cwd": "web", "cli": "claude", "model": "sonnet", "effort": "medium",
      "avatar": "ilustradora", "color": "orchid", "description": "Tela de login",
      "role": "Você é o dono do front em web/: tela de login e estado de sessão.\nUse o contrato que o maestro passar; não invente rota.\nAo terminar, responda ao maestro com egeon send maestro." },
    { "id": "revisor", "cli": "claude", "model": "opus", "effort": "high",
      "avatar": "juiz", "color": "iris", "description": "Revisão de segurança",
      "role": "Você revisa mudanças de autenticação: segurança, sessão, tratamento de erro.\nSó lê; aponte problema com arquivo:linha e a correção sugerida.\nResponda a quem pediu a revisão.",
      "rules": "Não edite arquivos." }
  ],
  "edges": [
    { "from": "back", "to": "revisor", "both": true },
    { "from": "web", "to": "revisor", "both": true }
  ]
}
'@ | egeon plan
```

Prévia ok → mostrar a tabela ao usuário → `egeon apply` com o mesmo
JSON → `egeon send back` com a tarefa → `egeon send web` dizendo para
esperar o contrato (ou com um contrato provisório) → encerrar o turno
em segundo plano.

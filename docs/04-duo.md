# Duo: um assistente acima das bancadas

> **Revisto em 2026-12-29:** onde houver conflito, vale [`duo/proposta.md`](duo/proposta.md).

**Estado:** proposta (2026-12-23). Nada aqui está decidido nem implementado.
Nesta versão o Duo deixou de só levar recados: ganhou ferramentas próprias (MCP)
e rotinas, a pedido do Julio.

**Telas:** [Egeon — Duo, no Claude Design](https://claude.ai/artifact/8BxDXMzTH6EsHfCsafAgCw).
A primeira é clicável. Os dados dela são inventados.

## A ideia em uma frase

Um chat único, fora das bancadas, que sabe **em que pé está** cada uma, leva
recados, usa **as ferramentas que você ligar para ele** e roda **rotinas**. Ele
não tem terminal, não lê arquivos do computador nem a conversa das bancadas.

## Feature, não outro app

**Decidido pelo Julio (2026-12-23):** o Duo é uma feature do Egeon, num módulo
separado do core, com janela própria como opção.

- **Não é outro app:** quadro, trilha, entrega, permissões e consumo já vivem no
  core. Fora dele, o Duo dependeria do Egeon instalado e viveria em sincronia.
- **Não é uma variação:** seriam dois Egeons para manter.
- **O módulo `duo` usa as bancadas; elas não sabem que ele existe.** É o que deixa
  aberta a porta de virar produto à parte um dia.
- **Coluna, janela, celular, Telegram e voz são telas** do mesmo Duo. Só o celular
  é um app à parte.

O mapa das peças e a janela clicável, com tudo junto, estão na página "Desenho
completo" do protótipo.

## A regra que organiza tudo

**O modelo pensa e consulta. O que muda algo passa pelo core, e por você.**

| Quem | Faz |
|---|---|
| Modelo (o CLI instalado) | entende o pedido, consulta as ferramentas livres, propõe recado, ação ou rotina |
| Core (Rust) | monta o quadro, guarda ferramentas e rotinas, segura cada ação até o seu sim, envia e acompanha |

O modelo roda quando **você** escreve ou quando uma **rotina** sua chega na hora.
Resposta de bancada não o acorda. Assim não há laço de agente acordando agente.

**Em rascunho:** o Duo tocando várias bancadas num mesmo trabalho, com uma exceção
a essa regra, e as nove funções que faltavam. Está em
[`07-duo-rascunhos.md`](07-duo-rascunhos.md).

## Um tradutor, só que com mais coisa

A base é traduzir nos dois sentidos: o que você diz vira recado para a bancada
certa, e o que as bancadas fazem vira um resumo para você. Em cima disso:

- **ferramentas** dele (MCP), para consultar e também agir no que está em volta
  do trabalho, como a agenda;
- **rotinas**, que rodam na hora marcada;
- **abrir bancada** quando nenhuma cuida do assunto.

Tudo no mesmo chat. O projeto em si continua sendo só das bancadas.

## O trabalho é sempre das bancadas

O Duo **nunca mexe no projeto por conta própria**. Código, commit, PR, issue,
deploy, banco: tudo vira recado para uma bancada, que faz com as ferramentas e
regras dela.

| Você pede | Quem faz |
|---|---|
| "corrige o mapa", "fecha essa issue", "sobe em homologação" | uma bancada, por recado |
| "como está o app de entregas?" | o Duo, lendo o quadro; se faltar detalhe, pergunta à bancada |
| "marca meia hora amanhã", "o que tenho hoje?" | o Duo, com a ferramenta dele |

As ferramentas do Duo servem para o que está **em volta** do trabalho: a sua
agenda, e consultar de onde vêm os pedidos. Ferramenta que toca o projeto, como o
GitHub, entra **só para consulta**.

**Nenhuma bancada cuida do assunto?** Ele propõe abrir uma, com projeto, modelo e
primeiro recado no cartão. Não faz no lugar dela.

## Vários Duos

**Pedido do Julio (2026-12-23): vários, e o que resolve para um resolve para
todos.** Não há código de "vários": há um Duo com um id, e uma lista deles. Com um
só, a lista tem um item.

**Cada projeto tem um Duo só.** É a regra que evita os conflitos: dois Duos não
mandam na mesma bancada, e você não recebe o mesmo aviso duas vezes.

| De cada Duo | De todos |
|---|---|
| nome, rosto, jeito e motor | as bancadas e os projetos |
| projetos de que cuida | quantas bancadas rodam ao mesmo tempo |
| conversa e memória | o total do consumo |
| ferramentas e contas conectadas | a biblioteca de skills |
| rotinas, avisos e o teto delas | |
| pausar e apagar | |

- **O que um sabe, o outro não sabe.** O Duo do trabalho não lê a agenda pessoal.
- **Um Duo só vê e só aciona os seus projetos**, inclusive com `@bancada`. Quem
  confere é o core, não o modelo.
- **Projeto novo** vai para o primeiro Duo. Você troca nos ajustes.
- **Apagar um Duo** passa os projetos dele para o primeiro que restar. Apagou o
  último, volta o convite de criação.
- **Duos não conversam entre si.** Um trabalho que junta projetos de dois Duos pede
  que você passe um projeto para o outro. Fica assim até fazer falta.

No código: uma pasta por Duo, e toda rota e todo evento levam o id **desde a
primeira etapa**, mesmo com um só. Pôr o id depois obrigaria a migrar conversa,
memória e rotinas.

## Como ele é criado

O segundo em diante nasce pelo **+** abaixo dos rostos na barra lateral, com um
passo a mais: de que projetos ele cuida. O primeiro cuida de todos. Enquanto não
existe nenhum, o botão dele na barra
lateral abre um convite. São dois passos numa janela e o resto já no chat:

| Passo | Onde | Obrigatório? |
|---|---|---|
| 1. Nome, rosto e jeito de falar, com uma fala de exemplo | janela | tem padrão: é só Continuar |
| 2. Quem pensa: um CLI instalado, ou nenhum | janela | sim |
| 3. Ferramentas, todas desligadas de início | chat | dá para pular |
| 4. Rotinas, com as paradas e o começo do dia já ligadas | chat | dá para pular |
| 5. A primeira bancada que espera você | chat | |

- **O Duo só nasce se o agente responder** a uma pergunta de teste. Se faltar
  entrar na conta, a janela diz isso e oferece Entrar.
- **Sem agente**, ele nasce com quadro, lembretes e `@bancada`, e pula 3 e 4.
- **Os passos 3 e 4 são cartões prontos do core.** O modelo não decide o que ligar.
- **Cancelar não deixa nada pela metade:** nada é gravado antes do teste passar.
- Tudo muda depois nos ajustes, inclusive nome e rosto.

Como cada pessoa dá o nome que quiser ao seu, "Duo" fica só como o nome da função.

## O que ele enxerga

Uma linha por bancada, montada na hora:

| Campo | De onde vem | Já existe? |
|---|---|---|
| nome, projeto, agentes | modelo da bancada | sim |
| estado (trabalhando, espera você, erro, pronta, parada) | `ActivitySummary` | sim |
| há quanto tempo | `lastEvent` do `clock.json` | sim, na `main` (decisão 106) |
| o que foi feito por último | última entrada da trilha, até 300 caracteres | sim (`last_entry_text`) |

A trilha é a peça que resolve o contexto: cada agente já escreve nela "pedido e
entrega" em uma ou duas linhas. Ela depende de o agente obedecer, então falta
em algumas bancadas. Nesse caso entra o começo da última resposta, sem passos.

O cartão de bancada parada mostra **Pediu**, **Parou em** e **Falta**. Os dois
primeiros saem do "pedido" e da "entrega" da trilha. **O "Falta" não existe
hoje:** a trilha teria de ganhar esse terceiro campo.

**Medido nas suas 26 bancadas:** 215 MB de conversa viram ~5 mil caracteres de
últimas trilhas.

Cada mensagem sua é uma chamada nova, com o painel do momento e as últimas
trocas com o Duo. O contexto não cresce com os dias e o painel nunca é velho.

Resultado de ferramenta também não acumula: a lista de issues vale só para
aquela resposta. O que fica na conversa é o que o Duo disse.

## As ferramentas dele

São servidores MCP **só do Duo**. As bancadas não os recebem, e o Duo não recebe
os delas. Cada ação da ferramenta tem três posições:

| Posição | O que acontece | Exemplo |
|---|---|---|
| Livre | usa sem perguntar | ver eventos, listar issues |
| Pergunta | aparece um cartão com os dados exatos | criar evento |
| Desligado | o modelo nem vê | apagar |

Ferramenta nova entra com tudo em **Pergunta**. O servidor pode dizer quais ações
só leem, e a tela usa isso como sugestão, mas quem libera é você.

Dá para conectar pelo chat ("conecta a minha agenda") ou nos ajustes. O modelo
nunca liga ferramenta nem muda permissão: ele propõe o cartão, você aceita.

**Testado** com Claude Code 2.1.357 e uma agenda falsa, uma vez cada caso:

| Caso | Resultado |
|---|---|
| ver a agenda, ação livre | consultou sem perguntar |
| criar evento, aprovado depois de 20 s | esperou e só então criou |
| criar evento, negado | não criou, e contou que foi negado |
| o que o modelo enxergava | só as duas ações da agenda, sem terminal e sem os seus outros MCPs |

Quem segura é um gancho do CLI, como nas permissões de hoje.

**Falta testar:** entrar numa conta de verdade (`claude mcp login` existe, mas não
usei com este isolamento) e fazer o mesmo no Codex e no OpenCode. Os conectores
da sua conta claude.ai não apareceram no teste, então contas como a Google teriam
de ser conectadas de novo no Duo.

## As rotinas

Uma rotina tem **quando**, **o que consulta**, **o que entrega** e **o que fazer
sem assunto** (o padrão é ficar quieta). Você pede em português, o Duo mostra o
cartão preenchido e você cria.

- **O relógio é do core.** O modelo só roda na hora marcada.
- **O lembrete das paradas vira a primeira rotina**, já pronta e sem modelo.
- **Ninguém olhando:** ela consulta o que é livre. O que pede sim vira cartão e
  espera. Aprovou depois, o core só deixa passar aqueles mesmos dados.
- **Egeon fechado, ela não roda.** Ao abrir, a que perdeu a hora no mesmo dia
  roda uma vez.
- **Gasta o limite do seu plano** se usar o modelo. Os ajustes mostram a última
  vez e o que ela entregou.

## A memória sobre você

Um texto só, de até 1.500 letras, com o que vale em qualquer conversa: horários,
jeito de responder, apelidos das bancadas. Entra em toda chamada, por isso o teto.

- **Você manda nele:** lê, corrige e apaga nos ajustes.
- **O Duo só sugere.** Quando você diz algo que vale para depois, aparece um cartão
  com a frase exata. Sem o seu sim, nada é guardado. Dá para desligar a sugestão.
- **É diferente da trilha**, que guarda o trabalho de cada bancada.
- **Texto de ferramenta não vira memória sozinho:** um e-mail com ordem escondida
  teria de passar pelo mesmo cartão.

## Pausar e apagar

| | O que para ou some | O que fica |
|---|---|---|
| **Pausar tudo** | rotinas, lembretes, avisos e respostas do Duo, até você retomar | bancadas trabalhando, quadro e `@bancada` |
| **Apagar** | a conversa com ele, a memória, as rotinas e o acesso às ferramentas; não dá para desfazer | bancadas, as conversas delas e os projetos |

Pausado, o chat diz isso e tem o botão Retomar. Rotina que perdeu a hora durante a
pausa não roda depois. Apagado, a tela volta ao convite de criação.

## O risco novo

Antes o Duo só lia o que você e os seus agentes escreviam. Com e-mail e issue,
passa a ler **texto de estranhos**, que pode trazer uma ordem escondida para ele.
Por isso:

- recado para bancada que o modelo escreveu **sempre** vira cartão, sem opção de
  liberar;
- ele continua sem terminal e sem arquivos;
- o cartão mostra os dados que vão sair, não um resumo do modelo.

Isso reduz o risco, não zera. Uma ação que você puser em **Livre** pode ser usada
por um texto desses. Livre deve ser só para consulta.

## O teste dos recados

Seis bancadas reais, `claude -p` com `--tools ""`, sem nada ser enviado a elas:

| Você diz | Haiku e Sonnet |
|---|---|
| "o que tá parado e o que eu devia olhar primeiro?" | listaram as bancadas e deram uma ordem |
| "fala pros widgets seguirem e pergunta pro login se dá pra fechar hoje" | dois recados, cada um na bancada certa |
| "manda a feature parar e commitar" (há duas) | não agiram e perguntaram qual |

De 2 a 5 s por mensagem, ~1,7 mil tokens de entrada, de US$ 0,0005 a 0,013
(valor que o CLI informa). É uma rodada de cada frase: mostra que é viável, não
mede taxa de acerto.

**O que deu errado:** os dois disseram "Mandei" sem nada ter saído. Por isso
quem diz "enviado", "lido" e "respondeu" é o core, no cartão, nunca o modelo.

## Como um recado anda

1. O modelo devolve bancada e texto. O core confere se a bancada existe.
2. O destino é o **maestro** da bancada. Sem maestro, o único agente. Com
   vários e nenhum maestro, o Duo pergunta.
3. Aparece um cartão com o destino e o texto exato: Enviar, Editar ou Descartar.
   Texto reescrito por modelo **nunca** sai sem isso, e não há como desligar.
4. O recado entra como **seu**, então as regras de aviso de hoje seguem valendo.
5. No fim do turno, a bancada responde na conversa, em uma linha, com Abrir.

**Atalho sem modelo:** `@bancada texto` vai na hora, como você escreveu. Não há
reescrita nem cartão, e funciona mesmo com o CLI no limite de uso. A ideia já
estava na sua "Central de bancadas", de outubro.

Três cuidados que vêm do código atual:

- **Pergunta aberta.** Uma mensagem sua digitada num terminal que está
  perguntando vira resposta da pergunta. O recado do Duo tem de entrar pelo
  caminho da fila (`dispatch_queued`), que espera. Responder à pergunta é outro
  gesto, com as opções em botões no cartão.
- **Agente suspenso** (decisão 108) acorda sozinho com a mensagem.
- **Bancada fechada** não tem alvo. O cartão oferece "Abrir e enviar".

## Os lembretes

Regras fixas do core, sem modelo:

| Situação | Quando aparece |
|---|---|
| espera você (pergunta, permissão) ou erro | na hora, se a bancada não está na tela |
| terminou | só muda o quadro, sem aviso |
| parada há mais de um dia | uma vez por dia, às 9:00, tudo junto |

O cartão de parada tem **Continuar**, **Amanhã** e **Não lembrar**. O último é
necessário: o app sabe que a bancada parou, mas não se ela acabou. Depois de três
dias sem resposta, o lembrete para sozinho e a bancada fica só no quadro.

Por que assim:

- [Fitz e outros, 2019](https://doi.org/10.1016/j.chb.2019.07.016) (237
  pessoas): com notificações agrupadas três vezes ao dia, as pessoas relataram
  mais atenção e menos estresse. Sem nenhuma, tiveram mais ansiedade. O estudo é de celular,
  não de agentes; o horário único é adaptação minha.
- [DeLine e Parnin, 2010](https://www.microsoft.com/en-us/research/publication/evaluating-cues-for-resuming-interrupted-programming-tasks/):
  quem retomou uma tarefa de código com pistas automáticas do que tinha feito
  teve o dobro de sucesso de quem só tinha as próprias anotações. Por isso o
  lembrete diz onde parou, e não só que parou.

## O motor

Um processo por mensagem ou rotina, sem terminal, pelo driver de pipes que o
Antigravity já usa. Um perfil por CLI diz como chamar, como tirar terminal e
arquivos, e como entregar só as ferramentas do Duo.

- **Claude Code:** gasta o limite do seu plano, como o uso normal
  ([regra atual](https://support.claude.com/en/articles/15036540-use-the-claude-agent-sdk-with-your-claude-plan);
  a mudança anunciada para junho foi suspensa e pode voltar). Testado, com `--tools ""`, `--strict-mcp-config` e
  `--setting-sources ""`.
- **Antigravity, Codex, OpenCode:** falta medir como cada um roda sem
  terminal e segura uma ação. CLI que não consiga fica fora da lista de motores.

Tirar o terminal também é segurança. Quem chama o socket de fora de um
terminal é tratado como você, sem guardas. Um Duo com shell teria o seu poder
em todas as bancadas, lendo textos que outros agentes escreveram.

## O que existe lá fora

Doze produtos comparados em [`05-duo-benchmark.md`](05-duo-benchmark.md). O
resumo: o Claude Duet e os dots da OpenAI já fazem isto, cada um só com os
próprios agentes. O espaço do Egeon é juntar marcas diferentes em times, com um
assistente que não tem terminal e que mostra o texto exato antes de enviar.

Função por função, com o Egeon de hoje e o Duo em colunas separadas:
[`06-duo-de-para.md`](06-duo-de-para.md).

## Alternativa descartada

**Uma "bancada mestra" com um agente comum e acesso a todas.** É mais rápida de
fazer, mas ele teria shell e leitura de arquivos, a conversa cresceria até
compactar, e "não olhe os detalhes" seria só um pedido no prompt.

## Etapas

Cada uma serve sozinha. As nove faltas estão incluídas, em negrito:

1. **Quadro, lembretes e respostas**, sem modelo, já com o id do Duo em tudo: as
   bancadas com estado e última trilha, e permissões e perguntas respondidas dali.
   Já resolve "tenho 4 bancadas, algumas paradas".
2. `@bancada`, ainda sem modelo, com **anexo** e **busca**.
3. Conversa livre: motor Claude Code, cartão de conferência, memória, **consumo**,
   pausar e apagar.
4. Trabalhos com várias bancadas, com **voltar atrás**. Abrir bancada pelo chat.
5. Mais de um Duo: o **+**, os projetos de cada um e a janela própria.
6. Ferramentas, com Livre, Pergunta e Desligado.
7. Rotinas por hora e por **evento de fora**, com teto.
8. **Janela fechada** e, em cima dela, **Telegram**.
9. **Conversa falada**, **celular** e outros motores.

As ferramentas vêm antes das rotinas porque quase toda rotina útil consulta alguma.
A janela fechada vem antes do Telegram porque, sem ela, ele só responde com o
Egeon aberto.

**O desenho assume três respostas que faltam confirmar:** cada projeto com um Duo
só, um "Executar" para o plano inteiro, e a janela fechada como opção desligada de
início.

O [app mobile](../ROADMAP.md) do roadmap poderia usar a mesma tela.

## O que falta você decidir

1. **Construir ou testar o Duet antes?** Com MCP e rotinas o Duo disputa de
   frente com ele, que já tem os dois. Recomendo usá-lo por uma semana enquanto a
   etapa 1 anda. O que o Duo tem a mais são as bancadas de várias marcas.
2. **Onde ele abre primeiro?** Recomendo a coluna ao lado da bancada, com o botão
   que a solta em janela própria.
3. **A trilha ganha o campo "falta"?** Recomendo sim. Sem ele, o lembrete diz
   onde parou, mas não o que falta.
4. **O nome da função.** Cada um batiza o seu, mas "Duo" na divulgação ainda fica
   perto demais de "Claude Duet". Recomendo trocar antes de aparecer em público.
5. **Quais duas ferramentas primeiro?** Elas definem o que testar na etapa 6.
   Recomendo agenda e GitHub, este só para consulta.

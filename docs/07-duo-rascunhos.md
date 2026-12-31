# Duo: rascunhos do que faltava

> **Revisto em 2026-12-29:** onde houver conflito, vale [`duo/proposta.md`](duo/proposta.md).

**Estado:** rascunho (2026-12-23). Nada decidido nem construído. As telas estão no
[protótipo do Duo](https://claude.ai/artifact/8BxDXMzTH6EsHfCsafAgCw), página
"Rascunhos", com dados inventados.

## A ideia: o Duo executa bancadas

Cada Duo é **um agente só**. No lugar de subagentes, ele executa **bancadas**, e
cada bancada já é um time. Você pode ter **vários Duos**, cada um com os seus
projetos ([como funciona](04-duo.md#vários-duos)). Tudo aqui vale igual para cada um.

```
você ──▶ Duo ──▶ trabalho "Pix no ar" ──▶ checkout-pix (maestro + time)
                                      ├─▶ site-novo    (um agente)
                                      └─▶ docs-api     (espera a checkout-pix)
```

Um **trabalho** é um pedido seu dividido em recados. Vários podem andar juntos.

1. Você pede. O modelo devolve o plano: qual bancada, qual texto, quem espera quem.
2. O cartão mostra **o texto exato de cada recado**. Um "Executar" aprova todos.
3. O **core** manda os recados. Quando uma bancada termina, ele começa a que
   esperava por ela. O modelo não é acordado entre um passo e outro.
4. Bancada que pergunta ou pede permissão aparece no próprio cartão.
5. No fim, o modelo roda **uma vez**, lê a entrega de cada uma (a trilha) e resume.

**O que muda na regra de hoje:** a proposta dizia que resposta de bancada nunca
acorda o modelo. Passa a acordar uma vez, no fim de um trabalho que você aprovou.
Continua sem laço, porque esse resumo não pode mandar recado sozinho.

Regras que o core segura:

- **Duas bancadas por vez** no começo, ajustável, somando todos os Duos. O resto
  fica na fila.
- **Deu erro ou você negou:** quem dependia não começa. As outras seguem.
- **"Não começar mais nada"** não mata quem já está trabalhando.
- **Recado novo no meio** do trabalho precisa de outro sim.
- **Terminou não quer dizer certo.** O core sabe que o turno acabou, não que o
  resultado presta. Se importa, o plano leva um passo de revisão.

**O ponto difícil:** cada bancada trabalha na própria worktree. A `docs-api` só vê
o que a `checkout-pix` fez se houver commit. Por isso o recado de quem espera leva
a branch e a entrega de quem veio antes. Juntar as branches continua sendo tarefa
de uma bancada.

## As nove faltas

| # | O quê | Como ficaria | Tamanho |
|---|---|---|---|
| 1 | Ver o gasto | aba Consumo: conversa, rotinas e bancadas que ele tocou | pequeno |
| 2 | Anexar | a imagem vai junto do recado | pequeno |
| 3 | Buscar | lupa no topo: conversa com ele e trilhas | pequeno |
| 4 | Voltar atrás | ponto de volta antes de cada recado | médio |
| 5 | Evento de fora | rotina que começa por issue nova | médio |
| 6 | Janela fechada | o core continua, com ícone na barra do sistema | médio |
| 7 | Telegram | avisos, respostas e recados por um bot seu | médio |
| 8 | Conversa falada | ele lê o recado e você diz "manda" ou "muda" | médio |
| 9 | Celular | a mesma conversa, falando com o seu computador | grande |

### 1. Gasto
O app já calcula consumo por bancada (`features/usage`). Falta registrar as
chamadas do próprio Duo e marcar quais bancadas ele acionou. O **teto das
rotinas** é o que protege você: elas gastam sem ninguém olhando.

### 2. Anexos
O chat das bancadas já manda imagem como caminho no fim do texto, e o Duo usaria o
mesmo jeito. **O Duo não vê a imagem**, só o nome. Quem olha é a bancada. Se você
perguntar "o que tem neste print?", ele oferece mandar para uma.

### 3. Busca
Local e sem modelo, então não gasta nada. Procura na conversa com o Duo e nas
trilhas, não na conversa inteira das bancadas. O resultado abre no lugar certo.

### 4. Voltar atrás
Antes de cada recado, o core guarda uma foto da pasta dentro do próprio git, fora
das suas branches e do histórico.

**Testado** num repositório descartável, uma vez: guardar não mudou o
`git status`; voltar trouxe de volta arquivo alterado, apagado e criado, inclusive
o que **não tinha commit**; e deu para desfazer a volta.

Limites: não desfaz banco, deploy nem push. Arquivo ignorado pelo git fica de
fora. O commit que o agente fez continua no histórico; só os arquivos voltam. Só
funciona com a bancada parada, e se duas dividem a pasta, a volta pega as duas.

### 5. Evento de fora
O core pergunta ao GitHub de tempos em tempos. Não precisa de servidor nem de
porta aberta. Issue é **texto de estranho**, então o recado que sai dela sempre
espera o seu sim, e há um limite por dia.

### 6. Janela fechada
O core já roda sem janela, mas hoje morre com o app (decisão 21). Com isto ligado,
fechar a janela não encerra nada, e o ícone na barra mostra o que está vivo e tem
"Encerrar tudo". Com o computador dormindo, nada roda. **Muda uma decisão tomada**,
então é sua. É também a base do Telegram e do celular.

### 7. Telegram
Começaria por ele, e não pelo WhatsApp: o bot busca as mensagens a partir do seu
computador. O WhatsApp oficial pede conta de empresa e um endereço público. (Isso é
do meu conhecimento; falta conferir na documentação de cada um.)

As mensagens passam pelos servidores do Telegram. Por isso código e comandos não
vão, e **permissão não se aprova por lá**. Só o seu usuário é aceito.

### 8. Conversa falada
A voz de hoje segura a barra de espaço dentro do terminal do Claude Code. O Duo não
tem terminal, então **não dá para reaproveitar**: precisa de outro jeito de
transcrever e de uma voz para responder. Vale também para o microfone simples do
chat dele, que a proposta deixou para a última etapa.

### 9. Celular
O roadmap já lista os três problemas: como o celular alcança o computador, o
pareamento e a janela fechada. O Duo é a melhor primeira tela para ele, porque é
só texto e botões. Fora de casa precisa de um caminho, como uma VPN.

## Ordem que eu seguiria

1. Gasto, anexos e busca, junto com a conversa livre.
2. **Trabalhos com várias bancadas**, com o ponto de volta. É o que dá ao Duo o
   que não achei no Duet nem no Hermes: vários times inteiros, de marcas
   diferentes.
3. Rotina por evento e janela fechada.
4. Telegram. Depois, celular e voz.

## O que falta você decidir

1. **Um "Executar" aprova o plano inteiro?** Desenhei que sim, porque o texto de
   todos está à vista. A alternativa é aprovar recado por recado.
2. **O core pode continuar com a janela fechada?** Muda a decisão 21.

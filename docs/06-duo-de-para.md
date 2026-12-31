# Egeon Duo: de-para com Claude Duet e Hermes

Levantado em 2026-12-23 na documentação oficial dos dois; não usei nenhum. O
**Egeon hoje** veio do CHANGELOG e do código da `main`, incluindo o que ainda não
saiu em versão. O **Egeon Duo** é a proposta: nada dele está construído.
**"Não achei"** é o que as páginas lidas não dizem, não que não existe.

| Situação do Duo | Quer dizer | Quantas |
|---|---|---|
| **No desenho** | é dele, e está na proposta | 23 |
| **Pela bancada** | ele aciona, e a bancada faz com o que o Egeon já tem | 9 |
| **Em rascunho** | tem tela e caminho, falta você decidir | 10 |
| **Fora do foco** | recomendo não fazer | 10 |

## O que estava faltando

As nove faltas desta comparação ganharam rascunho, e também o Duo tocando várias
bancadas ao mesmo tempo: [`07-duo-rascunhos.md`](07-duo-rascunhos.md).

**Não traria:** navegador, controle do computador, senhas, pagamentos e imagem.
Mudam o Duo de "tradutor com mais coisa" para agente que age sozinho.

## Conversa

| Função | Claude Duet | Hermes | Egeon hoje | Egeon Duo | Situação |
|---|---|---|---|---|---|
| Um chat para tudo | uma conversa principal | várias conversas, por sessão | um chat por bancada | um por Duo, acima das bancadas dele | **No desenho** |
| Separar por assunto | canais, com a mesma memória | sessões e agentes separados | cada assunto é uma bancada | leva cada assunto à bancada dele | **Pela bancada** |
| Mandar mensagem por voz | sim | sim | microfone no chat, com a voz do Claude | microfone no chat, na última etapa | **No desenho** |
| Conversa falada, ao vivo | chamada de até 1 hora | sim, responde em áudio | não tem | modo de voz, com "manda" ou "muda" | **Em rascunho** |
| Acordar pela voz | não achei | "hey hermes", desligado de início | não tem | não | **Fora do foco** |
| Chamar por atalho | sim, para voz no Mac | atalho global | não tem assistente para chamar | sim, dentro do Egeon | **No desenho** |
| Anexar imagem e arquivo | sim | sim | sim, no chat das bancadas | vai junto do recado | **Em rascunho** |
| Falar pelo WhatsApp, Telegram, Slack | não achei | mais de 30 apps | não tem | Telegram primeiro | **Em rascunho** |
| App de celular | iPhone e Android | iPhone e Android | ideia no roadmap | a mesma conversa, falando com o computador | **Em rascunho** |

## Memória e jeito

| Função | Claude Duet | Hermes | Egeon hoje | Egeon Duo | Situação |
|---|---|---|---|---|---|
| Lembrar de você entre conversas | sim, a memória da conta Claude | sim, dois arquivos com tamanho máximo | guarda o trabalho na trilha; de você, nada | texto curto que você edita | **No desenho** |
| Buscar conversa antiga | sim | sim, no texto inteiro | ⌘K acha bancadas e conversas; não busca dentro do texto | na conversa dele e nas trilhas | **Em rascunho** |
| Nome, rosto e jeito de falar | não achei | personalidade em arquivo, 14 prontas | nome, avatar e cor de cada agente | nome, rosto e jeito, na criação | **No desenho** |
| Skills | usa as da conta | sim, com catálogo | biblioteca própria, por agente ou bancada | cada bancada usa as dela | **Pela bancada** |
| Trazer coisas de outro agente | não achei | skills, memória, MCP e regras | aproveita as skills instaladas no Claude | não, começa do zero | **Fora do foco** |

## Iniciativa

| Função | Claude Duet | Hermes | Egeon hoje | Egeon Duo | Situação |
|---|---|---|---|---|---|
| Resumo da manhã | sim | montando uma rotina | não tem | rotina "Começo do dia" | **No desenho** |
| Rotinas com hora marcada | sim | sim | não tem | criadas pelo chat | **No desenho** |
| Avisar quando algo precisa de você | confere os apps a cada poucas horas | sim, e no celular | notifica, agente por agente | junta tudo num lugar, e responde dali | **No desenho** |
| Lembrar do que parou e do que falta | cobra conversas paradas | marca tarefa sem sinal há 4 horas | mostra "Parada" na barra lateral | cartão com pediu, parou em e falta | **No desenho** |
| Trabalhar com o app fechado | sim, na nuvem | sim, com o serviço ligado na máquina | não: tudo para junto | sim, com a janela fechada e o computador ligado | **Em rascunho** |
| Começar por um evento de fora | não achei | GitHub, GitLab, Linear e outros | não tem | rotina que começa por issue nova | **Em rascunho** |
| Insistir até terminar | não achei | sim, com limite de rodadas | fila de prompts automática | a bancada usa a fila dela | **Pela bancada** |

## Ferramentas

| Função | Claude Duet | Hermes | Egeon hoje | Egeon Duo | Situação |
|---|---|---|---|---|---|
| Ligar outros apps | Gmail, agenda, Drive, Slack e muitos outros | qualquer servidor MCP | só pelo CLI de cada agente | MCPs só dele | **No desenho** |
| Permissão por tipo de ação | regras nos ajustes | liberar, perguntar ou negar | pelas regras de cada CLI | Livre, Pergunta ou Desligado | **No desenho** |
| Usar um navegador sozinho | na nuvem, e você pode assumir | sim, na sua máquina | prévia web, que o agente só abre | não | **Fora do foco** |
| Controlar o computador | só Mac, em beta | Mac, Windows e Linux | não tem | não | **Fora do foco** |
| Entrar em sites com a sua senha | sim, beta nos EUA | cofre na sua máquina | a prévia aproveita logins do Chrome, no Mac | não | **Fora do foco** |
| Pagar compras | sim, em alguns países | cartão, sempre confirmando | não tem | não | **Fora do foco** |
| Gerar imagem | não achei | sim | não tem | não | **Fora do foco** |
| Criar documento, planilha e painel | sim, com aba própria | sim, e manda como anexo | o agente cria e abre na prévia ao lado | pede a uma bancada | **Pela bancada** |

## Trabalho com agentes

| Função | Claude Duet | Hermes | Egeon hoje | Egeon Duo | Situação |
|---|---|---|---|---|---|
| Mandar em sessões de código | só Claude Code | Claude Code e Codex, por skill | o maestro manda na bancada dele | manda em qualquer bancada, por recado | **No desenho** |
| Vários agentes ao mesmo tempo | não achei | até 10 ajudantes | sim, cada um visível na tela | um trabalho, várias bancadas de uma vez | **Em rascunho** |
| Marcas diferentes no mesmo time | não achei | em parte, por skill | Claude, Antigravity, Codex e OpenCode | vale para as bancadas que ele aciona | **Pela bancada** |
| Agentes conversando entre si | não achei | pelo quadro de tarefas | sim, com ligações que você desenha | acontece dentro da bancada | **Pela bancada** |
| Time pronto para reusar | não achei | exporta e importa agentes | templates e componentes | abre bancada nova a partir de um modelo | **No desenho** |
| Quadro do que está andando | aba de tarefas | quadro kanban | lista de bancadas na barra lateral | uma linha por bancada, com o que foi feito | **No desenho** |
| Cópia separada do código | não achei | opcional | worktree por bancada, já no padrão | a mesma da bancada | **Pela bancada** |
| Ver o que cada agente mudou | não achei | sim, com commit e PR na tela | mudanças por agente | abre a bancada | **Pela bancada** |
| Voltar atrás no que o agente fez | não achei | sim, se você ligar | só pelo git | ponto de volta antes de cada recado | **Em rascunho** |
| Terminal e editor de arquivos | não achei | sim | sim | não tem, por escolha: abre a bancada | **Pela bancada** |
| Escolher o modelo | sim | sim, de muitos provedores | por agente, com esforço | você escolhe o CLI que pensa por ele | **No desenho** |
| Rodar modelo na sua máquina | não achei | sim, sem conta | depende do CLI | depende do CLI | **Fora do foco** |

## Controle e segurança

| Função | Claude Duet | Hermes | Egeon hoje | Egeon Duo | Situação |
|---|---|---|---|---|---|
| Confirmar antes de agir | sim | só no que parece perigoso, por padrão | permissões no chat | cartão com o texto exato de cada recado | **No desenho** |
| Assistente sem terminal | não: usa um computador na nuvem | não: tem o seu acesso | não se aplica | sim, só bancada mexe no projeto | **No desenho** |
| Vários assistentes, cada um com sua memória | não achei | sim, agentes separados | não tem | sim, cada um com os seus projetos | **No desenho** |
| Isolar numa máquina à parte | já roda na nuvem | contêiner, opcional | não tem | não | **Fora do foco** |
| Pausar tudo de uma vez | sim | rotina por rotina | não tem | um botão nos ajustes | **No desenho** |
| Apagar o assistente e os dados | sim | você apaga os arquivos | não se aplica | um botão, e as bancadas ficam | **No desenho** |
| Ver quanto está gastando | conta no limite do plano | sim | painel de consumo por bancada | aba Consumo, com teto das rotinas | **Em rascunho** |
| Controles para empresa | sim | lista de quem pode usar | não tem | não | **Fora do foco** |

## Onde roda

| Função | Claude Duet | Hermes | Egeon hoje | Egeon Duo | Situação |
|---|---|---|---|---|---|
| Sistemas | iPhone, Android, Mac e web | Mac, Windows, Linux e celular | Mac, Linux e Windows | os mesmos | **No desenho** |
| Código aberto | não | sim | sim | sim | **No desenho** |
| O que precisa ter | plano pago do Claude | um modelo, pago ou local | um CLI de agente instalado | o mesmo CLI, ou nenhum para o básico | **No desenho** |

## O que só o Egeon Duo teria

Não achei nas páginas de nenhum dos dois:

- **bancadas como times** para acionar, com um maestro;
- **trilha**, a memória do trabalho que sobrevive a cada conversa;
- **recado sem gastar modelo**, com `@bancada`;
- **conferir o texto exato** antes de o recado sair.

## Fontes

- **Duet:** [página do produto](https://claude.com/product/claude-duet) ·
  [como começar](https://support.claude.com/en/articles/17631495-get-started-with-claude-duet) ·
  [no Mac](https://support.claude.com/en/articles/18942477-install-and-use-claude-duet-for-mac) ·
  [senhas](https://support.claude.com/en/articles/19073289-save-logins-so-claude-can-sign-in-for-you) ·
  [pagamentos](https://support.claude.com/en/articles/17666484-how-to-use-link-by-stripe-with-claude-duet)
- **Hermes:** [visão geral](https://hermesagent.com/docs/user-guide/features/overview) · [app](https://hermesagent.com/docs/user-guide/desktop) ·
  [celular](https://hermesagent.com/docs/user-guide/mobile) · [mensageiros](https://hermesagent.com/docs/user-guide/messaging) · [memória](https://hermesagent.com/docs/user-guide/features/memory) ·
  [rotinas](https://hermesagent.com/docs/user-guide/features/cron) · [kanban](https://hermesagent.com/docs/user-guide/features/kanban) ·
  [ajudantes](https://hermesagent.com/docs/user-guide/features/delegation) · [segurança](https://hermesagent.com/docs/user-guide/security) ·
  [importar](https://hermesagent.com/docs/user-guide/import-from-other-agents) · [voltar atrás](https://hermesagent.com/docs/user-guide/checkpoints-and-rollback)

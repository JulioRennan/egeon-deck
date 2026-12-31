# Conversa por voz com os agentes

**Estado:** modo voz em todo app em que a voz está instalada, também no
instalado (2026-12-31; nasceu em 2026-12-28 só no de dev). Decidido pelo
Julio: só duas vozes, uma feminina e uma masculina. O resto espera aprovação antes de ir para `docs/migracao/3-proposta.html`.

## O que se quer

Falar com um agente e ouvi-lo responder, como no Claude Desktop, com qualquer
CLI. Hoje existe metade: o botão de falar (decisão 81) usa o ditado do próprio
Claude Code, que só vale para ele.

## As vozes

[Pokka 1.1](https://huggingface.co/bgub/pokka) (Apache 2.0), escolhido pelo Julio em
2026-12-29. O timbre vem de `scripts/voice/voices/`: referências tiradas de falas do
Caramel-2 pt-BR, a voz de antes, que também é Apache 2.0 e pede crédito (`NOTICE`
na mesma pasta).

| No app | Referência | No teste às cegas |
|---|---|---|
| Feminina | `female.npy` | F7, ótima |
| Masculina | `male.npy` | M3, "a melhor masculina, bem equilibrada" |

De reserva, se a feminina falhar em algo: ZONOS3-Mini com o mesmo timbre (F6). O
Julio achou a pronúncia do ZONOS3 masculino (M7) melhor que a da voz própria do
Pokka (M8), só que corrida demais.

Medido num M4 Pro: modelo de 474 MB, primeiro som em cerca de 0,05 s, 27× o tempo
real, 2,1 GB de pico no processo inteiro, com a transcrição.

**Como se escolheu.** Ideia do Julio: escolher a base só
pela pronúncia e dar o timbre depois. Em teste às cegas, todos com licença livre
para uso comercial, português e execução local no Mac; velocidade medida num M4 Pro:

| Modelo | Licença | Vezes o tempo real |
|---|---|---|
| [Pokka 1.1](https://huggingface.co/bgub/pokka) (Rust e Metal, aceita voz de referência) | Apache 2.0 | 27 |
| [Canora Portuguese](https://huggingface.co/empiriolabsai/canora-portuguese) (precisa do espeak-ng, GPL-3) | Apache 2.0 | 14 |
| [ZONOS3-Mini](https://huggingface.co/Zyphra/ZONOS3-Mini) (MLX, aceita voz de referência) | Apache 2.0 | 8 |
| [Rápido](https://huggingface.co/edwixx/rapido-tts) | Apache 2.0 | 6,5 |
| [Supertonic 3](https://huggingface.co/Supertone/supertonic-3) | OpenRAIL-M | 6,5 |
| [Libra](https://huggingface.co/Ekam/Libra-TTS) (MLX) | Apache 2.0 | 5,5 |
| Caramel-2 (o de antes) | Apache 2.0 | 2,4 |

Notas do Julio pela dicção ("boa" ou mais está aprovada; o resto é cadência). Ótimas:
Pokka com o timbre da D (feminina), Pokka com a voz própria e ZONOS3 com o timbre
da D (masculinas). Boas: Canora feminina, ZONOS3 com o timbre da D (feminina) e Pokka
com o timbre da D (masculina). O Caramel-2 ficou em "dá pro gasto" e "ruim". No
Pokka o primeiro som sai em cerca de 30 ms, com timbre estável entre frases (0,74 a
0,82).

O Caramel-2 ainda trocava de timbre a cada frase: gera cada trecho do zero, só com
uma referência curta. O Pokka se mantém.

Fora por não permitirem uso comercial: Breeze TTS 2, Higgs TTS 3 e OmniVoice.
Descartadas antes, de ouvido: Kokoro, Piper, Pocket TTS, VoxCPM2, Qwen3-TTS e
Chatterbox pt-BR. A voz do Claude não tem API pública conhecida.

## O modo voz

Decidido pelo Julio (2026-12-28): é um modo em que se entra e de que se sai, como
no Claude, e não o agente falando toda resposta. Fora dele ninguém fala nem escuta.

- **Entrar:** no chat, o botão azul de onda, que toma o lugar do enviar com o
  campo vazio; no card, o botão "voz". Uma conversa por vez, com um agente ou com
  o Duo: abrir uma encerra a outra e o ditado. Ditar durante uma conversa é
  recusado, com o aviso de encerrá-la antes.
- **Com o Duo**, é a mesma conversa, na tela dele: o mesmo botão, a esfera em cima
  do campo, mudo, encerrar e as vozes, estas no "⋯". Ele já fala curto e sem
  formatação, então não recebe a instrução que o agente recebe. Diz em voz alta
  também o que avisa por conta própria.
- **Na conversa** (referência do Julio, 2026-12-29: a do ChatGPT, limpa) a barra
  de mensagem fica com uma linha: "+", o campo, mudo e encerrar, e em cima dela a
  esfera, que diz pelo movimento de quem é a vez. O que foi dito e a resposta
  ficam na própria conversa. As vozes estão no "+"; tocar na esfera interrompe.
- **Fora do chat** (canvas, outra bancada) a esfera flutua no pé da tela com o
  nome do agente, ou do Duo: o microfone aberto nunca fica escondido.
- **Ao abrir**, a esfera fica cinza com um anel girando até o microfone ouvir de
  fato; os modelos carregam depois, enquanto você fala.
- **A vez:** 1 s de silêncio encerra a sua fala e a manda ao agente. O microfone
  segue aberto enquanto ele trabalha.
- **A resposta** falada é a última do turno, sem código, tabela, caminho nem link.
  A primeira mensagem da conversa pede ao agente que responda curto; o chat não
  mostra esse pedido.
- **Interromper falando**, com fone ou caixa de som, ou tocando na esfera. O que sai
  na caixa é tirado do microfone (o cancelador de eco do WebRTC, pelo `livekit`, sem
  rede), e o que sobrar só conta se soar no seu volume. Não vale nos 2 primeiros
  segundos de fala da conversa, enquanto o cancelador aprende a sala, nem no 0,6 s
  inicial de cada fala. Com eco simulado: nenhum corte à toa em 80 cenas; numa
  frase, ele se cala em 0,4 a 1 s; uma palavra curta sozinha pode passar.

### O protótipo

- `scripts/voice/setup.sh` instala fala, escuta e modelos em `~/.egeon-voz/voice`
  (cerca de 1,5 GB). `scripts/voice/app.sh` gera e abre o "Egeon Deck Voz", com
  ícone e pasta próprios, ao lado dos outros Egeons.
- Os modelos moram na pasta de dados do app, fora do bundle. O
  `ui/scripts/install.sh` e o `feature.sh` os levam (`voice_home.sh`) e avisam
  quando o app fica sem voz.
- `scripts/voice/speaker.py` é o processo que escuta e fala: Silero VAD e Parakeet
  v3 (`sherpa-onnx`), Pokka (Rust e Metal). Sai após 30 segundos fora do modo.
- No core, `features/speech/mode.rs` decide a vez e `runtime/actor/speech_commands.rs`
  liga a conversa ao agente ou ao Duo (`With`); o tópico do socket é `voice_mode`.
- O áudio fica atrás de uma interface, `ports/voice.rs` (ouvir, falar, calar), e
  quem a implementa é o driver, em `egeon-driver/src/voice`. O core não sabe de
  Python, de modelo nem do JSON trocado com o `speaker.py`: trocar o motor é
  trocar esse módulo.
- **Fala enquanto escreve, com qualquer CLI.** A conversa só conhece um formato, o
  `Delta` de `features/speech/live.rs` (qual mensagem, qual lote, o texto, se é o
  último), e o põe na mesma fala, sem emenda. Cada jeito de o texto chegar tem um
  adaptador:

  | Como o CLI conta o texto | Adaptador | Quem usa |
  |---|---|---|
  | ACP | `Writing`, que junta os pedaços em frases | Antigravity e todo perfil com `transport: "acp"` |
  | Um comando a cada lote de linhas | `egeon hook say` → `POST /activity?event=say` | Claude Code (`MessageDisplay`) |
  | Só a resposta pronta, no fim do turno | nenhum: fala-se tudo no fim | reserva dos dois acima |
  | Só a tela | não há conversa, só ditado | Codex e OpenCode no terminal |

  CLI novo: se fala ACP, basta o perfil. Se não, é um gancho que poste o `Delta`,
  mais `AgentProfile::replies_in_text`, que diz que o fim do turno também chega.
- **No Claude Code.** A instrução pede uma frase por linha porque o CLI só
  conta linha inteira. Medido no 2.1.358, com dez frases: a primeira em 1,6 s, a
  resposta toda em 4,0 s; com o Opus, esforço alto e baixo deram a mesma primeira
  frase (2,0 s). No app, com o Haiku já aquecido: 2,9 s da pergunta à primeira
  frase, contra 6,5 s até o fim do turno. Se o gancho faltar, fala-se a
  resposta inteira no fim do turno.
- **Quanto demorou.** Cada resposta deixa uma linha `modo voz: 1º som em …` no
  `egeon.log` do app, contada de quando você parou de falar: entender você
  (1 s de silêncio mais a transcrição), entregar ao agente, 1ª frase, virar som, e
  quanto a resposta toda levou para ser gerada e falada (`features/speech/lap.rs`).
- **Sem modelo intermediário.** Quem conversa é o próprio agente. Calado por 4 s,
  a voz diz uma vez "só um segundinho", de uma lista pronta. O trabalho pesado se
  delega: conversando com o maestro, ele aciona os outros terminais.
- **Ditar e conversar são dois botões.** O microfone dita: o texto entra no campo
  a cada pausa, e quem envia é você; não depende do agente (tópico `dictation`,
  `features/speech/dictation.rs`) e não carrega a síntese. O azul conversa, e só
  aparece para agente cuja resposta chega ao app em texto: Claude Code, pelo
  transcript, e quem fala ACP. Sem a voz instalada fica o ditado do CLI (decisão
  81).
- O Silero às vezes entrega a fala sem a primeira palavra: com fala sintetizada, 4
  de 6 frases perdiam o começo. Por isso a transcrição recebe também os 0,8 s de
  antes; com 0,5 s ainda sumia um "E" solto, com 0,7 s não.

- **Dicionário de pronúncia.** Configurações, seção "Voz": a palavra e como ela soa.
  O Pokka só aceita fonema em inglês e francês; em português a correção é reescrever
  ("cache" vira "quéche"). A troca é a última coisa antes da síntese, em
  `Lexicon::apply` (`features/speech/lexicon.rs`), palavra inteira e sem ligar para
  maiúsculas; o chat mostra o texto original. Fica em `voice-words.json`, na pasta do
  app, e vale da próxima fala. Ouvir usa a mesma sessão de áudio, sem microfone e sem
  carregar a transcrição, e há um ▶ para a palavra como está e outro para a correção.
  Palavra solta o Pokka engole ou estraga: o `speaker.py` a diz dentro de uma frase e
  corta pelo silêncio das vírgulas (`alone`); sem onde cortar, repete a palavra.
  Pelo menu da conversa ("Corrigir pronúncia…") abre a mesma
  tela, com o microfone fechado até ela sair; ouvir pede o microfone fechado e o
  agente calado.
- **Corrigir no chat.** Selecionado um termo (até três palavras), aparece "Corrigir
  pronúncia" em cima dele: ouvir, escrever como soa e guardar, com "Desfazer" no aviso.
  O microfone fica fechado enquanto o cartão está aberto. É o `PronounceableRegion`, da
  feature `voice`; o chat só lhe dá o lugar da seleção (`ChatPage.selectable`).
- **Agente corrigindo.** `egeon pronounce` lista, `egeon pronounce <palavra> <como soa>`
  corrige e `--remove` tira (rota `/pronounce`). Mudar só vale de um terminal do Egeon e
  com "Agentes podem corrigir" ligado, como já vem; a chave só muda pela
  janela do app. Ligada, a primeira mensagem de cada conversa por voz ensina o comando
  ao agente (`BRIEF_WORDS`). Cada mudança deixa no log quem a fez.
- A lista de fábrica saiu de 28 termos falados nas duas vozes e transcritos de volta:
  entraram os 8 que se entenderam melhor reescritos. "branch" e "merge" não melhoraram
  com nenhuma grafia testada. A transcrição é só um indício; quem decide é o ouvido.

### O que falta

- Conferir a interrupção na caixa de som em salas de verdade; até aqui, só com eco
  simulado.
- Fim de fala mais esperto que 1 s de silêncio (Smart Turn).
- Dizer em voz alta que o agente pediu permissão; hoje só aparece na tela.
- Termos técnicos em inglês saem errados na transcrição ("token expira" virou
  "Tolkien inspira").
- Conversar com o `agy` de verdade: o caminho do ACP foi testado com o teste
  fazendo o papel do agente.
- Codex e OpenCode: hoje sobem num terminal, e só ditam. Falta ver o que cada um
  oferece além da tela.

## Em aberto

- **Motor.** O Pokka já é Rust; aqui ele roda pelo pacote Python. Aprovada a
  experiência, falta avaliar usar o Rust dele direto no core, sem Python.
- **Linux e Windows.** O Pokka publica pacotes para os dois; não testado aqui.
- **Crédito.** O `NOTICE` das vozes tem de acompanhar o app. Conferir também as
  licenças das partes de terceiros do Pokka (Mimi, CC-BY-4.0).

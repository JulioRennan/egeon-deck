# Ver e controlar o computador pelo celular: o plano

Estudo de 2026-12-31. Nada foi construído no app. O que tem fonte está
em [Confirmado](#confirmado); o resto está em [Suposições](#suposições).

**Para ver como fica:** o [protótipo clicável](acesso-remoto-prototipo.html), com imagens de
mentira e sem conexão nenhuma.

**Decidido pelo Julio:** fazer com **WebRTC**. O acesso é pelo app do Egeon no celular. Acessar de outro
computador fica para uma etapa futura. No celular, o principal é ver e usar **uma
janela só**, porque o monitor é ultra-wide. A tela inteira fica como opção.

**A primeira versão tem:** escolher uma janela ou a tela inteira, clique, zoom, rolagem
e o teclado do celular, que aparece quando o foco está num campo de texto. A permissão
é por aparelho.

**Ficam para depois:** botão direito, arrastar objetos, teclas como Esc e Cmd, copiar e
colar entre os dois, abrir apps, ajustar o tamanho da janela, som, arquivos e gravação.

## Resumo

- **Caminho escolhido:** fazer com WebRTC, a mesma base que o áudio vai usar. O
  RustDesk fica como referência e, resolvida a licença de uma parte dele, como fonte
  de peças para o Windows e o Linux.
- **Uma janela só reforça essa escolha.** O RustDesk mostra monitores inteiros;
  mudar isso mexeria em quase todas as partes dele. No Mac, o sistema já entrega uma
  janela sozinha, e o Egeon já usa isso num script de gravação.
- **Metade da segurança já existe:** parear por código, confirmar no computador,
  conversa cifrada e corte de acesso. Faltam a permissão própria da tela, um aviso
  visível fora do Egeon e um corte que alcance o vídeo.
- **O relay de hoje apresenta os aparelhos, mas não deve levar o vídeo.** Falta a
  ele ajudar na conexão direta e ter um caminho reserva próprio para vídeo.
- **Ordem:** protótipo, ver o Mac pelo celular, conexão de qualquer rede, controlar,
  Windows e Linux.
- **Outro computador, no futuro:** o caminho recomendado permite, sem refazer o que
  for construído agora.

## Fazer com WebRTC ou aproveitar o RustDesk

WebRTC é a tecnologia das chamadas de vídeo do navegador: liga dois aparelhos
direto, cifra tudo e baixa a qualidade quando a rede piora.

| Para a primeira versão | Fazer com WebRTC | Adaptar o RustDesk para dentro do Egeon |
|---|---|---|
| Vídeo ao vivo pela rede | Pronto na biblioteca | Pronto |
| Imagem da tela inteira | O Mac entrega; falta ligar | Pronto |
| **Imagem de uma janela só** | O Mac entrega; falta ligar | **Não tem.** Muda quase todas as partes |
| Clique, rolagem e texto no computador | Biblioteca pronta (`enigo`); falta acertar a janela | Pronto para o monitor inteiro |
| Zoom e gestos no celular | A fazer, pequeno | Pronto, no app dele |
| **Teclado que aparece sozinho** | A fazer | **Não tem** no computador: o app dele usa um botão |
| **Permissão por aparelho do Egeon** | Aproveita a que existe | Tem a dele, separada: unir ou desligar |
| Relay do Egeon para combinar a conexão | Aproveita | Usa servidores próprios |
| Aviso e corte | A fazer, num lugar só | Tem os dele; precisa obedecer aos do Egeon |
| Serve para o áudio | Sim | Não: seria uma segunda base |
| **Tamanho do trabalho** | **Três etapas médias**, depois do protótipo | **Maior:** unir os dois sistemas e ainda fazer o que ele não tem; volta a cada atualização dele |
| **Maior risco** | Janela coberta e foco variam por app; só o protótipo responde | Manter uma versão só nossa, e a licença no iPhone |

**O RustDesk ganha em tempo** se servir como é: instalado ao lado do Egeon, funciona sem
obra. Mas mostra o monitor inteiro, tem outro app no celular e outra lista de aparelhos.

**Usar só peças dele** ajuda pouco agora: a captura no Mac é por monitor. E há um risco
de licença: as peças (`scrap` e `enigo`) dependem da `hbb_common`, que está sem licença.
Até os autores confirmarem, só servem com ela retirada.

**Escolha do Julio: fazer com WebRTC**, que também era a recomendação. O que o RustDesk traz pronto é a parte que as
bibliotecas também trazem. O que a primeira versão tem de próprio, uma janela só, o
teclado automático e a permissão por aparelho, teria de ser feito nos dois caminhos, e
no RustDesk dentro de um código que não é nosso. São 9,4 MB só de Rust. A condição é o
protótipo passar; se não passar, o RustDesk instalado ao lado é a saída enquanto se
repensa.

**Como ficaria.** No computador, a biblioteca Rust `libwebrtc`, do LiveKit, comprime
e envia o vídeo. No Mac, a captura é nossa, com a ScreenCaptureKit, a ferramenta da
Apple para isso: a captura de janela que vem na `libwebrtc` usa um caminho antigo do
Mac. No celular, o pacote `flutter_webrtc` mostra o vídeo. Para mouse e teclado, a
biblioteca `enigo`, da qual o RustDesk usa uma cópia modificada.

### O RustDesk mostra uma janela só?

**Não, pelo código lido.** Quem conecta escolhe um monitor pelo número. A mensagem de
troca e a captura no Mac só conhecem monitores. A opção "seguir a janela em uso" troca
para o monitor onde ela está, sem recortar a janela.

**Adaptar custaria caro.** Seria preciso trocar a captura do Mac, criar mensagens para
listar e escolher janelas, mudar o serviço de vídeo, refazer a conta de onde o toque
cai e mudar o app. Isso viraria uma versão só nossa, a conciliar a cada atualização.
O zoom dele no monitor inteiro ajuda, mas não resolve: a imagem do ultra-wide viaja
toda, e o texto depende de aproximar e arrastar.

## Uma janela só

Num monitor de 3440 pontos de largura, a tela inteira no celular deitado aparece com
cerca de 1/4 do tamanho. Uma janela de 1000 pontos aparece com cerca de 85%. Também
há menos imagem para enviar: 1000x700 é 1/7 daquela tela.

### Como a imagem e o toque funcionam no Mac

- **Imagem:** a ScreenCaptureKit entrega a janela escolhida, sem o que está em volta.
  O `scripts/site/gravar.swift` já faz isso para gravar os vídeos do site.
- **Menus e avisos do app** são outras janelas para o Mac e ficam fora da imagem.
  Há duas saídas: pedir ao Mac que inclua as janelas filhas (macOS 14.2 ou mais novo),
  ou capturar só aquele app e recortar a área. O protótipo escolhe.
- **Toque:** o celular manda a posição dentro da janela. O computador soma onde a
  janela está naquele instante, então ela pode ser movida sem errar o alvo.
- **Janela certa:** antes de cada clique ou texto, o computador confere se ela está na
  frente. Se não, traz para a frente e confere de novo. **Se não conseguir, não clica
  nem digita, e avisa no celular.**
- **O mouse é um só.** Usar pelo celular move o ponteiro do Mac e traz a janela para a
  frente. Se alguém mexer no Mac, o controle pausa. Mandar o toque a uma janela no
  fundo não é confiável: há relatos de cliques ignorados.

### Escolher e trocar

- **Escolher:** o botão "Ver o computador" abre a lista de janelas, com ícone, nome e
  miniatura. O Egeon e o navegador vêm primeiro; "Tela inteira" fica no fim. A última
  usada vem marcada.
- **Uma coisa por vez:** ou uma janela, ou a tela inteira. A janela do navegador mostra a
  aba que está aberta nela; para ver outra, toque nela na própria imagem.
- **Escolher a aba já na lista** é viável no Mac com Chrome e Safari, e fica para depois.
  Os dois deixam outro app ler o nome das abas e trocar a que está aberta. Deve custar
  mais uma autorização do Mac para cada navegador (a confirmar), e a aba troca também na
  tela do computador.
  Não dá para ver uma aba sem abri-la. Outros navegadores precisam ser conferidos um a um.
- **Trocar:** o nome da janela, no alto, abre a mesma lista. A conexão continua.
- **Abrir um app** fica para depois. Até lá, abra pela tela inteira, no Dock.
- **Fechou a janela:** o celular volta à lista. Nunca passa sozinho a outra janela nem
  à tela inteira.
- **Nem tudo precisa disto:** conversa, terminais e páginas do `localhost` já abrem no
  app do celular. A janela serve para o resto.

### Caber na tela pequena

- **Ver:** a janela ocupa a largura do celular, com zoom e arrastar. Nada muda no Mac.
- **Depois da primeira versão, "Ajustar ao celular":** muda o tamanho da janela no Mac
  para a proporção do celular e o devolve ao sair. Páginas da web se rearrumam sozinhas.

### Se a janela não está à vista

| Situação | O que o Mac faz | O que o Egeon faz |
|---|---|---|
| Coberta por outra | A Apple diz que a imagem segue completa, mas alguns apps param de desenhar. **O próprio Egeon para** | Ao controlar, traz para a frente. Só vendo, avisa se a imagem parou. O Egeon passa a desenhar enquanto é visto |
| Minimizada | A imagem para e volta quando a janela é restaurada | Mostra "Minimizada" na lista; "Restaurar" exige Controlar |
| App oculto (Cmd+H) | Há relato de que a imagem para | Igual à minimizada |
| Em outro espaço, ou em tela cheia | A Apple diz que a imagem segue; há relato de falha | Ver, sem trocar de espaço. Ao controlar, o Mac muda para o espaço dela, e quem está no Mac vê a troca |
| Tela bloqueada | Fica de fora | Mostra "computador bloqueado" |

Sem Controlar, o celular nunca mexe na janela: explica por que a imagem parou e
oferece outra.

## Os controles

| No celular | No computador |
|---|---|
| Tocar | Clique naquele ponto |
| Abrir ou fechar dois dedos, ou os botões de lupa | Nada: o zoom é só no celular, sem mudar o app do Mac |
| Arrastar com um dedo para cima ou para baixo | Rolagem. No fim dela, move a imagem ampliada |
| Arrastar com um dedo para o lado, ou com dois dedos | Nada: move a imagem ampliada |
| Digitar | O texto, com acento, mais Enter e apagar |

Os gestos são iguais na janela e na tela inteira. O corretor do celular fica desligado,
para não trocar o que você digita num terminal.

### O teclado que aparece sozinho

O vídeo é só imagem: ele não diz onde há um campo de texto. Quem sabe é o computador.

**Com WebRTC no Mac.** A mesma permissão de Acessibilidade que deixa clicar também diz
qual item está com o foco. Depois de cada clique, e quando o foco muda, o Egeon pergunta
se ele aceita texto e avisa o celular, com a posição do campo. O teclado sobe, e a
imagem se aproxima e se move, para o campo ficar legível e descoberto. Ao fechar, volta
como estava. Por app:

- **Safari e apps comuns do Mac:** devem responder direto.
- **Chrome e apps feitos com Electron:** só respondem quando alguém pede. O pedido é
  documentado pelos dois; pode deixá-los mais pesados enquanto dura.
- **O próprio Egeon:** a interface sabe onde está o foco e diz ao core. O terminal conta
  como campo de texto.

**Com o RustDesk.** O app do celular abre o teclado por um botão. Não achei nele, para
computadores, a detecção do campo. Seria a mesma obra acima, mais uma mensagem nova
entre as duas pontas dele.

**Quando não der para detectar:** um botão de teclado fica sempre visível. Sem certeza,
o teclado não sobe sozinho, e o botão se destaca depois do clique. Se você o abriu pelo
botão, só você o fecha. O texto passa pela mesma conferência da janela certa.

## A permissão por aparelho

O Egeon já tem a lista de aparelhos, e cada um tem identidade própria. A tela entra
nela, sem cadastro novo.

| Já existe no código | Serve para a tela? |
|---|---|
| Cada aparelho com chaves, nome e último acesso, em `remote.json` | Sim: ganha dois campos, Ver e Controlar |
| Lista em Configurações › Acesso remoto, com renomear e revogar | Sim: ganha as duas opções em cada linha |
| Só a janela do computador muda os aparelhos | Sim, igual |
| Quem está conectado agora | Sim, para a faixa de aviso |
| Desconectar e revogar na hora | Em parte: falta fechar também o vídeo direto |
| Registro do que cada aparelho mandou, sem o conteúdo | Sim: registrar quando viu, controlou e que app; nunca o texto |
| Biometria no celular | Sim: hoje protege o app e o "permitir" |
| **Permissão diferente para cada aparelho** | **Não existe:** hoje, pareado pode tudo o que o celular alcança |

Parear de novo o mesmo celular começa com Ver e Controlar desligados.

**Escolher o computador no celular é novo.** Hoje o app guarda **um** computador só, e
parear outro troca o anterior. A lista do protótipo pede guardar vários e saber quais
estão no ar. Se só um for usado no começo, a primeira versão pode abrir direto nele, e a
lista fica para depois.

## O relay de hoje

**Apresentar os aparelhos: sim.** O canal cifrado entre celular e computador já
existe. A combinação da chamada passa por ele, e o relay não a lê.

**Conexão direta fora de casa: falta uma peça.** Cada aparelho precisa descobrir
como a internet o enxerga (STUN), e o relay não responde isso. Na mesma rede Wi-Fi,
deve funcionar sem ela.

**Levar o vídeo quando a direta falhar: não como está.** Quatro motivos, no código:

1. O limite é de 1 MB por segundo e 2.000 MB por dia, por computador.
2. Tudo passa em ordem: um pedaço perdido segura os seguintes, e a imagem trava.
3. Cada aparelho tem uma conexão só. O vídeo disputaria com a conversa e o terminal.
4. Acabou o tráfego do dia, cai tudo, inclusive a conversa.

### Quanto tempo de tela caberia

Contas com os limites padrão. A coluna do mês é o relay inteiro, com todos os
usuários somados, porque o teto de 1.000.000 MB é um só.

| Qualidade (consumo suposto) | Por dia, por computador | Por mês, no relay inteiro |
|---|---|---|
| Tela quase parada, 0,1 MB/s | 5 h 33 min | 2.778 h |
| Uso normal, 0,25 MB/s | 2 h 13 min | 1.111 h |
| Tela com movimento, 0,5 MB/s | 1 h 07 min | 556 h |
| No limite, 1 MB/s | 33 min | 278 h |

O relay conta cada byte uma vez, mas o servidor o recebe e o envia: no provedor, o
tráfego somado é o dobro. O RustDesk informa até 3 MB/s em tela cheia, acima do
nosso limite.

### O que mudar

- Pôr ao lado do relay um servidor de passagem de vídeo (TURN), que também responde
  ao STUN. O `ROADMAP.md` já o previa para a voz. O `coturn` é pronto e tem licença
  livre; fazer um módulo próprio fica para depois, se valer a pena.
- Abrir portas UDP no servidor. Hoje só a 80 e a 443 ficam abertas.
- O relay entrega uma senha de vida curta só a aparelho autorizado.
- Contas separadas: vídeo com o seu limite diário, sem derrubar a conversa.
- Pelo caminho reserva, começar em 0,25 MB/s e mostrar "conexão indireta".

O TURN também não vê a tela: o vídeo passa cifrado entre as pontas.

## Licença

**O Egeon é AGPL, versão 3 somente** (`AGPL-3.0-only`). **O RustDesk é AGPL versão
3.** São compatíveis: o código dele pode entrar no Egeon. As obrigações:

- manter os avisos de autoria e dizer de onde veio e o que mudou, com data;
- entregar o código-fonte completo a quem recebe o app;
- oferecer o código a quem usa pela rede uma versão modificada;
- manter o conjunto sob a AGPL 3. Não dá para fechar essa parte depois.

Dois cuidados:

- **`hbb_common`, a base comum do RustDesk, está num repositório sem arquivo de
  licença.** Não copiar dela sem confirmar com os autores. As peças `scrap` (captura)
  e `enigo` (mouse e teclado) do RustDesk se declaram MIT, mas **as duas dependem da
  `hbb_common`**: até essa confirmação, só servem com ela retirada. O caminho
  recomendado não depende disso: a captura é nossa ou do LiveKit, e o `enigo` é o
  [original](https://github.com/enigo-rs/enigo), MIT.
- **iPhone e App Store.** A FSF, autora da licença, considera os termos da loja
  incompatíveis com a GPL e a AGPL. O dono do código pode abrir exceção para o que
  é dele, não para o dos outros. O RustDesk está na loja, mas não achei
  com que acordo entre os autores. Por isso, **nada do RustDesk entra no app do
  celular**. O Egeon também tem commits de outra pessoa: vale combinar isso com ela
  antes de publicar na loja.

| Peça | Licença | Entra? |
|---|---|---|
| WebRTC, na versão do LiveKit | BSD de 3 cláusulas | Sim |
| `libwebrtc` em Rust, do LiveKit | Apache 2.0 | Sim |
| `flutter_webrtc` | MIT | Sim |
| `enigo`, o original | MIT | Sim |
| `scrap` e `enigo` do RustDesk | MIT, mas dependem da `hbb_common` | Só sem ela, ou com o sim dos autores |
| `coturn`, no servidor | BSD de 3 cláusulas | Sim |
| Vídeo VP8 | Livre, sem cobrança | Sim |
| Vídeo H.264 | O código é livre, mas o formato tem patentes | Usar o que já vem no sistema; conferir antes de vender |

Isto é leitura técnica das licenças, não parecer de advogado.

## O que o áudio e a tela dividem

| Dividem | Cada um tem o seu |
|---|---|
| A biblioteca WebRTC nos dois lados | Som: microfone, eco e a vez de falar |
| A combinação da chamada pelo canal cifrado | Tela: captura, mouse e teclado |
| O servidor reserva e a senha de vida curta | A permissão: falar não autoriza ver |
| A volta depois de uma queda e a medida da rede | O aviso e o limite de tráfego |

Quem vier primeiro constrói a base. Se for o áudio, ele a testa com muito menos
dados. A base deve nascer sem "áudio" no nome nem no desenho.

## Segurança

### Quem entra

**Já existe:** o código na tela vale 2 minutos e uma vez, você confirma no
computador, e cada aparelho tem chaves próprias.

**Entra agora:** duas permissões por aparelho, **Ver a tela** e **Controlar**.

- As duas nascem desligadas, **inclusive nos celulares já pareados**. Atualizar o
  app não dá a tela a ninguém: sem o campo gravado, vale "não".
- Só a janela do Egeon no computador as liga. O celular, um agente e o Duo não. O
  core já separa os comandos que só a janela pode dar.
- Ver tem três posições: não, perguntar no computador a cada vez, ou sempre.
- Controlar exige Ver. No celular, abrir a tela pede a biometria ou a senha dele.
- O computador confere a permissão ao abrir e durante a conexão.
- **Escolher uma janela é conforto, não trava.** Quem pode Ver escolhe qualquer janela
  e lê os títulos de todas. Quem pode Controlar usa qualquer app
  aberto.

**Um limite honesto:** o celular pareado já usa os terminais, então já consegue
muito no computador. A permissão da tela protege o que está à vista; não transforma
um celular perdido em inofensivo. Para isso, o certo é revogar.

### O aviso

Hoje há só um ícone no cabeçalho do Egeon, invisível se a janela estiver atrás.
Para a tela, uma faixa sempre por cima de tudo, em todos os monitores: **"iPhone do
Julio está vendo a janela Egeon · Encerrar"**, ou "a tela inteira". Ao controlar, muda
o texto e a cor. A faixa não aparece na imagem da janela.

A regra: **sem faixa, sem tela.** Se o Egeon não consegue mostrar o aviso, ou se ele
fecha, a transmissão para.

### O corte

- O botão **Encerrar** na faixa e um atalho de teclado que vale em qualquer app.
- O computador para a captura e solta teclas e botões **antes** de avisar o outro
  lado. Não depende da rede nem do relay. Meta: menos de 1 segundo.
- Encerrar bloqueia a volta automática até você liberar no computador.
- Revogar o aparelho ou desligar o acesso remoto corta também a tela.
- Se o canal cifrado cai, o vídeo cai em até 5 segundos.

**A armadilha:** hoje o corte fecha a conexão que passa pelo relay. O vídeo direto
não passa por ali, então precisa ser fechado à parte. É o primeiro teste a escrever.

## O que cada sistema exige

| | Mac | Windows | Linux |
|---|---|---|---|
| Ver | Permissão de Gravação de Tela | Nenhuma | No Wayland, uma janela do sistema pede o seu sim; no X11, nada |
| Controlar | Permissão de Acessibilidade | Nenhuma nos apps comuns; não alcança os abertos como administrador | No Wayland, o mesmo pedido; no X11, nada |
| Volta sem perguntar | O sistema pode pedir de novo de tempos em tempos | Sim | Depende do ambiente guardar a permissão |
| Tela bloqueada | Fica de fora | Exige um serviço com poder total | Fica de fora |
| Uma janela só | O celular escolhe | O celular escolhe | No Wayland, a escolha é feita no computador, não no celular |

- **Tela bloqueada:** na primeira versão, o celular mostra "computador bloqueado".
  Desbloquear de longe exige um serviço com muito poder; fica fora deste plano.
- **Computador dormindo:** ninguém conecta. O Egeon já tem a opção de mantê-lo
  acordado. Acordar de longe fica fora.
- **Mac:** a Apple tem uma autorização especial, para apps de acesso remoto, que
  trata da captura contínua. É preciso pedir a ela.

## As etapas

Cada uma termina com algo que dá para usar ou decidir.

| | Etapa | Pronto quando | Tamanho |
|---|---|---|---|
| 0 | **Protótipo** descartável, Mac e iPhone na mesma rede | As perguntas abaixo têm resposta | Pequeno |
| 1 | **Ver uma janela pelo celular**, no Mac, na mesma rede: lista, troca, zoom, tela inteira como opção, permissão, faixa e corte | Você vê o Egeon ou o navegador, troca de janela e corta em menos de 1 s | Médio |
| 2 | **De qualquer rede**, com STUN, TURN e limites próprios | Funciona no 4G, direto e pelo reserva | Médio |
| 3 | **Controlar**, com a permissão à parte: clique, rolagem, teclado automático e o botão reserva | Clica, rola e digita com acento, sempre na janela certa. **Fecha a primeira versão** | Médio |
| 4 | **O que ficou para depois**, na ordem do uso: abrir apps, ajustar ao celular, botão direito, teclas especiais | Cada um sai sozinho | Pequeno, cada um |
| 5 | **Windows e Linux** como computador acessado | Os mesmos testes passam em cada um | Grande |

A segurança entra na etapa 1, não depois. Se o áudio vier antes, a base e parte da
etapa 2 já estarão prontas.

### O que aparece quando algo falha

| Situação | No celular |
|---|---|
| Conectando | Os passos, um a um, e Cancelar |
| Conexão perdida | A última imagem, apagada, com "Tentar agora" e "Encerrar". Os toques não vão para o Mac. Ao voltar, é na mesma janela |
| Computador desligado | O aviso, com "Tentar agora" e a volta à lista. O celular não distingue desligado, dormindo e Egeon fechado, e diz isso |
| Encerrado | "Ver de novo" abre a mesma janela |
| Só com a permissão Ver | O toque não faz nada no Mac e explica por quê |

Trocar de janela e encerrar ficam sempre à mão, no alto da tela.

### No celular

- **Onde fica:** um botão "Ver o computador" no computador pareado. Sem a permissão, ele
  explica como ligá-la no computador.
- **Ver:** em pé ou deitado. Na tela inteira, escolher o monitor.
- **Controlar:** os gestos de [Os controles](#os-controles).
- **Saiu do app ou bloqueou o celular:** a transmissão para. Voltar pede a biometria.
- **iPhone e Android:** a mesma tela do app serve aos dois, e os dois são testados em
  cada etapa.

### E de outro computador, depois?

O caminho recomendado permite. A captura, o controle, as permissões, o aviso, o corte
e o servidor reserva são do computador acessado e não mudam. Faltariam o Egeon do
computador aprender a visitar outro, o que hoje só o app do celular sabe, parear sem
câmera e a tela de quem olha. O pacote `flutter_webrtc` já funciona no Mac, no Windows
e no Linux.

Fora deste plano: acessar de outro computador, controlar o celular pelo computador,
passar arquivos, ouvir o som do computador e gravar a sessão.

## Confirmado

**No nosso código**

- Licença: `LICENSE`, `rust/Cargo.toml`, `relay/Cargo.toml`, `README.md`.
- Limites do relay: `relay/src/limits.rs`. Uma conexão por aparelho:
  `relay/src/rooms.rs`. Repasse em ordem e queda no fim do dia: `relay/src/lib.rs`.
- Portas abertas: `relay/compose.yaml`. O relay não lê a conversa:
  `relay/PROTOCOL.md`.
- Código de 2 minutos e chaves: `features/remote/model.rs`. Corte ao revogar ou
  desconectar: `features/remote/host.rs`. As duas em `rust/crates/egeon-core/src/`.
- Comandos só da janela: `window_only`, em `runtime/actor.rs`, e `remote_*`, em
  `protocol/catalog/commands.rs`, na mesma pasta.
- Aparelhos: `Device`, em `features/remote/model.rs`; a tela deles em
  `ui/lib/features/remote/presentation/widgets/remote_settings.dart`; o registro em
  `features/remote/store.rs`; a biometria em
  `mobile/lib/features/access/presentation/cubit/guard_cubit.dart`.
- O celular guarda um computador só: `mobile/lib/core/domain/repository/device_vault.dart` e
  `mobile/lib/core/domain/entities/paired_computer.dart`.
- Janela só, no Mac: `scripts/site/gravar.swift`. O Egeon coberto para de desenhar:
  `scripts/site/cenas.sh`, que também muda o tamanho da janela pela Acessibilidade.
- Aviso de hoje: `ui/lib/features/remote/presentation/widgets/remote_presence.dart`.
- WebRTC e TURN previstos para a voz, ainda como ideia: `ROADMAP.md`, "Voz no
  celular". O protótipo de voz já usa o `livekit` para o eco: `docs/05-voz.md`.

**Fora**

- [RustDesk](https://github.com/rustdesk/rustdesk): AGPL 3, as pastas e o tamanho.
  [`hbb_common`](https://github.com/rustdesk/hbb_common): sem arquivo de licença.
  `scrap` e `enigo` a pedem no `Cargo.toml` de cada uma.
- [Consumo do RustDesk](https://github.com/rustdesk/rustdesk/wiki/FAQ): de 30 KB/s a
  3 MB/s em 1920x1080, cerca de 100 KB/s em uso de escritório.
- RustDesk só com monitores: a mensagem `SwitchDisplay` em
  [`message.proto`](https://github.com/rustdesk/rustdesk/blob/master/libs/base/protos/message.proto),
  a captura em [`capturer.rs`](https://github.com/rustdesk/rustdesk/blob/master/libs/scrap/src/quartz/capturer.rs)
  e "seguir a janela" (`get_focused_display`) em
  [`macos.rs`](https://github.com/rustdesk/rustdesk/blob/master/src/platform/macos.rs).
- Teclado do RustDesk por botão: `openKeyboard`, em
  [`remote_page.dart`](https://github.com/rustdesk/rustdesk/blob/master/flutter/lib/mobile/pages/remote_page.dart).
- Foco no Mac: [item com o foco](https://developer.apple.com/documentation/applicationservices/kaxfocuseduielementattribute)
  e [aviso de mudança](https://developer.apple.com/documentation/applicationservices/kaxfocuseduielementchangednotification).
  O pedido ao [Chrome](https://www.chromium.org/developers/design-documents/accessibility/)
  e ao [Electron](https://github.com/electron/electron/blob/main/docs/tutorial/accessibility.md).
  No Windows, para depois, [o equivalente](https://learn.microsoft.com/windows/win32/api/uiautomationclient/nf-uiautomationclient-iuiautomation-getfocusedelement).
- Apple, [captura de uma janela](https://developer.apple.com/videos/play/wwdc2022/10155/):
  segue completa se coberta ou fora da tela, para se minimizada, não inclui menus; e
  [as janelas filhas](https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration/includechildwindows).
- [LiveKit em Rust](https://github.com/livekit/rust-sdks): a captura está em
  `libwebrtc/src/desktop_capturer.rs`. A de janela no Mac usa
  [`CGWindowListCreateImage`](https://github.com/livekit/libwebrtc/blob/m150_release/modules/desktop_capture/mac/desktop_frame_cgimage.mm).
  [`flutter_webrtc`](https://github.com/flutter-webrtc/flutter-webrtc),
  [`enigo`](https://github.com/enigo-rs/enigo) (Wayland ainda experimental),
  [`coturn`](https://github.com/coturn/coturn).
- [VP8 e H.264 são os formatos obrigatórios do WebRTC](https://www.rfc-editor.org/rfc/rfc7742.txt).
- [FSF sobre a App Store](https://www.fsf.org/blogs/licensing/more-about-the-app-store-gpl-enforcement).
- Abas no Mac: o arquivo de comandos que vem em cada navegador, lido nesta máquina:
  `active tab index` e `title` em `scripting.sdef` (Chrome); `current tab` em `Safari.sdef`.
- Mac: [autorização de captura contínua](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.persistent-content-capture)
  e [o pedido repetido de permissão](https://9to5mac.com/2024/08/14/macos-sequoia-screen-recording-prompt-monthly/),
  este noticiado em 2024.
- Windows: [entrada em apps de administrador](https://learn.microsoft.com/windows/win32/api/winuser/nf-winuser-sendinput)
  e [a tela protegida só para o sistema](https://learn.microsoft.com/windows/win32/api/dxgi1_2/nf-dxgi1_2-idxgioutput1-duplicateoutput).
- Linux: [permissão que pode durar até ser revogada](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.RemoteDesktop.html).

## Suposições

- Ler e trocar as abas pede uma autorização do Mac para cada navegador. Não testamos.
- O consumo de 0,1 a 1 MB/s por qualidade. Só a tela quase parada tem apoio no
  número do RustDesk; o resto é estimativa.
- Quanto a conexão direta falha. O número repetido é um em cada cinco, de medições
  antigas; em rede de celular pode ser pior.
- Os limites do relay no ar são os padrões. Não vi a configuração nem o tráfego
  contratado do servidor.
- Os prazos de corte, de 1 e 5 segundos, são metas, sem medição.
- O monitor de 3440x1440 e a largura de cerca de 850 pontos do celular deitado.
- Imagem parada com o app oculto, falha em outro espaço e cliques ignorados no fundo:
  relatos de terceiros, a conferir em cada app.
- `CGWindowListCreateImage` ser um caminho que a Apple está aposentando: conhecimento
  geral, sem fonte aberta neste estudo.
- Quais navegadores param de desenhar quando cobertos, e se o Egeon pode deixar de
  parar sem gastar demais.
- O Safari e os apps comuns do Mac responderem direto sobre o foco, e o Chrome aceitar
  o pedido na versão atual.
- Os gestos do celular são proposta, sem teste com ninguém.
- O tamanho das etapas é estimativa pelo código lido.
- As permissões do Mac (Acessibilidade para controlar), a falta delas no Windows e
  no X11, e o serviço para a tela bloqueada do Windows: conhecimento geral, a
  conferir em cada sistema antes da etapa.
- No Mac, a tela bloqueada não poder ser vista, e as permissões valerem para o
  processo do core do mesmo jeito que para a janela.

### O que o protótipo tem de provar

1. O texto de uma janela do Egeon e do navegador fica legível no iPhone, com o zoom.
2. O atraso entre mexer no Mac e ver no celular fica abaixo de 200 ms na mesma rede.
3. Quanto consome cada tipo de uso, para refazer a tabela do relay.
4. A captura funciona no processo do core, com qual permissão, e quando o Mac volta
   a pedi-la.
5. O corte para a captura em menos de 1 segundo, com a rede desligada.
6. Quanto a biblioteca aumenta o app e o uso de processador.
7. Um clique e um texto com acento chegam à janela certa, mesmo se ela for movida.
8. Egeon, Chrome e Safari cobertos, minimizados e em outro espaço: o que cada um mostra.
9. Os menus e avisos do app aparecem na imagem e aceitam o toque.
10. O computador diz se o foco está num campo de texto no Egeon, no Safari, no Chrome e
    num app Electron, e quanto isso pesa neles.

Se 1, 2, 4 ou 7 falhar, reveja o caminho antes da etapa 1.

## Escolhas do Julio

| Escolha | Recomendação |
|---|---|
| Vários computadores no celular | Começar com um, se ele só usa um; a lista entra depois |
| Ordem da lista de janelas | O Egeon, o navegador e as outras; a tela inteira no fim. Pode mudar depois de ver o protótipo |
| Escolher a aba do navegador na lista | Depois da primeira versão: tocar na aba, na imagem, já resolve |
| Abrir apps e ajustar a janela ao celular | Depois da primeira versão: não são mouse nem teclado, e o zoom e a tela inteira cobrem o começo |
| Áudio ou tela primeiro | O áudio, se ele já vai ser feito: constrói a base com menos risco |
| Conectar sem ninguém no computador | Permitir, escolhendo "sempre" em cada aparelho; ao ligar, o app sugere "perguntar" |
| Vídeo pelo servidor quando a direta falhar | Sim, com limite próprio, a definir depois do protótipo |
| Quem usa o servidor reserva | Só você, até decidir como cobrar pelo relay |
| Primeiro sistema | Mac; Windows e Linux na etapa 5 |
| Tela bloqueada | Fora da primeira versão |
| Proteção extra para acessar de outro computador (futuro) | Pedir a senha ou a digital do computador que acessa ao abrir a tela, como a biometria no celular |

O próximo passo é a etapa 0. A escolha do WebRTC e as respostas acima entram em
`docs/migracao/3-proposta.html` antes de virar código.

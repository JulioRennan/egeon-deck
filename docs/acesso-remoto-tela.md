# Ver e controlar o computador pelo celular: o plano

Estudo de 2026-12-31. Nada aqui foi construído nem decidido. O que tem fonte está
em [Confirmado](#confirmado); o resto está em [Suposições](#suposições).

**Decidido pelo Julio:** o acesso é pelo app do Egeon no celular. Acessar de outro
computador fica para uma etapa futura.

## Resumo

- **Caminho recomendado:** fazer com WebRTC, a mesma base que o áudio vai usar. O
  RustDesk fica como fonte de peças prontas para as partes difíceis do computador.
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

| | WebRTC no Egeon | RustDesk inteiro dentro do Egeon | Só peças do RustDesk |
|---|---|---|---|
| O que vem pronto | Vídeo, som, rede e captura da tela | Tudo, inclusive mouse e teclado | Captura, mouse e teclado |
| O que falta fazer | Permissões, aviso, mouse e teclado, telas do app | Tirar o que sobra e unir dois sistemas | Adaptar cada peça |
| Complexidade | Média; alta no Windows e no Linux | Alta, e continua alta a cada atualização | Média, peça por peça |
| Relay e pareamento de hoje | Aproveita | Não aproveita: ele tem os dele | Aproveita |
| Serve para o áudio | Sim | Não: seria uma segunda base | Não muda |
| Maior risco | Mouse, teclado e tela bloqueada variam por sistema | Dois pareamentos, duas listas de aparelhos, dois cortes | Peças presas ao resto do RustDesk |

O RustDesk é um aplicativo completo, com 9,4 MB só de código Rust, e não uma peça
de encaixe. Trazê-lo inteiro criaria um segundo lugar para autorizar e cortar
aparelhos, o oposto do que a segurança pede.

**Como ficaria.** No computador, a biblioteca Rust `libwebrtc`, do LiveKit, que já
captura a tela nos três sistemas. No celular, o pacote `flutter_webrtc`, que mostra
o vídeo. Para mouse e teclado, a biblioteca `enigo`, da qual o RustDesk usa uma
cópia modificada.

**Se o WebRTC emperrar no protótipo,** a saída sem obra é instalar o RustDesk ao
lado do Egeon, com o servidor dele. Funciona, mas fica fora do app e do pareamento.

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
  licença.** Não copiar dela sem confirmar com os autores. `scrap` (captura) e
  `enigo` (mouse e teclado) se declaram MIT nas pastas deles.
- **iPhone e App Store.** A FSF, autora da licença, considera os termos da loja
  incompatíveis com a GPL e a AGPL. O dono do código pode abrir exceção para o que
  é dele, não para o dos outros. O RustDesk está na loja, mas não achei
  com que acordo entre os autores. Por isso, **nada do RustDesk entra no app do celular**. O Egeon também tem commits de
  outra pessoa: vale combinar isso com ela antes de publicar na loja.

| Peça | Licença | Entra? |
|---|---|---|
| WebRTC, na versão do LiveKit | BSD de 3 cláusulas | Sim |
| `libwebrtc` em Rust, do LiveKit | Apache 2.0 | Sim |
| `flutter_webrtc` | MIT | Sim |
| `enigo` | MIT | Sim |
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

**Um limite honesto:** o celular pareado já usa os terminais, então já consegue
muito no computador. A permissão da tela protege o que está à vista; não transforma
um celular perdido em inofensivo. Para isso, o certo é revogar.

### O aviso

Hoje há só um ícone no cabeçalho do Egeon, invisível se a janela estiver atrás.
Para a tela, uma faixa sempre por cima de tudo, em todos os monitores: **"iPhone do
Julio está vendo esta tela · Encerrar"**. Ao controlar, muda o texto e a cor.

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
| 1 | **Ver pelo celular**, no Mac, na mesma rede, com permissão, faixa e corte | Você vê a tela e corta em menos de 1 s | Médio |
| 2 | **De qualquer rede**, com STUN, TURN e limites próprios | Funciona no 4G, direto e pelo reserva | Médio |
| 3 | **Controlar pelo celular**, com a permissão à parte | Clica, rola e digita com acento | Médio |
| 4 | **Windows e Linux** como computador acessado | Os mesmos testes passam em cada um | Grande |

A segurança entra na etapa 1, não depois. Se o áudio vier antes, a base e parte da
etapa 2 já estarão prontas.

### No celular

- **Onde fica:** um botão "Ver a tela" no computador pareado. Sem a permissão, ele
  explica como ligá-la no computador.
- **Ver:** tela cheia, zoom com dois dedos, arrastar, girar e escolher o monitor.
- **Controlar:** o dedo move um ponteiro, como num trackpad. Toque clica, toque com
  dois dedos abre o menu, arrastar com dois dedos rola.
- **Zoom e rolagem usam os mesmos dois dedos.** Separar os gestos é trabalho da
  etapa 3; se confundir, um botão alterna entre mover a imagem e controlar.
- **Teclado:** o do celular, mais uma barra com Esc, Tab, Ctrl, Option, Cmd e setas.
- **Saiu do app ou bloqueou o celular:** a transmissão para. Voltar pede a biometria.
- **iPhone e Android:** a mesma tela do app serve aos dois, e os dois são testados em
  cada etapa.

### E de outro computador, depois?

O caminho recomendado permite. A captura, o controle, as permissões, o aviso, o corte
e o servidor reserva são do computador acessado e não mudam. Faltariam o Egeon do
computador aprender a visitar outro, o que hoje só o app do celular sabe, parear sem
câmera e a tela de quem olha. O pacote `flutter_webrtc` já funciona no Mac, no Windows
e no Linux.

Fora deste plano: acessar de outro computador, controlar o celular pelo computador, passar arquivos, ouvir o som
do computador e gravar a sessão.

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
- Aviso de hoje: `ui/lib/features/remote/presentation/widgets/remote_presence.dart`.
- WebRTC e TURN previstos para a voz, ainda como ideia: `ROADMAP.md`, "Voz no
  celular". O protótipo de voz já usa o `livekit` para o eco: `docs/05-voz.md`.

**Fora**

- [RustDesk](https://github.com/rustdesk/rustdesk): AGPL 3, as pastas e o tamanho.
  [`hbb_common`](https://github.com/rustdesk/hbb_common): sem arquivo de licença.
- [Consumo do RustDesk](https://github.com/rustdesk/rustdesk/wiki/FAQ): de 30 KB/s a
  3 MB/s em 1920x1080, cerca de 100 KB/s em uso de escritório.
- [LiveKit em Rust](https://github.com/livekit/rust-sdks): a captura de tela está em
  `libwebrtc/src/desktop_capturer.rs`.
  [`flutter_webrtc`](https://github.com/flutter-webrtc/flutter-webrtc),
  [`enigo`](https://github.com/enigo-rs/enigo) (Wayland ainda experimental),
  [`coturn`](https://github.com/coturn/coturn).
- [VP8 e H.264 são os formatos obrigatórios do WebRTC](https://www.rfc-editor.org/rfc/rfc7742.txt).
- [FSF sobre a App Store](https://www.fsf.org/blogs/licensing/more-about-the-app-store-gpl-enforcement).
- Mac: [autorização de captura contínua](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.persistent-content-capture)
  e [o pedido repetido de permissão](https://9to5mac.com/2024/08/14/macos-sequoia-screen-recording-prompt-monthly/),
  este noticiado em 2024.
- Windows: [entrada em apps de administrador](https://learn.microsoft.com/windows/win32/api/winuser/nf-winuser-sendinput)
  e [a tela protegida só para o sistema](https://learn.microsoft.com/windows/win32/api/dxgi1_2/nf-dxgi1_2-idxgioutput1-duplicateoutput).
- Linux: [permissão que pode durar até ser revogada](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.RemoteDesktop.html).

## Suposições

- O consumo de 0,1 a 1 MB/s por qualidade. Só a tela quase parada tem apoio no
  número do RustDesk; o resto é estimativa.
- Quanto a conexão direta falha. O número repetido é um em cada cinco, de medições
  antigas; em rede de celular pode ser pior.
- Os limites do relay no ar são os padrões. Não vi a configuração nem o tráfego
  contratado do servidor.
- Os prazos de corte, de 1 e 5 segundos, são metas, sem medição.
- Os gestos do celular são proposta, sem teste com ninguém.
- O tamanho das etapas é estimativa pelo código lido.
- As permissões do Mac (Acessibilidade para controlar), a falta delas no Windows e
  no X11, e o serviço para a tela bloqueada do Windows: conhecimento geral, a
  conferir em cada sistema antes da etapa.
- No Mac, a tela bloqueada não poder ser vista, e as permissões valerem para o
  processo do core do mesmo jeito que para a janela.

### O que o protótipo tem de provar

1. O texto de um terminal fica legível no iPhone, com zoom.
2. O atraso entre mexer no Mac e ver no celular fica abaixo de 200 ms na mesma rede.
3. Quanto consome cada tipo de uso, para refazer a tabela do relay.
4. A captura funciona no processo do core, com qual permissão, e quando o Mac volta
   a pedi-la.
5. O corte para a captura em menos de 1 segundo, com a rede desligada.
6. Quanto a biblioteca aumenta o app e o uso de processador.
7. Um clique e um texto com acento chegam certos ao Mac.

Se 1, 2 ou 4 falhar, reveja o caminho antes da etapa 1.

## Escolhas do Julio

| Escolha | Recomendação |
|---|---|
| Caminho | WebRTC no Egeon; RustDesk só como peças, e só no computador |
| Áudio ou tela primeiro | O áudio, se ele já vai ser feito: constrói a base com menos risco |
| Conectar sem ninguém no computador | Permitir, escolhendo "sempre" em cada aparelho; ao ligar, o app sugere "perguntar" |
| Vídeo pelo servidor quando a direta falhar | Sim, com limite próprio, a definir depois do protótipo |
| Quem usa o servidor reserva | Só você, até decidir como cobrar pelo relay |
| Primeiro sistema | Mac; Windows e Linux na etapa 4 |
| Tela bloqueada | Fora da primeira versão |

O próximo passo é a etapa 0. Aprovado o caminho, a decisão entra em
`docs/migracao/3-proposta.html` antes de virar código.

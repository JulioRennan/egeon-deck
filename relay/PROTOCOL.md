# O contrato do relay

O que um relay precisa cumprir para o Egeon e o app do celular o usarem. A
referência é o crate [`protocol/`](protocol/src/lib.rs); as contas de exemplo
estão em [`protocol/fixtures/vectors.json`](protocol/fixtures/vectors.json).

Tudo é WebSocket. Mensagem de texto é JSON, para o relay; mensagem binária, de
até 65.535 bytes, passa de uma ponta à outra sem o relay a entender. Chaves,
assinaturas e tíquetes vão em base64url sem `=`.

A **sala** é a chave pública Ed25519 do computador; o **aparelho**, a do celular.

## As conexões

| Caminho | Quem abre | Para quê |
|---|---|---|
| `/v1/host/<sala>` | computador | Ficar de plantão, esperando celulares |
| `/v1/visit/<sala>` | celular | Pedir para falar com o computador |
| `/v1/answer/<visita>` | computador | Atender aquele celular |

`GET /health` responde `200`.

**Relay fechado.** O computador manda a chave de acesso no cabeçalho
`x-egeon-key`. Sem ela, ou com a errada, o relay responde `401` antes de abrir o
WebSocket. O celular não a manda: quem o autoriza é o computador.

## A prova

Nas conexões `host` e `visit`, o relay fala primeiro:

```json
{"challenge": "<32 bytes ao acaso>"}
```

A resposta assina, em Ed25519, este texto, com `host` ou `visit` conforme a
conexão e sem quebra de linha no fim:

```
egeon-relay/1 visit
<sala>
<challenge>
```

O computador manda `{"signature": "…"}`; quem confere é a chave da sala. O
celular manda também a sua chave e, só no pareamento, o tíquete:

```json
{"device": "<aparelho>", "signature": "…", "ticket": "…"}
```

O tíquete é o SHA-256 de `egeon-relay/1 ticket\n` seguido dos 32 bytes do segredo
do QR. O relay confere o tíquete sem chegar ao segredo.

## O plantão

Com a prova aceita, o relay manda `"ready"`, e o computador, a lista de quem pode
entrar:

```json
{"devices": ["<aparelho>", "…"], "ticket": "…"}
```

A lista tem até 64 aparelhos. O `ticket` só vai enquanto há um código na tela. A
cada mudança o computador manda a lista inteira de novo; quem saiu dela é
derrubado na hora. Uma conexão nova da mesma sala toma o lugar da antiga.

Para cada celular aceito, o relay avisa:

```json
{"visit": {"id": "<visita>", "device": "<aparelho>", "pairing": false}}
```

O computador abre `/v1/answer/<visita>` em até 10 segundos. Dali em diante o relay
repassa as mensagens binárias, na ordem, entre as duas conexões. Fechada uma, ele
fecha a outra. Se o plantão cai, quem encerra as
conversas abertas é o computador, não o relay.

Um aparelho que conecta de novo toma o lugar da própria conexão antiga.

O relay manda ping a cada 25 segundos e fecha a conexão muda há 90. As pontas
também desistem de um relay mudo.

## Por que o relay fechou

| Código | Motivo |
|---|---|
| 4401 | A assinatura não confere, ou o aparelho não está autorizado |
| 4404 | O computador não está de plantão, ou não atendeu |
| 4429 | O computador já tem o máximo de aparelhos conectados |
| 4430 | O tráfego do dia deste computador acabou |
| 4431 | O relay chegou ao teto dele, de conexões ou do mês |
| 4432 | Tentativas de pareamento demais deste endereço |

O celular mostra uma mensagem para cada código; o computador mostra o texto do
fechamento.

## O que o relay não vê

As mensagens binárias são Noise entre o celular e o computador: `IKpsk2` no
pareamento, com o segredo do QR, e `KK` nas sessões. As chaves públicas de cada
lado são conferidas ali, então um relay que troque as pontas ou invente um
aparelho não completa a conversa.

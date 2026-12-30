# Relay do Egeon

Liga o celular ao computador quando os dois não se alcançam direto: cada lado
abre uma conexão de saída até aqui, e o relay repassa os bytes. O conteúdo vai
cifrado de ponta a ponta entre o celular e o computador; o relay não tem as
chaves e não guarda nada em disco.

Esta pasta é um projeto à parte: compila e sobe sem o resto do Egeon. Baixe,
mude o que quiser e rode o seu. O app só conhece o contrato de
[`PROTOCOL.md`](PROTOCOL.md); um relay que o cumpra, em qualquer linguagem,
serve.

O que ele vê: o endereço de internet de cada lado, um identificador do
computador e dos aparelhos, os horários e o volume.

## Subir o seu

Numa máquina com Docker, as portas 80 e 443 abertas e um domínio apontando para
ela:

```sh
git clone https://github.com/JulioRennan/egeon-deck
cd egeon-deck/relay
cp .env.example .env    # ponha o seu domínio
docker compose up -d
curl https://relay.exemplo.com/health
```

O Caddy tira e renova o certificado sozinho. No Egeon, abra Configurações ›
Acesso remoto, ponha `wss://relay.exemplo.com` no endereço, toque em Testar
conexão e em Usar este relay. Trocar de relay exige parear os celulares de novo.

Para só você usar, ponha uma chave no `.env` e a mesma chave em Chave de acesso,
no Egeon. O celular não precisa dela.

```sh
echo "EGEON_RELAY_KEY=$(openssl rand -hex 24)" >> .env
```

A imagem compila na arquitetura da máquina, amd64 ou arm64. Para atualizar:
`git pull && docker compose up -d --build`. As conexões caem e voltam sozinhas, e
ninguém precisa parear de novo.

Se um Traefik já ocupa as portas 80 e 443, como numa máquina com Coolify, use
`docker compose -f compose.traefik.yaml up -d --build`. Se a rede ou o
certificado dele tiverem outro nome, ponha `TRAEFIK_NETWORK` e
`TRAEFIK_CERTRESOLVER` no `.env`.

## Configuração

Tudo no `.env`. Sem a variável, vale o padrão.

| Variável | Padrão | O que faz |
|---|---|---|
| `EGEON_RELAY_DOMAIN` | | O domínio do certificado. Obrigatório no compose |
| `EGEON_RELAY_KEY` | | Só entra computador com esta chave |
| `EGEON_RELAY_DEVICES` | 5 | Celulares ao mesmo tempo, por computador |
| `EGEON_RELAY_MB_PER_SECOND` | 1 | Por computador, com rajada de 4 vezes isso |
| `EGEON_RELAY_MB_PER_DAY` | 2000 | Por computador |
| `EGEON_RELAY_PAIRINGS_PER_HOUR` | 10 | Pareamentos por endereço de internet |
| `EGEON_RELAY_CONNECTIONS` | 2000 | Conexões ao mesmo tempo, no total |
| `EGEON_RELAY_MB_PER_MONTH` | 1000000 | Tráfego do mês, no total |

Conexão sem sinal de vida cai em 90 segundos. O uso do dia e do mês fica na
memória: reiniciar zera a conta.

## Sem Docker

```sh
cargo build --release
./target/release/egeon-relay
```

Escuta em `127.0.0.1:8787` (`EGEON_RELAY_LISTEN`), sem TLS. Ponha na frente um
proxy que faça o TLS e que escreva o `X-Forwarded-For`, e ligue
`EGEON_RELAY_BEHIND_PROXY=1`; sem um proxy na frente, deixe desligado, porque o
cabeçalho poderia ser forjado. O Egeon só aceita `wss://`, menos para um relay na
própria máquina.

## Acompanhar

`GET /health` responde `ok`. `GET /metrics` sai em outra porta,
`127.0.0.1:9787` (`EGEON_RELAY_METRICS`), só na própria máquina, e traz somas:
conexões, computadores, visitas, recusas e bytes. O log tem a partida e os erros;
nenhum dos dois guarda endereço de internet.

```sh
docker compose exec relay wget -qO- http://127.0.0.1:9787/metrics
```

## Mudar o código

```
protocol/   o contrato: mensagens, assinaturas e códigos de fechamento
src/        o relay: conexões (lib.rs), salas (rooms.rs) e limites (limits.rs)
tests/      o relay inteiro, com computador e celular de mentira
```

`cargo test --workspace` roda tudo. Mudou o `protocol/`? O app e o celular
precisam mudar junto; o resto é livre.

Licença AGPL-3.0-only: quem oferece a outras pessoas um relay modificado precisa
oferecer a elas o código dele.

# syntax=docker/dockerfile:1
FROM rust:1-alpine AS build
RUN apk add --no-cache musl-dev
WORKDIR /src
COPY Cargo.toml Cargo.lock ./
COPY protocol protocol
COPY src src
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/src/target \
    cargo build --release --locked && cp target/release/egeon-relay /egeon-relay

FROM alpine:3
COPY --from=build /egeon-relay /usr/local/bin/egeon-relay
USER nobody
# No container quem isola é a rede: 127.0.0.1 deixaria o Caddy de fora. As
# métricas seguem só locais.
ENV EGEON_RELAY_LISTEN=0.0.0.0:8787
EXPOSE 8787
HEALTHCHECK --interval=30s --timeout=3s CMD wget -qO- http://127.0.0.1:8787/health || exit 1
ENTRYPOINT ["egeon-relay"]

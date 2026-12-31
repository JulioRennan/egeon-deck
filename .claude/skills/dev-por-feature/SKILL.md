---
name: dev-por-feature
description: Cada feature do Egeon Deck tem o seu app de dev, com nome, cor e etiqueta próprios no Dock e pasta de dados separada, e ele é apagado quando a tarefa acaba. Usar SEMPRE ao começar uma feature ou correção que o Julio vá testar no app, ao terminar uma mudança (reabrir o dev), quando ele pedir "abre o dev", "sobe uma versão para eu testar", e quando ele aprovar, mergear ou desistir da tarefa (apagar).
---

# Um dev por feature

Com um dev só, o de uma worktree derruba o da outra e não dá para saber qual
está aberto. Cada feature abre o seu, reconhecível no Dock pela cor e pela
etiqueta (como o "VOZ" vermelho), e some quando a tarefa acaba.

## O ciclo

1. **Começo** — escolha `<nome>` e etiqueta pela feature, não pela branch
   (`feature/chat-2` não diz nada; `voz` diz). A etiqueta se lê em 64 px: de 3 a
   5 letras é o ideal, 8 o máximo.
2. **A cada mudança pronta** — na worktree da feature:

   ```
   ui/scripts/feature.sh up <nome> [ETIQUETA] [#cor]
   ```

   Compila, fecha só o app dessa feature e reabre. Etiqueta e cor só na primeira
   vez; sem cor, sai a primeira livre. Use no lugar do `ui/scripts/dev.sh`, que é
   do "EgeonDeck Dev" comum a todas as worktrees.
3. **Confira** — o core que responde tem de ser o da feature:

   ```
   curl -s --unix-socket ~/.egeon-feature-<nome>/sock http://eg/targets
   ps -axo pid,command | grep "EgeonDeck <Nome>.app"
   ```

   Depois diga ao Julio qual ícone procurar: a cor e a etiqueta.
4. **Fim** — a tarefa acaba quando o Julio aprova, o PR é mergeado ou ele
   desiste. Aí apague, sem perguntar de novo:

   ```
   ui/scripts/feature.sh down <nome>
   ```

   "Terminei de programar" **não** é o fim: ele ainda vai testar.
   Rode o `down` antes de remover a worktree, que leva o app junto.

`ui/scripts/feature.sh list` mostra as que existem. Sobrou uma de tarefa já
mergeada? Avise o Julio; a de outro agente não se apaga.

## O que cada um tem

| | |
|---|---|
| App | `ui/build/EgeonDeck <Nome>.app`, na worktree |
| Dados, socket e log | `~/.egeon-feature-<nome>/` |
| Identificador | `dev.duckcoder.egeondeck.feature.<nome>` |

- A pasta nasce com os componentes, templates e CLIs do dev, o catálogo de
  modelos e a voz (sem eles o chat fica sem esforço, contexto e botão de voz) e
  com a worktree como projeto. **As bancadas não vêm**: dois apps retomariam a mesma conversa.
- O `down` apaga as bancadas e o histórico **daquele** dev. Branch, worktree e
  código ficam; esses seguem a regra "branch fecha com o merge" do `CLAUDE.md`.
- O `down` só apaga pasta com o `feature.txt` que o `up` grava. Não contorne com
  `rm -rf ~/.egeon-…`: ao lado estão os dados do app em uso.
- Dado que a feature precisa ter pronto (um modelo de voz, por exemplo) vai para
  a pasta dela, nunca para `~/.egeon-next`.

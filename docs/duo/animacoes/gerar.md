# As animações do Duo

O rosto do Duo mostra o que ele está fazendo: uma cena por estado, sempre a mesma, que só troca quando o estado troca
(decisões 149 e 156). Tudo é desenhado por código, ponto a ponto; os únicos arquivos de imagem são os 24 rostos, já
separados em partes.

## O que passa na tela

São sete cenas, que todo rosto faz: **parado, ouvindo, pensando, falando, trabalhando, esperando você** e **deu problema**.
Além delas, cada bicho tem duas coisas só dele:

- **A mania** (6,4 s) escapa sempre no mesmo ponto das cenas longas: o dragão espirra fogo, o unicórnio soluça
  arco-íris, a gárgula vira pedra.
- **A história própria** (17 a 23 s) entra quando ele está parado há um tempo: o dragão assa marshmallow, a hidra divide
  um biscoito entre três bocas.

## Como funciona

| Peça (`packages/egeon_ds/lib/commons/utils/pixel_motion/duo/`) | Faz |
|---|---|
| `duo_face.dart`, `duo_rigs.dart` | o rosto em quatro camadas (corpo, objeto, olhos, boca) e onde fica cada coisa nele |
| `duo_stage.dart` | o palco de 92×92 pontos: pinta, mistura, recorta |
| `duo_scene.dart` | o ator: posição, olhar, boca, patas, balcão e a respiração |
| `duo_props.dart`, `duo_powers.dart` | os objetos e os efeitos (fogo, fumaça, brilho) |
| `duo_states.dart` | as sete cenas, uma por estado |
| `natures_*.dart`, `duo_quirks.dart` | as histórias próprias e as manias |
| `duo_state_show.dart` | o que passa: a cena do estado, a mania na hora dela e a troca sem corte seco |
| `../../../widgets/duo_player.dart` | o relógio: um quadro a cada 100 ms, uma imagem por rosto, dividida por quem mostra o mesmo Duo |

As cores moram em `packages/egeon_ds/lib/theme/egeon_duo_art.dart`. Quem decide o estado é o core (o `mood` do tópico `duos`); a tela
só traduz.

**Nada pisca, e nenhum estado depende só da cor.** Com "Reduzir movimento", fica o retrato. Só ficam sempre parados a
grade de escolher o rosto e a miniatura de template.

## Fazer uma história própria nova

1. Escreva um `DuoTale` em `natures_*.dart`: abra com `r.open()`, conte em atos com `r.act(quadros, …)` e termine com
   `r.close()`. Ela **começa e termina na pose do retrato**; é isso que a deixa emendar com qualquer cena.
2. Ligue-a ao bicho em `duo_natures.dart`.
3. Cor nova vai para `egeon_duo_art.dart`, nunca solta no desenho.
4. `cd ui && fvm flutter test test/commons/utils/pixel_motion/duo test/commons/widgets/duo_avatar_test.dart`. Os testes
   conferem que a história emenda, que o palco nunca fica vazio, que a mania devolve a cena como estava e que a tarefa
   nova entra na hora.

Mostre ao Julio no protótipo antes: mudança visual vai primeiro lá.

## Refazer os rostos

```
cd docs/duo/animacoes/receita && python3 exportar.py
cd ../../../../ui && fvm dart format lib/commons/utils/pixel_motion/duo
```

Precisa de PIL e numpy. Lê as criaturas de [`../rostos-duo/`](../rostos-duo/gerar.md) e os Bichinhos de
`packages/egeon_ds/assets/avatars/`, separa cada um em partes e grava `packages/egeon_ds/assets/duos/<id>.png` (92×368: as quatro camadas, uma
embaixo da outra) e `duo_rigs.dart`. Rosto novo precisa da marcação dele em `partes.py` (o que ele segura) e em
`exportar.py` (pescoço, pata, manga, ombro).

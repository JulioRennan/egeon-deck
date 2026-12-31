# As animações do Duo

O rosto do Duo conta uma história enquanto a tarefa anda (decisão 149). Tudo é desenhado por código, ponto a ponto;
os únicos arquivos de imagem são os 24 rostos, já separados em partes.

## O que passa na tela

| Quando | Histórias |
|---|---|
| Montando a lista | Mural, Mapa, Blocos |
| Chamando a bancada | Carta, Corneta |
| Acompanhando a bancada | Bola, Chá, Pescaria, Cartas |
| Conferindo | Lupa, Esteira, Frascos |
| Devolvendo para corrigir | Avião, Remendo |
| Espera o seu sim | Vidro, Plaquinha, Escolhas |
| Entregou | Baú, Fogos, Bolo |
| Travou | Nó, Porta |
| Sem tarefa | Cochilo, Bolhas, Gato |

São 25 histórias que todo rosto faz, de 20 a 29 segundos cada. Além delas, cada bicho tem duas coisas só dele:

- **A mania** (6,4 s) escapa no meio de qualquer história, em 6 de cada 10: o dragão espirra fogo, o unicórnio soluça
  arco-íris, a gárgula vira pedra.
- **A história própria** (17 a 23 s) entra nos dois estados longos, Acompanhando e Sem tarefa, e é a primeira que ele
  conta: o dragão assa marshmallow, a hidra divide um biscoito entre três bocas.

## Como funciona

| Peça (`ui/lib/commons/utils/pixel_motion/duo/`) | Faz |
|---|---|
| `duo_face.dart`, `duo_rigs.dart` | o rosto em quatro camadas (corpo, objeto, olhos, boca) e onde fica cada coisa nele |
| `duo_stage.dart` | o palco de 92×92 pontos: pinta, mistura, recorta |
| `duo_scene.dart` | o ator: posição, olhar, boca, patas, balcão e a respiração |
| `duo_props.dart`, `duo_powers.dart` | os objetos e os efeitos (fogo, fumaça, brilho) |
| `tales_*.dart` | as histórias de todos, uma tarefa por arquivo |
| `natures_*.dart`, `duo_quirks.dart` | as histórias próprias e as manias |
| `duo_show.dart` | escolhe o que passa: sorteia sem repetir, pausa entre uma e outra, troca de tarefa sem corte seco |
| `../../../widgets/duo_player.dart` | o relógio: um quadro a cada 100 ms, uma imagem por rosto, dividida por quem mostra o mesmo Duo |

As cores moram em `ui/lib/theme/egeon_duo_art.dart`. Quem decide a tarefa é o core (o `mood` do tópico `duos`); a tela
só traduz, em `duoTaskOf`.

**Nada pisca, e nenhum estado depende só da cor.** Com "Reduzir movimento", fica o retrato. Só ficam sempre parados a
grade de escolher o rosto e a miniatura de template.

## Fazer uma história nova

1. Escreva um `DuoTale` no arquivo da tarefa: abra com `r.open()`, conte em atos com `r.act(quadros, …)` e termine com
   `r.close()`. Ela **começa e termina na pose do retrato**; é isso que deixa qualquer uma emendar com qualquer outra.
2. Ponha-a na lista do arquivo e, se há momentos em que ele está parado com as coisas no balcão, em `duoCalm`: é onde a
   mania pode entrar.
3. História própria: a mesma coisa em `natures_*.dart`, ligada ao bicho em `duo_natures.dart`.
4. Cor nova vai para `egeon_duo_art.dart`, nunca solta no desenho.
5. `cd ui && fvm flutter test test/commons/utils/pixel_motion/duo test/commons/widgets/duo_avatar_test.dart`. Os testes
   conferem que a história emenda, que o palco nunca fica vazio, que a mania devolve a cena como estava e que a tarefa
   nova entra na hora.

Mostre ao Julio no protótipo antes: mudança visual vai primeiro lá.

## Refazer os rostos

```
cd docs/duo/animacoes/receita && python3 exportar.py
cd ../../../../ui && fvm dart format lib/commons/utils/pixel_motion/duo
```

Precisa de PIL e numpy. Lê as criaturas de [`../rostos-duo/`](../rostos-duo/gerar.md) e os Bichinhos de
`packages/egeon_ds/assets/avatars/`, separa cada um em partes e grava `ui/assets/duos/<id>.png` (92×368: as quatro camadas, uma
embaixo da outra) e `duo_rigs.dart`. Rosto novo precisa da marcação dele em `partes.py` (o que ele segura) e em
`exportar.py` (pescoço, pata, manga, ombro).

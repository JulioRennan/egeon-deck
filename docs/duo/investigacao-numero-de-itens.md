# Por que as listas saem quase sempre com 14 itens

Investigação de 2026-12-31. Nada mudou no comportamento: a decisão é do Julio.

**Resposta:** a causa principal é o app, não o modelo. O texto que ele manda ao Duo pede "de 2 a 7 resultados", e o Duo
encosta no teto. Depois o maestro soma de 7 a 11 itens, sem nenhuma orientação de tamanho. 7 + 7 dá os 14.

## As listas reais

Contadas na aprovação, antes de entrarem pedidos novos:

| Tarefa | Duo | Maestro | Total | Entrou depois |
|---|---|---|---|---|
| Corrigir bugs | 5 | 9 | **14** | 0 |
| Plano do acesso remoto | 7 | 7 | **14** | 7 do Duo (protótipo) |
| Item em andamento | 7 | 8 | **15** | 19 |
| Indicadores do Duo | 7 | 8 | **15** | 0 |
| Notificações | 7 | 11 | **18** | 1 do maestro |
| Melhorias do Duo (desistida) | 7 | não chegou a completar | 7 | 0 |

Então não é sempre 14: vai de 14 a 18. O que se repete é o 7 do Duo, em 5 das 6 tarefas. Na dos bugs, os 5 são os
problemas que o Julio mandou.

Nas 11 tarefas dos projetos pequenos de teste em que o maestro completou a lista de um pedido só, o total foi de 5 a 9:
de 2 a 5 do Duo e de 1 a 6 do maestro.

## O que é certo

- **Nenhum limite do app é 14.** O texto do Duo pede de 2 a 7 (`decider.rs`), o app corta em 12 (`office/opening.rs`) e a
  lista inteira vai até 36 (`office/reports.rs`). Nenhum corte agiu nessas listas, e não há lista pronta de exemplo.
- **A frase "de 2 a 7" muda o número.** Repeti seis pedidos com o texto exato do app e o mesmo modelo (Opus 5.6),
  trocando só essa frase, duas vezes cada:

| Pedido | Hoje: "2 a 7" | "2 a 12" | Sem número: "um para cada coisa pedida" |
|---|---|---|---|
| Trocar o texto de um botão | 3 e 3 | 3 e 3 | 1 e 1 |
| Item em andamento | 5 e 5 | 6 e 7 | 1 e 1 |
| Notificações | 6 e 6 | 8 e 7 | 1 e 1 |
| Indicadores | 6 e 6 | 7 e 8 | 4 e 4 |
| Plano do acesso remoto | 6 e 6 | 7 e 7 | 3 e 3 |
| Pedido com 12 partes | 12, em 3 tarefas | 12, em 1 tarefa | 12, em 1 tarefa |

- **O teto também divide trabalho.** Com "2 a 7", o pedido de 12 partes virou três tarefas, nas duas vezes.
- **Uma regra fixa ocupa uma vaga.** "Modelo, contexto, effort e botão de voz continuam" está na memória do Duo e virou
  item em três tarefas.
- **O maestro não recebe medida nenhuma.** O recado manda completar "com o que falta do lado técnico", e o Duo, ao
  aprovar, só é perguntado se falta algo ou se algo foge do pedido. Ninguém pergunta se há item sobrando.

## O que é hipótese

- **O maestro soma mais no Egeon por causa das regras do projeto.** Pela minha leitura, de 1 a 4 itens dele em cada lista
  valem para qualquer tarefa: testes, CHANGELOG, documentos, partir da principal. Combina com os números dos projetos de
  teste, mas não medi trocando o recado dele.
- **O 7 real, contra 5 ou 6 na repetição, vem da conversa anterior e da memória.** A repetição não levou a conversa.
- **O modelo tende a completar a lista.** O botão rendeu 3 itens onde 1 bastava, mas só com a faixa no texto. Sem ela, a
  tendência sumiu. Só testei um modelo.

São poucas tarefas e duas repetições por caso: o sentido é claro, os números exatos não.

## Sugestão

1. **No Duo, trocar a faixa por uma regra:** um item para cada coisa que a pessoa vai conferir; pedido pequeno tem um ou
   dois. O corte em 12 fica só como proteção. A frase que testei enxuga demais (notificações com 1 item perde "não avisar
   com a conversa aberta"), então o texto final precisa pedir também os casos que a pessoa notaria se falhassem.
2. **Tirar da lista o que vale sempre.** Testes, CHANGELOG, documentos, principal atualizada e as regras da memória viram
   "regras da tarefa", que a revisora confere uma vez.
3. **Dar medida ao maestro:** acrescentar só o que muda o resultado ou traz um risco próprio daquela tarefa, juntando os
   parecidos.
4. **Na aprovação, o Duo também corta:** perguntar se algum item repete outro ou é regra que vale sempre.

Só o passo 2, pela minha leitura das listas, levaria 14, 14, 15, 15 e 18 para perto de 10, 12, 12, 11 e 13. Os passos 1, 3
e 4 fariam o resto. Recomendo os quatro juntos, medidos de novo com estes mesmos seis pedidos antes de valer.

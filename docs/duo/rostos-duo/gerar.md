# Os rostos do Duo

As 16 criaturas do grupo **Criaturas** (decisão 140). O outro grupo, **Bichinhos**, usa os 8 desenhos que já
estão no app, em `packages/egeon_ds/assets/avatars/`: caranguejo, slime, água-viva, nuvem maga, besouro, cogumelo,
fantasminha e dragãozinho.

Cada criatura é uma imagem só, `<nome>.png`, da cintura para cima, usada em todo tamanho. Ela já tem folga
em cima e dos lados para o chifre e a orelha não baterem no círculo: não recortar nem pôr margem.

## O que o Julio pediu

- Menos infantil que os primeiros (`../rostos/`), sem trocar o estilo da arte.
- Todos de frente, sem cabeça torta.
- Com roupa e objeto, como os personagens dos componentes.
- "Um pouco mais simpáticos": o olho ganhou um brilho e cada um ganhou um sorriso, no focinho ou no bico.
- Sem zoom: até 48 pixels aparecia só o rosto recortado, e ele achou estranho. Agora é o bicho inteiro sempre.

## Refazer as imagens

As folhas estão no Figma "Egeon — avatares pixel art": nós 25:3 (`sentados.png`), 25:4 (`roupa.png`) e 26:2
(`roupa2.png`). Com as três numa pasta: `python3 receita/gerar.py <pasta das folhas> <saída>`. Precisa de PIL e
numpy, e usa as cores de `../rostos/`.

## Fazer uma criatura nova

Modelo `gpt-image-2.5-flare`, 1536×1024, 8 em 4×2, com um dos pedidos abaixo. Na receita, ela precisa da posição
dos olhos (`ROSTOS`) e da boca (`BOCAS`).

### As 8 primeiras

> A sprite sheet of exactly 8 soft, cute-but-grown-up pixel art avatar portraits arranged in a perfect grid of 4 columns and 2 rows, each centered in its own equal cell with very wide empty margins, none touching, on a transparent background, with no borders, no circles, no text and no labels. Style: clean minimal modern indie pixel art like chat app avatars, low detail (about 32x32 pixel resolution, crisp hard pixels), soft pastel-leaning colors, gentle flat shading, small simple dot eyes, friendly calm expression, rounded simple shapes, NOT dramatic, NOT gritty, no heavy outlines or deep shadows. Characters are mythical creature-folk, young ADULTS with adult proportions (normal head size, defined shoulders), head-and-shoulders bust facing forward, head level, the bust cut flat at the bottom, each wearing simple fantasy adventurer clothes in a muted color that contrasts with its body, each with ONE small hand or paw visible holding a light fantasy prop near the chest. Real animal faces with a snout or beak, no blush.
> Row 1: (1) a teal dragon-folk with cream horns and small ear fins, dark navy cloak with a gold clasp, holding a thin conductor's baton; (2) a moss green hydra-folk, three dragon heads side by side on one pair of shoulders, brown leather vest, holding a rolled scroll; (3) a pale lilac unicorn-folk with a golden horn and purple mane, plum cape, holding a white quill pen; (4) a red kitsune fox-folk with a small cream diamond mark on the forehead and cream-tipped tails fanned behind the shoulders, indigo robe, holding a small glowing paper lantern.
> Row 2: (5) a griffin-folk with a cream eagle head, golden beak and brown wings folded behind the shoulders, forest green cape, holding a brass spyglass; (6) a deep blue kraken-folk with a smooth round octopus head and short tentacles under the chin like a beard, dark captain's coat, one curled tentacle holding a brass compass; (7) an orange and gold phoenix-folk with a bird head, small golden beak and flame crest, burgundy scarf and brown coat, holding a small hourglass; (8) a white pegasus-folk with a sky blue mane and small white wings behind the shoulders, navy messenger vest with a leather strap, holding a sealed letter.

### As outras 8

> A sprite sheet of exactly 8 soft, cute-but-grown-up pixel art avatar portraits arranged in a perfect grid of 4 columns and 2 rows, each centered in its own equal cell with very wide empty margins, none touching, on a transparent background, with no borders, no circles, no text and no labels. Style: clean minimal modern indie pixel art like chat app avatars, low detail (about 32x32 pixel resolution, crisp hard pixels), soft pastel-leaning colors, gentle flat shading, small simple oval dot eyes, rounded simple shapes, NOT dramatic, NOT gritty, no heavy outlines or deep shadows. Every face has a warm, kind, welcoming expression with a small gentle closed-mouth smile. Characters are mythical creature-folk, young ADULTS with adult proportions (normal head size, defined shoulders), head-and-shoulders bust seen straight from the front: head perfectly level and not tilted, both eyes at the same height, snout or beak pointing at the viewer, never in three-quarter view. The bust is cut flat at the bottom. Each wears simple fantasy adventurer clothes in a muted color that contrasts with its body, and has ONE small hand or paw visible holding a light fantasy prop near the chest. Real animal faces with a snout or beak, no blush.
> Row 1: (1) a grey-blue cerberus-folk, three friendly dog heads side by side on one pair of shoulders, all three looking straight at the viewer, pointed ears and lighter muzzles, dark wine cloak with a bronze clasp, holding a ring of old brass keys; (2) a dark brown minotaur-folk, a bull head with curved cream horns, a lighter muzzle and a small gold nose ring, ochre tunic with a leather strap, holding a ball of golden thread; (3) a soft purple owl-folk with two feather horns, a pale face disc, a small golden beak and a pale crescent moon mark on the forehead, midnight blue robe with tiny stars, holding a small open book; (4) a sandy beige sphinx-folk, a lioness face framed by a blue and gold striped egyptian headdress, white linen tunic with a broad turquoise collar, holding a small golden pyramid.
> Row 2: (5) a big fluffy light grey yeti-folk with two small horns and a soft bluish face, moss green knitted scarf and brown vest, holding a steaming wooden mug; (6) a stone grey gargoyle-folk with short horns, pointed ears and small bat wings folded behind the shoulders, dark teal hooded cape, holding a small brass bell; (7) a green cockatrice-folk, a rooster head with a red comb, golden beak and green feathers, a curled reptile tail behind the shoulder, cream shirt with a brown waistcoat, holding a small round hand mirror; (8) a soft pink jackalope-folk, a rabbit with long upright ears and small brown antlers, sage green travel cloak, holding a small potted sprout.

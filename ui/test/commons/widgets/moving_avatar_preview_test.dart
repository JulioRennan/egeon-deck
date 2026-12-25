import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:egeon_deck/commons/utils/agent_avatar.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/pixel_clip.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/pixel_sprite.dart';
import 'package:egeon_deck/commons/widgets/eg/status.dart';
import 'package:egeon_deck/features/node/card/presentation/widgets/card_state.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/avatar_pixels.dart';

const _side = PixelSprite.size;

/// Escreve uma página com os quadros do motor, para ver no navegador sem abrir
/// o app:
///
///     EGEON_AVATAR_PREVIEW=build/avatares-animados.html \
///       fvm flutter test test/commons/widgets/moving_avatar_preview_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final path = Platform.environment['EGEON_AVATAR_PREVIEW'];

  test('exporta a página de prévia', skip: path == null, () async {
    const names = [
      'mago',
      'd-ferreiro',
      'bruxa',
      'oraculo',
      'minerador',
      'slime',
    ];
    const colors = EgeonColors.dark;
    final sprites = <String, Object>{};
    for (final name in names) {
      final sprite = await readSprite(name);
      final clips = <Object>[];
      for (final status in Status.values) {
        final clip = clipOf(status, sprite.rig);
        final tint = cardStatusColor(colors, status).toARGB32();
        final baked = bakeClip(sprite, clip, tint);
        clips.add({
          'png': base64Encode(await _png(baked.frames)),
          'frameOf': baked.frameOf,
          'ms': clip.step.inMilliseconds,
          'loops': clip.loops,
        });
      }
      sprites[name] = {'label': agentAvatars[name], 'clips': clips};
    }
    final running = Status.running;
    final everyone = <Object>[];
    for (final MapEntry(key: name, value: label) in agentAvatars.entries) {
      final sprite = await readSprite(name);
      final clip = clipOf(running, sprite.rig);
      final baked = bakeClip(
        sprite,
        clip,
        cardStatusColor(colors, running).toARGB32(),
      );
      everyone.add({
        'label': label,
        'clip': {
          'png': base64Encode(await _png(baked.frames)),
          'frameOf': baked.frameOf,
          'ms': clip.step.inMilliseconds,
          'loops': clip.loops,
        },
      });
    }
    String css(ui.Color c) =>
        '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';
    final data = jsonEncode({
      'side': _side,
      'sprites': sprites,
      'everyone': everyone,
      'running': running.index,
      'states': [
        for (final s in Status.values)
          {'label': s.label, 'color': css(cardStatusColor(colors, s))},
      ],
    });
    File(path!)
      ..createSync(recursive: true)
      ..writeAsStringSync(
        _page
            .replaceFirst('/*BG*/', css(colors.graphite))
            .replaceFirst('/*CARD*/', css(colors.carbon))
            .replaceFirst('/*TEXT*/', css(colors.textPrimary))
            .replaceFirst('/*DATA*/', data),
      );
  });
}

Future<Uint8List> _png(List<Uint8List> frames) async {
  final bytes = BytesBuilder(copy: false);
  frames.forEach(bytes.add);
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes.takeBytes());
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: _side,
    height: _side * frames.length,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  final image = (await codec.getNextFrame()).image;
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  return Uint8List.sublistView(png!);
}

const _page = '''
<!DOCTYPE html>
<html lang="pt-BR">
<meta charset="utf-8">
<title>Retratos por estado</title>
<style>
  body { margin: 0; padding: 32px; background: /*BG*/; color: /*TEXT*/; font: 14px/1.5 system-ui, sans-serif }
  h1 { font-size: 22px; margin: 0 0 4px }
  p { margin: 0 0 20px; opacity: .7; max-width: 70ch }
  nav { display: flex; flex-wrap: wrap; gap: 8px; margin-bottom: 24px }
  button { font: inherit; color: inherit; background: /*CARD*/; border: 1px solid #ffffff22; border-radius: 8px; padding: 6px 12px; cursor: pointer }
  button[aria-pressed=true] { border-color: currentColor }
  main { display: grid; grid-template-columns: repeat(auto-fill, minmax(190px, 1fr)); gap: 16px }
  figure { margin: 0; padding: 16px; background: /*CARD*/; border-radius: 12px; cursor: pointer }
  .row { display: flex; align-items: end; gap: 14px }
  figcaption { margin-top: 10px; display: flex; gap: 8px; align-items: center }
  i { width: 8px; height: 8px; border-radius: 50% }
  small { margin-left: auto; opacity: .6 }
  .mini { border-radius: 10px }
</style>
<h1>Retratos por estado</h1>
<p>Grande: ampliado. Pequeno: 40 px, como no card. Os que tocam uma vez só repetem aqui a cada 2 s parados; clique num deles para tocar já.</p>
<nav></nav>
<main></main>
<script>
const D = /*DATA*/;
const nav = document.querySelector('nav'), main = document.querySelector('main');
let live = [];
function show(name) {
  for (const b of nav.children) b.setAttribute('aria-pressed', b.dataset.name === name);
  main.replaceChildren();
  const items = name === '*'
    ? D.everyone.map(e => ({ clip: e.clip, label: e.label, color: D.states[D.running].color }))
    : D.sprites[name].clips.map((clip, i) => ({ clip, ...D.states[i] }));
  live = items.map((state) => {
    const clip = state.clip, fig = document.createElement('figure');
    fig.innerHTML = '<div class="row"><canvas></canvas><canvas class="mini"></canvas></div><figcaption><i></i><span></span><small></small></figcaption>';
    fig.querySelector('i').style.background = state.color;
    fig.querySelector('span').textContent = state.label;
    fig.querySelector('small').textContent = clip.loops ? 'contínua' : 'uma vez';
    const views = [...fig.querySelectorAll('canvas')].map((c, k) => {
      const px = k ? 40 : 112, dpr = window.devicePixelRatio || 1;
      c.width = c.height = px * dpr; c.style.width = c.style.height = px + 'px';
      const g = c.getContext('2d'); g.imageSmoothingQuality = 'high'; return g;
    });
    const image = new Image(); image.src = 'data:image/png;base64,' + clip.png;
    const item = { clip, views, image, start: performance.now(), drawn: -1 };
    fig.onclick = () => { item.start = performance.now(); };
    main.append(fig);
    return item;
  });
}
function tick(now) {
  for (const it of live) {
    if (!it.image.complete) continue;
    const n = it.clip.frameOf.length;
    let step = Math.max(0, Math.floor((now - it.start) / it.clip.ms));
    if (it.clip.loops) step %= n;
    else { if (step > n + 2000 / it.clip.ms) { it.start = now; step = 0; } step = Math.min(step, n - 1); }
    const f = it.clip.frameOf[step];
    if (f === it.drawn) continue;
    it.drawn = f;
    for (const g of it.views) {
      g.clearRect(0, 0, g.canvas.width, g.canvas.height);
      g.drawImage(it.image, 0, f * D.side, D.side, D.side, 0, 0, g.canvas.width, g.canvas.height);
    }
  }
  requestAnimationFrame(tick);
}
for (const [name, s] of [['*', { label: 'Todos trabalhando' }], ...Object.entries(D.sprites)]) {
  const b = document.createElement('button');
  b.dataset.name = name; b.textContent = s.label; b.onclick = () => show(name); nav.append(b);
}
show('*');
requestAnimationFrame(tick);
</script>
</html>
''';

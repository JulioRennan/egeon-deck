/// O script que a prévia web injeta na página (decisão 98), embutido aqui e
/// não num pacote: o console (avisos e erros) e o "escolher elemento".
///
/// Fala com o app por `window.webkit.messageHandlers.egeon.postMessage`, ou
/// por `window.egeonHost` no Android:
/// - `{type: 'console', level: 'warn'|'error', text}`
/// - `{type: 'pick', tag, label, selector, html, file?, line?}`
/// - `{type: 'pickCancel'}` (Esc com o modo ligado)
///
/// E o app o comanda por `window.__egeon.pick(true|false)` e
/// `window.__egeon.clear()`; `window.__egeon.wide(true|false)` mostra no celular
/// a largura do computador. As cores vêm do tema, já em CSS.
String webInspectorScript({
  required String outline,
  required String label,
  required String labelText,
  required String veil,
}) =>
    '''
(() => {
  if (window.__egeon) return;
  const post = (m) => {
    try {
      if (window.egeonHost) window.egeonHost.postMessage(JSON.stringify(m));
      else window.webkit.messageHandlers.egeon.postMessage(m);
    } catch (_) {}
  };
  const text = (args) => Array.from(args).map((a) => {
    if (a instanceof Error) return a.stack || a.message;
    if (typeof a === 'object') { try { return JSON.stringify(a); } catch (_) {} }
    return String(a);
  }).join(' ').slice(0, 2000);
  for (const level of ['warn', 'error']) {
    const original = console[level];
    console[level] = function () {
      post({type: 'console', level, text: text(arguments)});
      return original.apply(this, arguments);
    };
  }
  addEventListener('error', (e) => post({
    type: 'console', level: 'error',
    text: (e.message || 'erro') + (e.filename ? ' (' + e.filename + ':' + e.lineno + ')' : ''),
  }));
  addEventListener('unhandledrejection', (e) => post({
    type: 'console', level: 'error', text: 'promessa rejeitada: ' + text([e.reason]),
  }));

  const classes = (el) => Array.from(el.classList || []).filter((c) => c.length < 40).slice(0, 2);
  const name = (el) => [el.tagName.toLowerCase(), ...classes(el)].join('.');
  const selector = (el) => {
    const parts = [];
    for (let n = el; n && n.nodeType === 1 && parts.length < 4; n = n.parentElement) {
      if (n.id) { parts.unshift('#' + CSS.escape(n.id)); break; }
      let part = n.tagName.toLowerCase();
      const cls = classes(n);
      if (cls.length) part += '.' + cls.map((c) => CSS.escape(c)).join('.');
      const parent = n.parentElement;
      if (parent) {
        const same = Array.from(parent.children).filter((c) => c.tagName === n.tagName);
        if (same.length > 1) part += ':nth-of-type(' + (same.indexOf(n) + 1) + ')';
      }
      parts.unshift(part);
    }
    return parts.join(' > ');
  };
  // De onde o elemento veio, quando a página diz: plugins de dev
  // (data-inspector-*, data-source) ou o _debugSource do React em dev.
  const source = (el) => {
    const inspector = el.closest('[data-inspector-relative-path]');
    if (inspector) {
      return {
        file: inspector.getAttribute('data-inspector-relative-path'),
        line: parseInt(inspector.getAttribute('data-inspector-line') || '', 10) || null,
      };
    }
    const tagged = el.closest('[data-source]');
    if (tagged) {
      const m = /^(.*?):(\\d+)(?::\\d+)?\$/.exec(tagged.getAttribute('data-source') || '');
      if (m) return {file: m[1], line: parseInt(m[2], 10)};
    }
    for (let n = el; n; n = n.parentElement) {
      const key = Object.keys(n).find((k) => k.startsWith('__reactFiber\$'));
      if (!key) continue;
      for (let f = n[key]; f; f = f.return) {
        const s = f._debugSource;
        if (s && s.fileName) return {file: s.fileName, line: s.lineNumber || null};
      }
      break;
    }
    return null;
  };
  const describe = (el) => {
    const where = source(el);
    const html = el.outerHTML || '';
    return {
      tag: el.tagName.toLowerCase(),
      label: name(el),
      selector: selector(el),
      html: html.length > 400 ? html.slice(0, 400) + '…' : html,
      file: where ? where.file : null,
      line: where ? where.line : null,
    };
  };

  let picking = false;
  let box = null;
  let tag = null;
  const draw = (el) => {
    if (!box) {
      box = document.createElement('div');
      box.style.cssText = 'position:fixed;pointer-events:none;z-index:2147483647;' +
        'outline:2px solid $outline;outline-offset:2px;background:$veil;border-radius:2px';
      tag = document.createElement('div');
      tag.style.cssText = 'position:fixed;pointer-events:none;z-index:2147483647;' +
        'font:11px/16px ui-monospace,Menlo,monospace;padding:2px 6px;border-radius:4px;' +
        'background:$label;color:$labelText;white-space:nowrap';
      document.documentElement.append(box, tag);
    }
    const r = el.getBoundingClientRect();
    Object.assign(box.style, {left: r.left + 'px', top: r.top + 'px', width: r.width + 'px', height: r.height + 'px'});
    const d = describe(el);
    const file = d.file ? d.file.split('/').pop() + (d.line ? ':' + d.line : '') : null;
    tag.textContent = file ? d.label + ' · ' + file : d.label;
    Object.assign(tag.style, {left: Math.max(0, r.left - 2) + 'px', top: Math.max(0, r.top - 26) + 'px'});
  };
  const clear = () => {
    if (box) box.remove();
    if (tag) tag.remove();
    box = null;
    tag = null;
  };
  const target = (e) => (e.target && e.target.nodeType === 1 && e.target !== box && e.target !== tag) ? e.target : null;
  addEventListener('mousemove', (e) => { if (picking && target(e)) draw(target(e)); }, true);
  for (const kind of ['mousedown', 'mouseup', 'pointerdown', 'pointerup']) {
    addEventListener(kind, (e) => { if (picking) { e.preventDefault(); e.stopPropagation(); } }, true);
  }
  addEventListener('click', (e) => {
    if (!picking) return;
    e.preventDefault();
    e.stopPropagation();
    const el = target(e);
    if (!el) return;
    picking = false;
    draw(el);
    post({type: 'pick', ...describe(el)});
  }, true);
  // No dedo: tocar escolhe, tocar em outro troca e arrastar rola. O WebKit do
  // iPhone não manda clique de elemento que não é clicável, então vale o toque.
  // Sem etiqueta: ela cobre o vizinho, e o app diz o nome embaixo.
  let from = null;
  let held = null;
  const outline = (el) => {
    draw(el);
    tag.style.display = 'none';
  };
  const under = (p) => {
    const el = document.elementFromPoint(p.x, p.y);
    return el && el !== box && el !== tag ? el : null;
  };
  const back = () => { if (held && held.isConnected) outline(held); else clear(); };
  addEventListener('touchstart', (e) => {
    if (!picking) return;
    e.stopImmediatePropagation();
    const t = e.touches[0];
    from = e.touches.length === 1 ? {x: t.clientX, y: t.clientY} : null;
    const el = from && under(from);
    if (el) outline(el);
  }, {capture: true, passive: true});
  addEventListener('touchmove', (e) => {
    if (!picking || !from) return;
    const t = e.touches[0];
    if (Math.hypot(t.clientX - from.x, t.clientY - from.y) > 10) { from = null; back(); }
  }, {capture: true, passive: true});
  addEventListener('touchcancel', () => {
    if (picking && from) { from = null; back(); }
  }, {capture: true, passive: true});
  addEventListener('touchend', (e) => {
    if (!picking || !from) return;
    e.preventDefault();
    e.stopImmediatePropagation();
    const el = under(from);
    from = null;
    if (!el) return;
    held = el;
    outline(el);
    post({type: 'pick', ...describe(el)});
  }, {capture: true, passive: false});
  for (const kind of ['scroll', 'resize']) {
    addEventListener(kind, () => { if (held && box) back(); }, {capture: true, passive: true});
  }

  // A largura do computador vale também para a página que recarregar.
  const wideKey = '__egeonWide';
  const wide = (on) => {
    try {
      if (on) sessionStorage.setItem(wideKey, '1');
      else sessionStorage.removeItem(wideKey);
    } catch (_) {}
    let meta = document.querySelector('meta[name="viewport"]');
    if (on) {
      if (!meta) {
        meta = document.createElement('meta');
        meta.name = 'viewport';
        (document.head || document.documentElement).append(meta);
      }
      if (meta.dataset.egeon === undefined) meta.dataset.egeon = meta.content;
      const fits = Math.min(screen.width, screen.height) / 1280;
      meta.content = 'width=1280, initial-scale=' + fits.toFixed(3);
    } else if (meta && meta.dataset.egeon !== undefined) {
      meta.content = meta.dataset.egeon || 'width=device-width, initial-scale=1';
      delete meta.dataset.egeon;
    }
  };
  try {
    if (sessionStorage.getItem(wideKey)) addEventListener('DOMContentLoaded', () => wide(true));
  } catch (_) {}
  addEventListener('keydown', (e) => {
    if (picking && e.key === 'Escape') {
      picking = false;
      clear();
      post({type: 'pickCancel'});
    }
  }, true);
  window.__egeon = {
    pick: (on) => { picking = !!on; held = null; if (!on) clear(); },
    clear,
    wide,
  };
})();
''';

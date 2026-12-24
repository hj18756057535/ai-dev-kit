async (n) => {
  const s = document.querySelector('.slidev-page-' + n);
  if (!s) throw new Error('Slide container not found for page ' + n);
  const lay = s.querySelector('.slidev-layout');
  if (!lay) throw new Error('Slide layout not found for page ' + n);

  // Force final resting state so v-click hidden blocks are captured at exact final geometry
  let styleEl = document.getElementById('__fii_export_override__');
  if (!styleEl) {
    styleEl = document.createElement('style');
    styleEl.id = '__fii_export_override__';
    styleEl.textContent = `
      *, *::before, *::after {
        transition: none !important;
        animation: none !important;
      }
      .slidev-vclick-hidden,
      .fii-step.slidev-vclick-hidden,
      .fii-step.slidev-vclick-hidden[data-anim] {
        opacity: 1 !important;
        translate: none !important;
        transform: none !important;
        scale: none !important;
        clip-path: none !important;
        visibility: visible !important;
        pointer-events: auto !important;
      }
    `;
    document.head.appendChild(styleEl);
  }

  // Wait two frames for layout flush after revealing hidden steps
  await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)));

  const lb = lay.getBoundingClientRect();
  const k = lb.width / 1920;
  const X = v => (v - lb.left) / k;
  const Y = v => (v - lb.top) / k;
  const L = v => v / k;
  const out = [];

  const col = c => {
    const m = c && c.match(/rgba?\(([^)]+)\)/);
    if (!m) return null;
    const p = m[1].split(/[\s,\/]+/).filter(Boolean).map(Number);
    const a = p.length > 3 ? p[3] : 1;
    if (a === 0 || Number.isNaN(a)) return null;
    return {
      hex: p.slice(0, 3).map(v => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, '0')).join(''),
      a,
    };
  };

  const parseLinearGradient = bgImg => {
    if (!bgImg || !bgImg.includes('linear-gradient')) return null;
    const start = bgImg.indexOf('linear-gradient(');
    if (start < 0) return null;
    let depth = 0, end = -1;
    for (let i = start + 15; i < bgImg.length; i++) {
      if (bgImg[i] === '(') depth++;
      else if (bgImg[i] === ')') {
        depth--;
        if (depth === 0) { end = i; break; }
      }
    }
    if (end < 0) return null;
    const inner = bgImg.slice(start + 16, end);
    // Split top-level commas
    const parts = [];
    let cur = '', d = 0;
    for (const ch of inner) {
      if (ch === '(') d++;
      else if (ch === ')') d--;
      if (ch === ',' && d === 0) { parts.push(cur.trim()); cur = ''; }
      else cur += ch;
    }
    if (cur.trim()) parts.push(cur.trim());
    if (parts.length < 2) return null;

    let angle = 180;
    let idx = 0;
    const first = parts[0];
    if (/deg$/.test(first)) { angle = parseFloat(first); idx = 1; }
    else if (first.startsWith('to ')) {
      const dir = first.slice(3).trim();
      const map = { right: 90, left: 270, bottom: 180, top: 0, 'bottom right': 135, 'top right': 45 };
      angle = map[dir] ?? 180;
      idx = 1;
    }
    const stops = [];
    const rawStops = parts.slice(idx);
    rawStops.forEach((st, i) => {
      const cm = st.match(/rgba?\([^)]+\)/);
      if (!cm) return;
      const c = col(cm[0]);
      if (!c) return;
      const pm = st.slice(cm.index + cm[0].length).match(/([\d.]+)%/);
      const pos = pm ? parseFloat(pm[1]) / 100 : (rawStops.length > 1 ? i / (rawStops.length - 1) : 0);
      stops.push({ c, pos });
    });
    return stops.length >= 2 ? { angle, stops } : null;
  };

  const shadowOf = cs => {
    const v = cs.boxShadow;
    if (!v || v === 'none') return null;
    const m = v.match(/(rgba?\([^)]+\))\s+(-?[\d.]+)px\s+(-?[\d.]+)px\s+([\d.]+)px/);
    if (!m) return null;
    return { c: col(m[1]), dx: +m[2], dy: +m[3], blur: +m[4] };
  };

  const clipCorners = (el, x, y, w, h) => {
    let a = el.parentElement;
    while (a && a !== lay) {
      const acs = getComputedStyle(a);
      if (acs.overflow === 'hidden' && parseFloat(acs.borderTopLeftRadius) > 0) {
        const r = a.getBoundingClientRect();
        const bw = parseFloat(acs.borderLeftWidth) || 0;
        const ax = X(r.left) + bw, ay = Y(r.top) + bw, aw = L(r.width) - 2 * bw, ah = L(r.height) - 2 * bw;
        const near = (p, q) => Math.abs(p - q) < 1.8;
        const L0 = near(x, ax), R0 = near(x + w, ax + aw), T0 = near(y, ay), B0 = near(y + h, ay + ah);
        const corners = [T0 && L0, T0 && R0, B0 && R0, B0 && L0];
        if (corners.some(Boolean)) return { corners, rad: Math.max(0, parseFloat(acs.borderTopLeftRadius) - bw) };
        return null;
      }
      a = a.parentElement;
    }
    return null;
  };

  const fontOf = cs => ({
    fs: parseFloat(cs.fontSize),
    lh: cs.lineHeight === 'normal' ? parseFloat(cs.fontSize) * 1.2 : parseFloat(cs.lineHeight),
    fw: parseInt(cs.fontWeight, 10) || 400,
    color: col(cs.color),
    ls: cs.letterSpacing === 'normal' ? 0 : parseFloat(cs.letterSpacing) || 0,
  });

  const attachMeta = (item, ctx) => {
    if (ctx.step) {
      item.step = ctx.step;
      item.anim = ctx.anim || 'fade';
    }
    if (ctx.morph) {
      item.morph = ctx.morph;
    }
    return item;
  };

  const hasVisualBox = (cs) => {
    if (col(cs.backgroundColor)) return true;
    if (parseLinearGradient(cs.backgroundImage)) return true;
    if (shadowOf(cs)) return true;
    for (const sd of ['Top', 'Right', 'Bottom', 'Left']) {
      const bw = parseFloat(cs['border' + sd + 'Width']) || 0;
      const st = cs['border' + sd + 'Style'];
      if (bw > 0 && st !== 'none' && st !== 'hidden' && col(cs['border' + sd + 'Color'])) return true;
    }
    return false;
  };

  const isInlineFlowChild = (child) => {
    if (child.nodeType !== 1) return false;
    if (child.tagName === 'BR') return true;
    const cs = getComputedStyle(child);
    if (cs.display !== 'inline') return false;
    if (child.dataset && (child.dataset.step || child.dataset.morph)) return false;
    if (hasVisualBox(cs)) return false;
    if ((parseFloat(cs.paddingLeft) || 0) > 1 || (parseFloat(cs.paddingRight) || 0) > 1) return false;
    const before = getComputedStyle(child, '::before').content;
    const after = getComputedStyle(child, '::after').content;
    if ((before && before !== 'none' && before !== 'normal') || (after && after !== 'none' && after !== 'normal')) return false;
    return true;
  };

  const box = (el, cs, r, ctx) => {
    const x = X(r.left), y = Y(r.top), w = L(r.width), h = L(r.height);
    if (w < 0.5 || h < 0.5) return;
    const bg = col(cs.backgroundColor);
    const grad = parseLinearGradient(cs.backgroundImage);
    const sides = ['Top', 'Right', 'Bottom', 'Left'].map(sd => ({
      w: parseFloat(cs['border' + sd + 'Width']) || 0,
      c: col(cs['border' + sd + 'Color']),
      st: cs['border' + sd + 'Style'],
    }));
    const vis = sides.map(b => b.w > 0 && b.c && b.st !== 'none' && b.st !== 'hidden');
    const uniform = vis.every(Boolean) && sides.every(b => b.w === sides[0].w && b.c.hex === sides[0].c.hex && b.st === sides[0].st);
    const rad = Math.min(parseFloat(cs.borderTopLeftRadius) || 0, w / 2, h / 2);
    const sh = shadowOf(cs);
    if (bg || grad || uniform || sh) {
      out.push(attachMeta({
        t: 'rect', x, y, w, h, fill: bg, grad, rad,
        line: uniform ? { w: sides[0].w, c: sides[0].c, dash: sides[0].st } : null,
        shadow: sh, clip: rad ? null : clipCorners(el, x, y, w, h), cls: String(el.className || ''),
      }, ctx));
    }
    if (!uniform) {
      sides.forEach((b, i) => {
        if (!vis[i]) return;
        const lw = b.w;
        const seg = [
          [x, y + lw / 2, x + w, y + lw / 2],
          [x + w - lw / 2, y, x + w - lw / 2, y + h],
          [x, y + h - lw / 2, x + w, y + h - lw / 2],
          [x + lw / 2, y, x + lw / 2, y + h],
        ][i];
        out.push(attachMeta({ t: 'line', seg, w: lw, c: b.c, dash: b.st }, ctx));
      });
    }
  };

  const pseudo = (el, which, r, ctx) => {
    const pcs = getComputedStyle(el, which);
    const content = pcs.content;
    if (!content || content === 'none' || content === 'normal' || pcs.display === 'none') return null;
    let txt = '';
    try { txt = JSON.parse(content); } catch (e) { txt = content.replace(/^["']|["']$/g, ''); }
    if (pcs.position !== 'absolute') return { inline: txt, font: fontOf(pcs) };
    const ecs = getComputedStyle(el);
    const ox = X(r.left) + (parseFloat(ecs.borderLeftWidth) || 0);
    const oy = Y(r.top) + (parseFloat(ecs.borderTopWidth) || 0);
    const x = ox + parseFloat(pcs.left), y = oy + parseFloat(pcs.top);
    const w = parseFloat(pcs.width), h = parseFloat(pcs.height);
    if (Number.isNaN(x) || Number.isNaN(y) || Number.isNaN(w) || Number.isNaN(h)) return null;
    if (txt) {
      const f = fontOf(pcs);
      out.push(attachMeta({
        t: 'text', align: 'left',
        lines: [{ text: txt, x, x1: x + w, top: y + (f.lh - f.fs) / 2, bottom: y + (f.lh + f.fs) / 2, runs: [{ text: txt, ...f }] }],
        ...f, cx0: x, cx1: x + w, cls: 'pseudo',
      }, ctx));
    } else if ((pcs.clipPath || '').includes('polygon')) {
      out.push(attachMeta({ t: 'tri', x, y, w, h, fill: col(pcs.backgroundColor) }, ctx));
    } else {
      out.push(attachMeta({
        t: 'rect', x, y, w, h, fill: col(pcs.backgroundColor),
        rad: Math.min(parseFloat(pcs.borderTopLeftRadius) || 0, w / 2, h / 2),
        line: null, shadow: null, clip: null, cls: 'pseudo',
      }, ctx));
    }
    return null;
  };

  const collectTextNodes = (el, consumed) => {
    const items = [];
    const visit = (node, styleEl) => {
      for (const ch of node.childNodes) {
        if (ch.nodeType === 3) {
          if (ch.textContent && ch.textContent.trim()) {
            items.push({ node: ch, styleEl });
          }
        } else if (ch.nodeType === 1 && isInlineFlowChild(ch)) {
          if (ch.tagName === 'BR') continue;
          consumed.add(ch);
          visit(ch, ch);
        }
      }
    };
    // Only consume inline children if element itself has direct text or unboxed inline children
    const hasDirectText = [...el.childNodes].some(nd => nd.nodeType === 3 && nd.textContent.trim());
    const hasInlineOnly = [...el.childNodes].some(nd => nd.nodeType === 1 && nd.tagName !== 'BR' && isInlineFlowChild(nd));
    if (!hasDirectText && !hasInlineOnly) return items;
    visit(el, el);
    return items;
  };

  const extractText = (el, cs, r, prefix, ctx, consumed) => {
    const entries = collectTextNodes(el, consumed);
    if (!entries.length) return;
    const range = document.createRange();
    const lines = [];
    let cur = null;

    const styleCache = new Map();
    const getFont = (nodeEl) => {
      if (!styleCache.has(nodeEl)) styleCache.set(nodeEl, fontOf(getComputedStyle(nodeEl)));
      return styleCache.get(nodeEl);
    };
    const sameRun = (a, b) =>
      a.fs === b.fs && a.fw === b.fw && a.ls === b.ls &&
      ((a.color && b.color && a.color.hex === b.color.hex && a.color.a === b.color.a) || (!a.color && !b.color));

    for (const { node, styleEl } of entries) {
      const f = getFont(styleEl);
      const t = node.textContent;
      for (let i = 0; i < t.length; i++) {
        range.setStart(node, i);
        range.setEnd(node, i + 1);
        const rects = range.getClientRects();
        if (!rects.length) continue;
        const rc = rects[0];
        if (rc.width === 0) continue;
        const top = Y(rc.top), bottom = Y(rc.bottom), left = X(rc.left), right = X(rc.right);
        const mid = (top + bottom) / 2;
        if (!cur || Math.abs(mid - (cur.top + cur.bottom) / 2) > Math.max(bottom - top, cur.bottom - cur.top) * 0.55) {
          cur = { top, bottom, x: left, x1: right, text: '', runs: [] };
          lines.push(cur);
        }
        cur.text += t[i];
        cur.x = Math.min(cur.x, left);
        cur.x1 = Math.max(cur.x1, right);
        cur.top = Math.min(cur.top, top);
        cur.bottom = Math.max(cur.bottom, bottom);
        const lastRun = cur.runs[cur.runs.length - 1];
        if (lastRun && sameRun(lastRun, f)) {
          lastRun.text += t[i];
        } else {
          cur.runs.push({ text: t[i], fs: f.fs, fw: f.fw, ls: f.ls, color: f.color });
        }
      }
    }

    const cleanLines = [];
    for (const l of lines) {
      l.text = l.text.replace(/\s+/g, ' ').trim();
      if (!l.text) continue;
      // Clean run whitespace edges
      const runs = [];
      l.runs.forEach((rn, idx) => {
        let s = rn.text.replace(/\s+/g, ' ');
        if (idx === 0) s = s.replace(/^\s+/, '');
        if (idx === l.runs.length - 1) s = s.replace(/\s+$/, '');
        if (s) runs.push({ ...rn, text: s });
      });
      l.runs = runs;
      cleanLines.push(l);
    }
    if (!cleanLines.length) return;

    const pl = (parseFloat(cs.paddingLeft) || 0) + (parseFloat(cs.borderLeftWidth) || 0);
    const pr = (parseFloat(cs.paddingRight) || 0) + (parseFloat(cs.borderRightWidth) || 0);
    const cx0 = X(r.left) + pl;
    const cx1 = X(r.right) - pr;
    const baseFont = fontOf(cs);

    if (prefix) {
      cleanLines[0].text = prefix + cleanLines[0].text;
      cleanLines[0].x = cx0;
      if (cleanLines[0].runs.length) {
        cleanLines[0].runs[0].text = prefix + cleanLines[0].runs[0].text;
      }
    }

    const ta = cs.textAlign;
    const role = el.matches('.hd h1') ? 'title'
      : el.matches('.hd .sub') ? 'subtitle'
      : el.matches('.take') ? 'takeaway'
      : el.matches('.cv h1, .cv-brand, .ed h1, .toc-title') ? 'display'
      : 'body';

    out.push(attachMeta({
      t: 'text',
      align: (ta === 'center' || ta === '-webkit-center') ? 'center' : (ta === 'right' || ta === 'end') ? 'right' : 'left',
      lines: cleanLines,
      ...baseFont,
      cx0, cx1,
      title: role === 'title',
      role,
      cls: String(el.className || el.tagName),
    }, ctx));
  };

  const extractImage = async (el, cs, r, ctx) => {
    const x0 = X(r.left), y0 = Y(r.top), bw = L(r.width), bh = L(r.height);
    if (bw < 2 || bh < 2) return;
    if (!el.complete || !el.naturalWidth || !el.naturalHeight) throw new Error('Missing image on slide ' + n);

    // Respect object-fit: contain box calculation
    let x = x0, y = y0, w = bw, h = bh;
    const fit = cs.objectFit || 'fill';
    if (fit === 'contain' || fit === 'scale-down') {
      const natRatio = el.naturalWidth / el.naturalHeight;
      const boxRatio = bw / bh;
      if (natRatio > boxRatio) {
        h = bw / natRatio;
        y = y0 + (bh - h) / 2;
      } else {
        w = bh * natRatio;
        x = x0 + (bw - w) / 2;
      }
    }

    const scale = Math.min(2, Math.max(1, 2400 / Math.max(el.naturalWidth, el.naturalHeight)));
    const cw = Math.max(1, Math.round(el.naturalWidth * (fit === 'contain' ? Math.min(scale, 1) : 1)));
    const ch = Math.max(1, Math.round(el.naturalHeight * (fit === 'contain' ? Math.min(scale, 1) : 1)));
    const canvas = document.createElement('canvas');
    canvas.width = Math.min(el.naturalWidth, 2400);
    canvas.height = Math.round(canvas.width * el.naturalHeight / el.naturalWidth);
    const g = canvas.getContext('2d');
    g.drawImage(el, 0, 0, canvas.width, canvas.height);
    try {
      const dataUrl = canvas.toDataURL('image/png');
      out.push(attachMeta({ t: 'img', x, y, w, h, dataUrl, cls: String(el.className || 'IMG') }, ctx));
    } catch (e) {
      throw new Error('Image cannot be exported on slide ' + n + ': ' + e.message);
    }
  };

  const extractSvg = async (el, r, ctx) => {
    const x = X(r.left), y = Y(r.top), w = L(r.width), h = L(r.height);
    if (w < 4 || h < 4) return;
    const clone = el.cloneNode(true);
    clone.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
    clone.setAttribute('width', String(Math.round(w)));
    clone.setAttribute('height', String(Math.round(h)));
    const xml = new XMLSerializer().serializeToString(clone);
    const blob = new Blob([xml], { type: 'image/svg+xml;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    try {
      const img = await new Promise((resolve, reject) => {
        const im = new Image();
        im.onload = () => resolve(im);
        im.onerror = reject;
        im.src = url;
      });
      const scale = 2;
      const canvas = document.createElement('canvas');
      canvas.width = Math.min(2400, Math.round(w * scale));
      canvas.height = Math.min(1800, Math.round(h * scale));
      const g = canvas.getContext('2d');
      g.drawImage(img, 0, 0, canvas.width, canvas.height);
      const dataUrl = canvas.toDataURL('image/png');
      out.push(attachMeta({ t: 'img', x, y, w, h, dataUrl, cls: 'SVG' }, ctx));
    } catch (e) {
      throw new Error('SVG cannot be exported on slide ' + n + ': ' + e.message);
    } finally {
      URL.revokeObjectURL(url);
    }
  };

  const consumed = new Set();

  const walk = async (el, parentCtx) => {
    if (consumed.has(el)) return;
    const cs = getComputedStyle(el);
    if (cs.display === 'none' || cs.visibility === 'hidden') return;
    if (el.classList.contains('foot')) return;

    const ctx = { ...parentCtx };
    if (el.dataset && el.dataset.step) {
      const st = parseInt(el.dataset.step, 10);
      if (st > 0) {
        ctx.step = st;
        ctx.anim = el.dataset.anim || 'fade';
      }
    }
    if (el.dataset && el.dataset.morph) {
      ctx.morph = el.dataset.morph;
    }

    const r = el.getBoundingClientRect();

    const frame = { x: X(r.left), y: Y(r.top), w: L(r.width), h: L(r.height) };
    if (el.matches('table.fii-table') && !el.querySelector('[colspan],[rowspan]')) {
      const rows = Array.from(el.rows, row => ({
        height: L(row.getBoundingClientRect().height),
        cells: Array.from(row.cells, cell => {
          const style = getComputedStyle(cell);
          return { text: cell.innerText, width: L(cell.getBoundingClientRect().width),
            fill: col(style.backgroundColor), align: style.textAlign,
            padding: parseFloat(style.paddingLeft), ...fontOf(style) };
        }),
      }));
      out.push(attachMeta({ t: 'table', ...frame, rows }, ctx));
      return;
    }
    if (el.dataset.fiiChart) {
      out.push(attachMeta({ t: 'chart', ...frame, chart: JSON.parse(el.dataset.fiiChart) }, ctx));
      return;
    }
    if (el.tagName === 'IMG') {
      box(el, cs, r, ctx);
      await extractImage(el, cs, r, ctx);
      return;
    }
    if (el.tagName && el.tagName.toLowerCase() === 'svg') {
      await extractSvg(el, r, ctx);
      return;
    }

    box(el, cs, r, ctx);
    const before = pseudo(el, '::before', r, ctx);
    extractText(el, cs, r, before && before.inline ? before.inline : '', ctx, consumed);
    for (const ch of el.children) {
      await walk(ch, ctx);
    }
    pseudo(el, '::after', r, ctx);
  };

  for (const ch of lay.children) {
    await walk(ch, {});
  }

  const fiiLayout = lay.dataset.fiiLayout
    || (lay.classList.contains('cover') ? 'cover'
      : lay.classList.contains('toc') ? 'toc'
      : lay.classList.contains('section') ? 'section'
      : lay.classList.contains('end') ? 'end'
      : 'content');

  return {
    n,
    total: Number(lay.querySelector('.foot b')?.textContent?.split('/')[1]) || 0,
    cls: lay.className,
    layout: fiiLayout,
    lang: lay.dataset.fiiLang || 'zh-CN',
    transition: lay.dataset.fiiTransition || 'fade',
    k,
    items: out,
  };
}

/* Helpers run.ps1 loads into a DataVidhya Architecture Design, Data Modeling or Coding Problems page. Reads the page; never submits anything. */
window.DV = (() => {
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const vis = (e) => { const r = e.getBoundingClientRect(); return r.width > 0 && r.height > 0; };
  const txt = (e) => (e.innerText || '').trim();
  const tab = (name) => [...document.querySelectorAll('button')].find((b) => vis(b) && txt(b) === name);
  // The scrolling area under the Question / Solution / Submissions tabs (the page also holds a hidden copy)
  function panel() {
    let p = tab('Solution');
    while (p && p !== document.body) {
      p = p.parentElement;
      const s = p && [...p.querySelectorAll('.overflow-y-auto')].find(vis);
      if (s) return s;
    }
    return null;
  }
  const loginPrompt = () => [...document.querySelectorAll('h1,h2,h3,h4,h5,p,div,span')]
    .some((e) => vis(e) && !e.children.length && /^sign in to continue$/i.test(txt(e)));
  const signedOut = () => loginPrompt() || [...document.querySelectorAll('a,button,div,span,p')]
    .some((e) => vis(e) && !e.children.length && /^log ?in$/i.test(txt(e)));
  async function settle(fn, timeout = 20000) {
    const t0 = Date.now(); let last = null;
    while (Date.now() - t0 < timeout) {
      const v = fn(); if (v && v === last) return v;
      last = v; await sleep(800);
    }
    return last;
  }
  function html(root) {
    const c = root.cloneNode(true);
    c.querySelectorAll('button, script, style').forEach((x) => x.remove());
    c.querySelectorAll('img').forEach((i) => { if (i.getAttribute('src')) i.setAttribute('src', new URL(i.getAttribute('src'), location.href).href); });
    return c.innerHTML;
  }
  async function question() {
    const ready = await settle(() => { const p = panel(); return p && p.querySelector('.wmde-markdown') ? String(p.innerText.length) : null; });
    if (!ready) return { error: 'question did not render' };
    const p = panel();
    for (const b of [...p.querySelectorAll('button')]) {
      const t = txt(b).replace(/\s+/g, ' ');
      const closed = !b.nextElementSibling;
      if (closed && (/^(\d+ )?Hint \d+$/.test(t) || /^Not sure where to start/.test(t))) { b.click(); await sleep(250); }
    }
    const rec = { url: location.origin + location.pathname, slug: location.pathname.split('/').filter(Boolean).pop(),
      title: txt(p.querySelector('h1')), difficulty: '', sections: [], hints: [], guide: [] };
    const chip = [...p.querySelectorAll('span')].find((s) => /^(EASY|MEDIUM|HARD)$/i.test(txt(s)));
    rec.difficulty = chip ? txt(chip).toLowerCase() : 'unknown';
    for (const h of p.querySelectorAll('h3')) {
      if (h.closest('.wmde-markdown')) continue;
      if (/^hints$/i.test(txt(h))) {
        rec.hints = [...h.parentElement.querySelectorAll('.wmde-markdown')].map((m) => m.innerHTML);
      } else {
        const m = h.parentElement.querySelector('.wmde-markdown');
        if (m) rec.sections.push({ title: h.textContent.trim(), html: m.innerHTML });
      }
    }
    rec.hintCount = [...p.querySelectorAll('button')].filter((b) => /Hint \d+$/.test(txt(b).replace(/\s+/g, ' '))).length;
    const g = [...p.querySelectorAll('button')].find((b) => /^Not sure where to start/.test(txt(b)));
    if (g && g.nextElementSibling) rec.guide = [...g.nextElementSibling.querySelectorAll('.wmde-markdown')].map((m) => m.innerHTML);
    window.__dvQuestion = p.innerHTML;
    return rec;
  }
  // Opens the Solution tab. status: ok | signed-out | locked | missing
  async function solution() {
    const b = tab('Solution'); if (!b) return { status: 'missing' };
    // the approach guide is only on the Question tab: while it shows, the solution has not opened
    const onQuestion = () => !panel() || [...panel().querySelectorAll('p,button')].some((e) => /^Not sure where to start/.test(txt(e)))
      || [...panel().querySelectorAll('h3')].some((e) => /^your task$/i.test(txt(e)));
    b.click();
    const t0 = Date.now();
    while (Date.now() - t0 < 15000) {
      if (loginPrompt()) return { status: 'signed-out' };
      if (!onQuestion()) break;
      await sleep(400);
    }
    if (onQuestion()) return { status: signedOut() ? 'signed-out' : 'missing' };
    await settle(() => (panel() ? String(panel().innerHTML.length) : null));
    if (loginPrompt()) return { status: 'signed-out' };
    const t = txt(panel());
    if (t.length < 1500 && /(upgrade|unlock|premium|subscribe)/i.test(t)) return { status: 'locked', text: t };
    // open collapsed parts of the solution
    for (let round = 0; round < 3; round++) {
      const closed = [...panel().querySelectorAll('button[aria-expanded=false]:not([aria-haspopup])')].filter(vis);
      if (!closed.length) break;
      for (const c of closed) { c.click(); await sleep(250); }
    }
    const missing = await openSchemas();
    await sleep(1000);
    const p = panel();
    if (txt(p).length < 80 && !p.querySelector('img, canvas, svg')) return { status: 'missing', text: txt(p) };
    // drawn diagrams (not icons): marked here, photographed by run.ps1
    const figs = [];
    for (const e of p.querySelectorAll('.react-flow, canvas, svg')) {
      const r = e.getBoundingClientRect();
      if (r.width < 200 || r.height < 120 || figs.some((f) => f.contains(e))) continue;
      e.setAttribute('data-dv-fig', figs.length); figs.push(e);
    }
    const c = p.cloneNode(true);
    c.querySelectorAll('[data-dv-fig]').forEach((e) => {
      const i = document.createElement('img'); i.alt = 'Diagram'; i.src = 'dv-fig:' + e.getAttribute('data-dv-fig'); e.replaceWith(i);
    });
    // the panel repeats the question's title and chips above the solution
    const h1 = c.querySelector('h1'); const head = h1 && h1.parentElement.parentElement;
    if (head && !head.querySelector('h3, p, li')) head.remove();
    // "1" beside a heading or a line of text: a numbered heading / a numbered list
    for (const s of [...c.querySelectorAll('span')]) {
      const row = s.parentElement; const next = s.nextElementSibling;
      if (!row || row.firstElementChild !== s || !next || row.children.length !== 2 || !/^\d{1,2}$/.test(s.textContent.trim())) continue;
      if (/^H[1-6]$/.test(next.tagName)) { next.prepend(s.textContent.trim() + '. '); s.remove(); continue; }
      const li = document.createElement('li'); li.append(...next.childNodes);
      const prev = row.previousElementSibling;
      if (prev && prev.hasAttribute('data-dv-ol')) { prev.append(li); row.remove(); }
      else { const ol = document.createElement('ol'); ol.setAttribute('data-dv-ol', ''); ol.append(li); row.replaceWith(ol); }
    }
    schemaTables(c);
    const opener = [...p.querySelectorAll('button')].find((e) => /^View Solution Architecture/.test(txt(e)));
    const rec = { status: 'ok', html: html(c), rawHtml: p.innerHTML, text: t, figures: figs.length, hasDiagram: !!opener,
      hasSchema: !!schemaButton(), closedTables: missing };
    if (opener) { opener.click(); rec.diagram = await diagram(); }
    return rec;
  }
  // ---- Data Modeling: collapsed "Schema" blocks in the walkthrough, one button per table ("Vehicles / 4 cols")
  const tableButtons = (root) => [...root.querySelectorAll('button')].filter((b) => /\d+ cols?$/.test(b.textContent.trim()));
  const tableRows = (b) => { const r = b.nextElementSibling; return r ? [...r.children].filter((x) => x.querySelectorAll('span.font-mono').length >= 2) : []; };
  const colCount = (b) => +b.textContent.trim().match(/(\d+) cols?$/)[1];
  async function openSchemas() {                           // returns how many tables would not open
    for (const b of tableButtons(panel())) if (!b.nextElementSibling) { b.click(); await sleep(150); }
    await sleep(500);
    return tableButtons(panel()).filter((b) => tableRows(b).length !== colCount(b)).length;
  }
  function schemaTables(c) {                               // in the copy: blocks become tables, "03 TITLE" rows become headings
    const el = (tag, text) => { const e = document.createElement(tag); e.textContent = text; return e; };
    for (const b of tableButtons(c)) {
      const t = document.createElement('table'); const head = document.createElement('tr');
      head.append(el('th', 'Key'), el('th', 'Column'), el('th', 'Type')); t.append(head);
      for (const r of tableRows(b)) {
        const s = [...r.querySelectorAll('span.font-mono')].map((x) => x.textContent.trim());
        const tr = document.createElement('tr');
        tr.append(el('td', r.querySelector('.lucide-key') ? 'PK' : r.querySelector('.lucide-link2, .lucide-link') ? 'FK' : ''), el('td', s[0]), el('td', s.slice(1).join(' ')));
        t.append(tr);
      }
      const name = document.createElement('p'); name.append(el('strong', b.querySelector('span.font-mono').textContent.trim()));
      if (b.nextElementSibling) b.nextElementSibling.remove();
      b.replaceWith(name, t);
    }
    for (const s of [...c.querySelectorAll('span.tabular-nums')]) {
      const row = s.parentElement; const title = s.nextElementSibling;
      if (!row || !title || row.children.length !== 3 || !/^\d{1,2}$/.test(s.textContent.trim())) continue;
      const t = title.textContent.trim(); row.replaceWith(el(/^Schema\b/.test(t) ? 'h4' : 'h3', t));
    }
  }
  const schemaButton = () => panel() && [...panel().querySelectorAll('button')].find((e) => /^View Solution Schema/.test(txt(e)));
  // "View Solution Schema" is a drawn canvas (React Flow). Reads its tables and links, then lays a full-size copy over
  // the page for run.ps1 to photograph. Needs a visible page. Never presses "Load on Canvas" (it would replace your own work).
  async function schema() {
    const b = schemaButton(); if (!b) return null;
    b.click();
    // some problems have no reference schema: a brief message says so and no window opens
    for (let i = 0; i < 20 && !document.querySelector('[role=dialog]'); i++) {
      if ([...document.querySelectorAll('body *')].some((e) => !e.children.length && /schema not available/i.test(e.textContent) && vis(e))) return { none: true };
      await sleep(250);
    }
    const flow = () => document.querySelector('[role=dialog] .react-flow');
    const state = () => {
      const f = flow(); const n = f ? [...f.querySelectorAll('.react-flow__node')] : [];
      return n.length && n.every((x) => x.style.visibility !== 'hidden') ? n.length + '/' + f.querySelectorAll('.react-flow__edge').length : null;
    };
    if (!await settle(state)) return null;
    await sleep(1500);                                     // entry animation
    const f = flow(); const nodes = {};
    const pos = (e) => e.style.transform.match(/-?[\d.]+(?=px)/g).map(Number);
    for (const n of f.querySelectorAll('.react-flow__node')) {
      const [x, y] = pos(n); const box = n.getBoundingClientRect(); const k = box.width / n.offsetWidth;
      const rows = [...n.querySelectorAll('div.group')].filter((r) => r.querySelector('.react-flow__handle'));
      nodes[n.dataset.id] = { name: n.querySelector('span').textContent.trim(), x, y, w: n.offsetWidth, h: n.offsetHeight,
        columns: rows.map((r) => { const q = r.getBoundingClientRect(); const s = r.querySelectorAll('span');
          return { name: s[0].textContent.trim(), type: s.length > 1 ? s[s.length - 1].textContent.trim() : '', mid: y + (q.y + q.height / 2 - box.y) / k }; }) };
    }
    const at = (n, y) => n.columns.reduce((a, c) => (Math.abs(c.mid - y) < Math.abs(a.mid - y) ? c : a), n.columns[0]);
    const edges = [...f.querySelectorAll('.react-flow__edge')];
    const labels = f.querySelector('.react-flow__edgelabel-renderer'); const marks = labels ? [...labels.children].map((e) => e.textContent.trim()) : [];
    const links = edges.map((e, i) => {
      const m = (e.getAttribute('aria-label') || '').match(/^Edge from (.+) to (.+)$/); const a = m && nodes[m[1]]; const z = m && nodes[m[2]];
      if (!a || !z || !a.columns.length || !z.columns.length) return null;
      const d = e.querySelector('path').getAttribute('d').match(/-?[\d.]+/g).map(Number);
      return { from: `${a.name}.${at(a, d[1]).name}`, to: `${z.name}.${at(z, d[d.length - 1]).name}`, kind: marks.length === edges.length ? marks[i] : '' };
    }).filter(Boolean);
    const all = Object.values(nodes); const pad = 60;      // room for lines that run around the tables
    const x0 = Math.min(...all.map((n) => n.x)) - pad; const y0 = Math.min(...all.map((n) => n.y)) - pad;
    const width = Math.ceil(Math.max(...all.map((n) => n.x + n.w)) + pad - x0); const height = Math.ceil(Math.max(...all.map((n) => n.y + n.h)) + pad - y0);
    const vp = f.querySelector('.react-flow__viewport').cloneNode(true);
    vp.style.transform = `translate(${-x0}px, ${-y0}px) scale(1)`; vp.style.transformOrigin = '0 0';
    vp.querySelectorAll('svg').forEach((s) => { s.style.overflow = 'visible'; });
    const sheet = document.createElement('div'); sheet.className = 'react-flow';
    sheet.style.cssText = `position:fixed;left:0;top:0;width:${width}px;height:${height}px;background:#fff;z-index:2147483647;overflow:hidden`;
    sheet.append(vp); document.documentElement.classList.remove('dark'); document.body.append(sheet);
    return { width, height, links, linkCount: edges.length,
      tables: all.map((n) => ({ name: n.name, columns: n.columns.map(({ name, type }) => ({ name, type })) })) };
  }
  // Some of the site's diagrams repeat an attribute inside a tag, which draw.io refuses ("Not a diagram file"): keep the first
  const xmlOk = (x) => !new DOMParser().parseFromString(x, 'text/xml').querySelector('parsererror');
  const dropRepeats = (x) => x.replace(/<[\w:]+(?:\s+[\w:.-]+\s*=\s*"[^"]*")+\s*\/?>/g, (tag) => {
    const seen = new Set();
    return tag.replace(/\s+([\w:.-]+)\s*=\s*"[^"]*"/g, (a, name) => (seen.has(name) ? '' : (seen.add(name), a)));
  });
  // "View Solution Architecture" is a draw.io viewer: ask it for a PNG and the editable source (its export message)
  async function diagram() {
    let source = '';                                       // the diagram as the site sent it (the viewer echoes it on loading)
    const onLoad = (e) => { try { const m = JSON.parse(e.data); if (m.event === 'load' && m.xml && e.source === (find() || {}).contentWindow) source = m.xml; } catch (_) { /* not draw.io */ } };
    addEventListener('message', onLoad);
    try { return await exportDiagram(() => source); } finally { removeEventListener('message', onLoad); }
  }
  const find = () => document.querySelector('iframe[title="Solution Architecture Viewer"]');
  async function exportDiagram(source) {
    for (let i = 0; i < 40 && !find(); i++) await sleep(500);
    const f = find(); if (!f) return null;
    const origin = new URL(f.src).origin;
    const ask = () => new Promise((done) => {
      const end = (v) => { removeEventListener('message', on); clearTimeout(timer); done(v); };
      const on = (e) => {
        if (e.source !== f.contentWindow) return;
        let m; try { m = JSON.parse(e.data); } catch (_) { return; }
        if (m.event === 'export') end({ png: m.data || '', xml: m.xml || '' });
      };
      const timer = setTimeout(() => end(null), 15000);
      addEventListener('message', on);
      f.contentWindow.postMessage(JSON.stringify({ action: 'export', format: 'png', scale: 2, border: 10, background: '#ffffff' }), origin);
    });
    await sleep(5000);                                     // the viewer loads, then receives the diagram
    if (source() && !xmlOk(source())) {
      const fixed = dropRepeats(source()); if (!xmlOk(fixed)) return null;
      f.contentWindow.postMessage(JSON.stringify({ action: 'load', xml: fixed }), origin);
      await sleep(3000);
    }
    for (let i = 0; i < 3; i++) {
      const r = await ask();
      if (r && r.png.startsWith('data:image/png;base64,') && /<mxCell[^>]*(vertex|edge)=/.test(r.xml)) return r;
      await sleep(3000);
    }
    return null;
  }
  function figRect(n) {
    const e = document.querySelector(`[data-dv-fig="${n}"]`); if (!e) return null;
    e.scrollIntoView({ block: 'start' });
    const r = e.getBoundingClientRect();
    return { x: r.x, y: r.y, width: r.width, height: r.height };
  }
  function chipPoint(name) {
    const e = panel() && [...panel().querySelectorAll('div[aria-expanded]')].find((x) => txt(x) === name);
    if (!e) return null;
    window.__dvSeen = new Set(document.querySelectorAll('*'));
    const r = e.getBoundingClientRect(); return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
  }
  function chipItems(name) {
    const seen = window.__dvSeen || new Set();
    return [...new Set([...document.querySelectorAll('*')].filter((e) => !seen.has(e) && vis(e) && !e.children.length && !e.closest('svg'))
      .map(txt).filter((t) => t && t.length < 60 && t !== name && !t.endsWith(':')))];
  }
  const links = (section) => [...new Set([...document.querySelectorAll(`a[href^="/${section}/"]`)]
    .filter((a) => a.querySelector('h1,h2,h3,h4')).map((a) => new URL(a.getAttribute('href'), location.origin).href))];
  // ---- Coding Problems: list and question come from the JSON the page itself loads (Markdown text), the solution from the
  // value behind the solution card, because its code viewer only draws the lines in view and one language at a time
  const getJson = async (u) => { const r = await fetch(u); if (!r.ok) throw new Error(`${u} answered ${r.status}`); return r.json(); };
  const names = (a) => (a || []).map((x) => x.name);
  const noSession = async () => !(await getJson('/api/auth/session/')).user;
  async function codingList() {
    return (await getJson('/api/v1/questions/')).data.map((q) => ({ slug: q.slug, difficulty: q.difficulty.toLowerCase(), languages: names(q.languages) }));
  }
  async function codingQuestion(slug) {
    const q = (await getJson(`/api/v1/questions/${slug}/`)).data; if (!q) return { error: 'the site does not know this problem' };
    return { kind: 'coding', url: `${location.origin}/coding-problems/questionDetails/question/${slug}/`, slug, title: q.heading,
      difficulty: (q.difficulty || 'unknown').toLowerCase(), description: q.questionDescription || '',
      companies: names(q.companies), topics: names(q.topics), languages: (q.templates || []).map((t) => t.language.name),
      hints: (q.hints || []).sort((a, b) => a.order - b.order).map((h) => h.content),
      starters: (q.templates || []).map((t) => ({ language: t.language.name, code: t.template })) };
  }
  // On the problem's solution page. status: ok | signed-out | locked | missing
  async function codingSolution() {
    if (await noSession()) return { status: 'signed-out' };
    const card = () => [...document.querySelectorAll('.solutionCodeCard')].find(vis);
    const t0 = Date.now();
    while (!card() && Date.now() - t0 < 20000) await sleep(500);
    if (!card()) {
      const t = txt(document.querySelector('main') || document.body);
      return { status: /(upgrade|unlock|premium|subscribe)/i.test(t) ? 'locked' : 'missing', text: t.slice(0, 1500) };
    }
    const e = card(); let f = e[Object.keys(e).find((k) => k.startsWith('__reactFiber'))];
    while (f && !Array.isArray(f.memoizedProps && f.memoizedProps.solutions)) f = f.return;
    const all = (f ? f.memoizedProps.solutions : []).filter((s) => s.solution);
    if (!all.length) return { status: 'missing', text: 'solution card without a solution; the page layout may have changed' };
    return { status: 'ok', solutions: all.map((s) => ({ language: s.language.name, code: s.solution,
      explanation: s.explanation || '', complexity: s.complexity || '', optimization: s.optimization || '' })) };
  }
  return { question, solution, schema, figRect, chipPoint, chipItems, links, signedOut, ready: () => !!panel(),
    noSession, codingList, codingQuestion, codingSolution };
})();
true;

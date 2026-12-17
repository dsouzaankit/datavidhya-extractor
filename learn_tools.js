/* Helpers for Learn pages (career tracks, courses, projects) and hands-on project pages, loaded by learn.ps1 after page_tools.js.
   Reads the page only: never submits a quiz or an exercise, never marks a lesson complete, never saves video. */
window.DVL = (() => {
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const txt = (e) => ((e && e.textContent) || '').replace(/\s+/g, ' ').trim();
  const abs = (u) => new URL(u, location.origin).href;
  async function page(u) {
    const r = await fetch(u); if (!r.ok) throw new Error(`${u} answered ${r.status}`);
    return new DOMParser().parseFromString(await r.text(), 'text/html');
  }
  // ---- what there is to save
  async function steps(trackPath) {                        // the track's courses and projects, in order
    const d = await page(trackPath); const found = []; let title = '';
    for (const s of d.querySelectorAll('script[type="application/ld+json"]')) {
      const j = JSON.parse(s.textContent);
      for (const g of [j['@graph'] || j].flat()) {
        if (g['@type'] !== 'ItemList') continue;
        title = (g.name || '').replace(/ Curriculum$/, '');
        for (const i of g.itemListElement || []) {
          const m = new URL(i.url, location.origin).pathname.match(/^\/learn\/((?:projects\/)?[a-z0-9-]+)/);
          if (m && !found.includes(m[1])) found.push(m[1]);
        }
      }
    }
    if (!found.length) {                                   // a track still being filled has no such list: take the courses its lessons belong to
      const data = [...d.querySelectorAll('script:not([src])')].map((s) => s.textContent).join('').replace(/\\"/g, '"');
      for (const m of data.matchAll(/"href":"\/learn\/((?:projects\/)?[a-z0-9-]+)\/[a-z0-9-]+\//g)) if (!/^(tracks|projects)$/.test(m[1]) && !found.includes(m[1])) found.push(m[1]);
    }
    const soon = [...d.querySelectorAll('main h3')].filter((h) => h.nextElementSibling && /^coming soon$/i.test(txt(h.nextElementSibling))).map(txt);
    return { title: title || txt([...d.querySelectorAll('main h1')].pop()), courses: found, soon };
  }
  async function project(path) {                           // a hands-on project's overview page (/projects/<name>/)
    const d = await page(path); const m = [...d.querySelectorAll('main')].pop(); let about = {};
    for (const s of d.querySelectorAll('script[type="application/ld+json"]')) {
      const j = JSON.parse(s.textContent); if (j['@type'] === 'SoftwareSourceCode') about = j;
    }
    const h1 = m.querySelector('h1'); const chip = h1 && h1.parentElement.querySelector('span');
    const chips = chip ? [...chip.parentElement.children].map(txt).filter(Boolean) : [];
    const ps = [...m.querySelectorAll('p')]; const fact = (name) => { const p = ps.find((x) => txt(x) === name); return p ? txt(p.previousElementSibling) : ''; };
    const a = m.querySelector('a[href^="/learn/projects/"]'); const img = m.querySelector('figure img');
    return { title: txt(h1) || about.name || '', path: a ? a.getAttribute('href').split('/').slice(2, 4).join('/') : '',
      description: (about.description || '').trim(), difficulty: chips.find((c) => /^(easy|medium|hard)$/i.test(c)) || '',
      stack: chips.filter((c) => !/^(easy|medium|hard)$/i.test(c)), time: fact('Time to build'), level: fact('Level'),
      image: about.image || (img ? abs(img.getAttribute('src')) : ''),
      learn: ps.filter((p) => /^\d\d$/.test(txt(p)) && p.nextElementSibling).map((p) => ({ title: txt(p.nextElementSibling), text: txt(p.nextElementSibling.nextElementSibling) })) };
  }
  async function course(path) {                            // modules and lessons, from the side bar
    const d = await page(`/learn/${path}/`);
    const nav = d.querySelector('nav[aria-label="Course content"]'); if (!nav) return { error: 'no lesson list on the page' };
    const meta = d.querySelector('meta[name="description"]');
    const h1 = [...d.querySelectorAll('main h1')].pop();
    const modules = [...nav.querySelector('ul').children].map((li) => {
      const s = [...li.querySelectorAll('button span')].filter((x) => !x.children.length && txt(x) && !/^Module\s*\d+$/.test(txt(x)));
      return { title: txt(s.pop()),
        lessons: [...li.querySelectorAll('a[href^="/learn/"]')].map((a) => {
          const t = [...a.querySelectorAll('span')].filter((x) => !x.children.length && txt(x));
          return { title: txt(t[0]), kind: txt(t[t.length - 1]).split(' · ')[0].toLowerCase(), path: a.getAttribute('href') };
        }) };
    });
    return { title: txt(h1).replace(/ Course$/, ''), description: meta ? meta.content : '', modules };
  }
  // ---- one lesson
  const main = () => [...document.querySelectorAll('main')].pop();
  const article = () => document.querySelector('article.learning-prose');
  async function until(fn, ms = 20000) { const t0 = Date.now(); let v; while (!(v = fn()) && Date.now() - t0 < ms) await sleep(300); return v; }
  async function still(get) {                              // until the element stops changing
    let last = -1; for (let i = 0; i < 20 && get().innerHTML.length !== last; i++) { last = get().innerHTML.length; await sleep(600); }
  }
  const prop = (root, name) => {                           // a value the page's own component was given
    for (const e of [root, ...root.querySelectorAll('*')]) {
      let f = e[Object.keys(e).find((k) => k.startsWith('__reactFiber'))];
      for (let i = 0; f && i < 4; i++, f = f.return) {
        const p = f.memoizedProps;
        if (p && typeof p === 'object' && typeof f.type !== 'string' && p[name] && typeof p[name] === 'object') return p[name];
      }
    }
    return null;
  };
  const signedOut = async () => !(await (await fetch('/api/auth/session/')).json()).user;
  async function absent() {                                // why a lesson's body is not there
    if (await signedOut()) return { status: 'signed-out' };
    const t = txt(main());
    return { status: /coming soon/i.test(t) ? 'coming soon on the site' : /(upgrade|unlock|go premium|subscribe)/i.test(t) ? 'locked' : 'missing', text: t.slice(0, 600) };
  }
  function clean(root) {                                   // a copy the Markdown converter can read, its pictures, and what it did not know
    const odd = []; const el = (t, s) => { const e = document.createElement(t); if (s !== undefined) e.textContent = s; return e; };
    root.querySelectorAll('svg').forEach((s) => {          // drawn diagrams, not icons
      const r = s.getBoundingClientRect(); if (r.width > 150 && r.height > 80) s.setAttribute('data-dvl-fig', '');
    });
    const c = root.cloneNode(true);
    root.querySelectorAll('[data-dvl-fig]').forEach((s) => s.removeAttribute('data-dvl-fig'));
    c.querySelectorAll('.mdx-page-title, a[aria-label="Link to section"], script, style').forEach((e) => e.remove());
    for (const d of [...c.querySelectorAll('[draggable=true]')]) {   // a drag-and-drop widget holds loose words, not text
      const w = c.contains(d) && d.closest('.not-prose'); if (!w) continue;
      w.replaceWith(el('p', `(Interactive: ${txt(w.querySelector('h4')) || 'widget'}. Open the lesson on the site to use it.)`));
    }
    for (const f of c.querySelectorAll('iframe')) {
      const src = f.getAttribute('src') || ''; const box = f.closest('figure') || f;
      if (/mediadelivery\.net/.test(src)) box.remove();    // the lesson's video: the file links to the lesson instead
      else if (/^https?:/.test(src)) { const p = el('p'); const a = el('a', 'Embedded page'); a.href = src; p.append(a); box.replaceWith(p); } else box.remove();
    }
    for (const p of [...c.querySelectorAll('pre')]) {      // code viewer: a frame with the language's name around the code
      if (!c.contains(p) || (p.parentElement && p.parentElement.closest('pre'))) continue;
      const inner = p.querySelector('pre') || p; let lang = '';
      if (inner !== p) lang = txt([...p.querySelectorAll('span')].find((s) => !inner.contains(s) && !s.children.length && txt(s)));
      const n = el('pre'); const code = el('code', (inner.querySelector('code') || inner).textContent.replace(/\n$/, ''));
      code.className = 'language-' + (/^[\w+-]+$/.test(lang) ? lang.toLowerCase() : 'text'); n.append(code); p.replaceWith(n);
    }
    const quote = (e, body, title) => {                    // becomes a "> " block in build_learn.py
      const d = el('div'); d.append(el('p', 'DVL-QUOTE-OPEN'));
      if (title) { const p = el('p'); p.append(el('strong', title)); d.append(p); }
      d.append(...body.childNodes); d.append(el('p', 'DVL-QUOTE-CLOSE')); e.replaceWith(d);
    };
    for (const e of [...c.querySelectorAll('div.border-l-4')]) {
      const body = e.children.length === 2 && e.firstElementChild.querySelector('svg') ? e.lastElementChild : e;
      const t = body.querySelector(':scope > p.font-bold'); const title = t && txt(t); if (t) t.remove();
      quote(e, body, title);
    }
    c.querySelectorAll('blockquote').forEach((e) => quote(e, e));
    c.querySelectorAll('svg[data-dvl-fig]').forEach((s) => {
      s.setAttribute('xmlns', 'http://www.w3.org/2000/svg'); const i = el('img'); i.alt = s.getAttribute('aria-label') || 'Diagram';
      i.setAttribute('src', 'data:image/svg+xml;base64,' + btoa(unescape(encodeURIComponent(s.outerHTML)))); s.replaceWith(i); odd.push('drawn svg');
    });
    if (c.querySelector('canvas')) odd.push('canvas');
    if (c.querySelector('[role=tab]')) odd.push('tabs');
    for (const b of c.querySelectorAll('button, summary')) if (txt(b) && b.getAttribute('aria-expanded') !== 'true' && !/^(copy|copied|need a hint|hide|show more$)/i.test(txt(b))) odd.push('button: ' + txt(b).slice(0, 80));
    const images = [];
    for (const i of c.querySelectorAll('img')) {
      let u = i.getAttribute('src') || ''; if (!u) { i.remove(); continue; }
      if (!u.startsWith('data:')) { const n = new URL(u, location.origin); if (n.pathname.startsWith('/_next/image')) u = n.searchParams.get('url'); u = abs(u); }
      let k = images.indexOf(u); if (k < 0) k = images.push(u) - 1;
      i.setAttribute('src', 'dvl-img:' + k); i.alt = (i.alt || '').replace(/[\[\]\s]+/g, ' ').trim();
    }
    c.querySelectorAll('a[href]').forEach((a) => { const h = a.getAttribute('href'); a.setAttribute('href', abs(h.startsWith('#') ? location.pathname + h : h)); });
    for (const h of [...c.querySelectorAll('h1,h2,h3,h4,h5')]) {   // the converter writes ### at least: build_learn.py takes one # off again
      const n = el('h' + Math.max(3, +h.tagName[1] + 1)); n.append(...h.childNodes); h.replaceWith(n);
    }
    return { html: c.innerHTML, images, odd };
  }
  function about() {
    const m = main(); const h1 = m.querySelector('h1'); const next = h1 && h1.nextElementSibling; const t = (m.innerText || '').slice(0, 1500);
    const res = [...m.querySelectorAll('h3')].find((h) => /^resources$/i.test(txt(h)));
    return { title: txt(h1), summary: next && next.tagName === 'P' ? txt(next) : '', minutes: +((t.match(/(\d+) min read/) || [])[1] || 0),
      level: (t.match(/^(Beginner|Intermediate|Advanced)$/m) || [])[1] || '', hasVideo: !!m.querySelector('iframe[src*="mediadelivery.net"]'),
      resources: res && res.nextElementSibling ? [...res.nextElementSibling.querySelectorAll('a')].map((a) => ({ title: txt(a), url: a.href })) : [] };
  }
  async function lesson(kind) {
    if (kind === 'quiz') {                                 // the page holds no answers: the site checks them on its server
      await until(() => document.querySelector('#quiz section')); const root = document.querySelector('#quiz');
      const q = root && prop(root, 'quiz'); if (!q) return { ...about(), ...await absent() };
      return { ...about(), status: 'ok', quiz: { pass: q.passingPercent, questions: q.questions.map((x) => ({ ...x, options: (x.options || []).map((o) => o.text) })) } };
    }
    if (kind === 'exercise') {
      const x = await until(() => prop(main(), 'exercise')); if (!x) return { ...about(), ...await absent() };
      const { solutionQuery, ...shown } = x; const rec = { ...about(), status: 'ok', exercise: shown }; rec.title = x.title || rec.title;
      if (solutionQuery) shown.hasSolution = true;         // SQL exercises carry it in the page
      // the site shows a solution only after you ran the exercise once: the same rule here
      if (shown.hasSolution) {
        const mine = await fetch(`/api/v1/learn/exercises/${x.slug}/`).then((r) => r.json()).catch(() => ({}));
        if (mine.data && mine.data.runs > 0 && solutionQuery) rec.solutionCode = solutionQuery;
        else if (mine.data && mine.data.runs > 0) {
          const s = await fetch(`/api/v1/learn/exercises/${x.slug}/solution/`).then((r) => r.json()).catch(() => ({}));
          if (s.data) rec.solutionCode = s.data.solutionCode || '';
        }
      }
      return rec;
    }
    if (kind === 'lab') {
      const link = await until(() => [...main().querySelectorAll('a[href^="/labs/"]')].find((a) => /lab details/i.test(txt(a)))); const s = main().querySelector('section');
      if (!link || !s) return { ...about(), ...await absent() };
      const b = clean(s); const rec = { ...about(), status: 'ok', ...b, odd: [], labUrl: link.href };
      const a = (await page(link.getAttribute('href'))).querySelector('article.question-content, article');
      if (a) rec.lab = clean(document.importNode(a, true));
      return rec;
    }
    const ready = await until(() => { const a = article(); return a && (txt(a).length > 40 || a.querySelector('iframe, img')) ? a : null; }, kind === 'video' ? 12000 : 20000);
    if (!ready) return about().hasVideo ? { ...about(), status: 'ok', html: '', images: [], odd: [] } : { ...about(), ...await absent() };
    await still(article);
    for (const b of [...article().querySelectorAll('button[aria-expanded=false]:not([aria-haspopup])')]) { b.click(); await sleep(150); }
    for (const b of [...article().querySelectorAll('button')].filter((x) => /^need a hint/i.test(txt(x)))) { b.click(); await sleep(150); }
    article().querySelectorAll('details').forEach((d) => { d.open = true; });
    return { ...about(), status: 'ok', ...clean(article()) };
  }
  async function image(u) {                                // base64 and type, or why not
    try {
      const r = await fetch(u); if (!r.ok) return { error: `answered ${r.status}` };
      const b = await r.blob(); if (!/^image\//.test(b.type)) return { error: `not an image (${b.type})` };
      const data = await new Promise((ok) => { const f = new FileReader(); f.onload = () => ok(f.result.split('base64,')[1]); f.readAsDataURL(b); });
      return { type: b.type, data };
    } catch (e) { return { error: String(e.message || e) }; }
  }
  return { steps, project, course, lesson, image, signedOut };
})();
true;

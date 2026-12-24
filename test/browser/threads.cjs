// threads.cjs -- the threads page in a real browser: run by test/browser_run.rb
// as `node threads.cjs PAGE_URL BROWSER ADDRESS` against the ledger of
// test/support/threads_fixture.rb (PAGE_URL is the ledger's page; the threads
// page is its /threads). Checks, at 1280 and at 390 px: the page opens on the
// outline at where the session is, the keys 1 to 4 and the tabs switch the
// views (Answers says it is coming), a title opens Focus, the
// selection lives in the URL's fragment and survives a reload, the pin (where
// the session is) is drawn apart from the selection and h returns to it, a
// code gives a hint on hover or on keyboard focus which Escape dismisses and
// a card on a click, focus moving to the card's close button and back to the
// code, the page notes the view and the card opened (as outcome rows, never a
// ledger item), the Map (the tree in an SVG: the selection and the pin drawn,
// the tab order following the drawing, a fold button folding and unfolding the
// subtree, the map scrolling inside its own box) and the Board (a column per
// state, four cards and "+k more", Focus opened from a card), a change made elsewhere is drawn in place and keeps focus on
// the same code, no sideways scroll, and every state chip and text at 4.5:1
// in both schemes. Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const { execFileSync } = require('child_process');
const [url, which, address] = process.argv.slice(2);
const page = url + '/threads';

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': threads: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const ledger = (...args) => execFileSync(path.join(__dirname, '../../bin/ledger'), args, {env: process.env, stdio: ['ignore', 'pipe', 'inherit']}).toString();
  const updated = () => JSON.parse(ledger('show', address, '--json')).ledger.updated_at;
  let opened = updated();
  const noted = () => JSON.parse(ledger('threads-report', address, '--json')).mechanisms.find(m => m.mechanism === 'page').events;
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [], seen = [], posted = [];
  p.on('pageerror', e => errors.push(String(e)));
  p.on('response', r => { if (r.url().endsWith('/threads/seen')) seen.push(r.status()); });
  // the notes the page posts, read from its own fetch (a request event has no body for a keepalive post in Firefox)
  await p.exposeFunction('__posted', body => posted.push(new URLSearchParams(body)));
  await p.addInitScript(() => { const f = window.fetch; window.fetch = (u, o) => { if (String(u).endsWith('/threads/seen') && o && o.body) window.__posted(String(o.body)); return f(u, o); }; });

  const hash = () => p.evaluate(() => decodeURIComponent(location.hash));
  const visible = () => p.evaluate(() => [...document.querySelectorAll('.thr-view')].filter(s => !s.hidden).map(s => s.dataset.view));
  const active = () => p.evaluate(() => { const a = document.activeElement; return a ? (a.getAttribute('class') || a.tagName) + '|' + (a.dataset.id || '') : ''; });
  const tipOpen = () => p.evaluate(() => document.getElementById('thr-tip').matches(':popover-open'));
  const cardOpen = () => p.evaluate(() => document.getElementById('thr-card').matches(':popover-open'));
  const code = id => p.locator(`.thr-view:not([hidden]) .thr-code[data-id="${id}"]`).first();
  const scode = id => p.locator(`.thr-view:not([hidden]) .thr-scode[data-id="${id}"]`).first();
  // the page scrolled so that an SVG element is in the middle of the window, and the map's box scrolled to it: Firefox's own scrolling for an action does not reach one in a long page
  const reveal = loc => loc.evaluate(e => {
    const box = e.closest('.thr-mapbox');
    if (box) box.scrollLeft += e.getBoundingClientRect().left - box.getBoundingClientRect().left - 20;
    window.scrollTo(0, scrollY + e.getBoundingClientRect().top - innerHeight / 2);
  });
  // pointer actions on an SVG element by the coordinates of its box: Firefox cannot work them out for one in a scrolled box
  const hoverAt = async loc => { await reveal(loc); const [x, y] = await loc.evaluate(e => { const r = e.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; }); await p.mouse.move(x, y); };
  const clickAt = async loc => { await hoverAt(loc); await p.mouse.down(); await p.mouse.up(); };
  const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
  const settle = () => p.waitForTimeout(250);

  await p.goto(page);
  await settle();
  t('the outline opens, at where the session is', await hash() === '#outline/P2' && (await visible()).join() === 'outline', await hash());

  // the contrast of every chip and text, in both schemes, on the shared page
  const contrast = () => p.evaluate(() => {
    const ctx = document.createElement('canvas').getContext('2d', {willReadFrequently: true});
    const rgba = css => { ctx.clearRect(0, 0, 1, 1); ctx.fillStyle = '#000'; ctx.fillStyle = css; ctx.fillRect(0, 0, 1, 1); const d = ctx.getImageData(0, 0, 1, 1).data; return [d[0], d[1], d[2], d[3] / 255]; };
    const over = (top, under) => top.slice(0, 3).map((v, i) => v * top[3] + under[i] * (1 - top[3])).concat([1]);
    const ground = el => {
      const layers = [];
      for (let e = el; e; e = e.parentElement) { layers.push(rgba(getComputedStyle(e).backgroundColor)); if (layers[layers.length - 1][3] === 1) break; }
      return layers.reduceRight((under, l) => over(l, under), [255, 255, 255, 1]);
    };
    const lum = c => { const f = v => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; }; return 0.2126 * f(c[0]) + 0.7152 * f(c[1]) + 0.0722 * f(c[2]); };
    const ratio = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((m, n) => n - m); return (x + 0.05) / (y + 0.05); };
    const sels = ['.thr-chip', '.thr-pin', '.thr-ttl', '.thr-nx', '.thr-code', '.thr-code .l', '.thr-code .n', '.thr-tabs a', '.thr-tabs kbd', '.thr-selbar', '.thr-selbar b', '.thr-inside',
      '.thr-why', '.thr-where', '.thr-label', '.thr-col h3', '.thr-bigttl', '.thr-crumbs .c', '.thr-crumbs a', '.thr-mini a', '.thr-jump button', '#thr-tip', '#thr-card', '#thr-card dt', '#thr-card dd', '#thr-card b'];
    // an SVG text is on the fill of the nearest rect beside it or an ancestor's, over the page ground under the SVG
    const svgGround = el => {
      for (let e = el.parentElement; e && e.tagName !== 'svg'; e = e.parentElement) {
        const r = [...e.children].find(c => c.tagName === 'rect');
        if (r) return over(rgba(getComputedStyle(r).fill), ground(el.ownerSVGElement));
      }
      return ground(el.ownerSVGElement);
    };
    sels.push('.thr-map .hd', '.thr-map .ttl', '.thr-scode text', '.thr-spin text', '.thr-fold text', '.thr-bcol h3', '.thr-count', '.thr-more');
    const worst = {};
    let checked = 0;
    for (const sel of sels) for (const el of document.querySelectorAll(sel)) {
      if (!el.getClientRects().length || !el.textContent.trim()) continue;
      const svg = !!el.ownerSVGElement;
      const under = svg ? svgGround(el) : ground(el);
      const fg = over(rgba(svg ? getComputedStyle(el).fill : getComputedStyle(el).color), under);
      const r = ratio(fg, under);
      checked++;
      if (!worst[sel] || r < worst[sel]) worst[sel] = r;
    }
    return {checked, low: Object.entries(worst).filter(([, r]) => r < 4.5).map(([s, r]) => s + ' ' + r.toFixed(2)), min: Math.min(...Object.values(worst))};
  });
  const contrastBoth = async (where, least = 30) => {
    for (const scheme of ['light', 'dark']) {
      await p.emulateMedia({colorScheme: scheme});
      await settle();
      const r = await contrast();
      t(`every chip and text is at 4.5:1, ${scheme}, ${where}` + ` (${r.checked} checked, lowest ${r.min.toFixed(2)})`, r.checked > least && r.low.length === 0, r.low.join('; '));
    }
    await p.emulateMedia({colorScheme: 'light'});
  };

  // three more noticed lines, so that the Board's unopened column is longer than its cap
  for (const line of ['a stray line for the board', 'another stray line', 'and a third stray line']) ledger('noticed', address, line);
  const extra = 3;
  // the session's own last item is where it was, and the journal's last write is these lines'
  ledger('piece', address, 'P2', '--doing', 'folding the rows, then the map');
  opened = updated();
  await p.goto(page);
  await settle();

  for (const [w, h] of [[1280, 900], [390, 844]]) {
    const where = 'at ' + w + ' px';
    await p.setViewportSize({width: w, height: h});
    await p.goto(page);
    await settle();

    // keys and tabs
    for (const [key, view] of [['2', 'map'], ['4', 'board'], ['3', 'focus'], ['1', 'outline']]) {
      await p.keyboard.press(key);
      await settle();
      const tab = await p.evaluate(() => document.querySelector('.thr-tabs a[aria-current="page"]')?.dataset.view);
      t(`key ${key} shows ${view} alone ${where}`, (await visible()).join() === view && tab === view && (await hash()).startsWith('#' + view + '/'), await hash());
    }
    await p.keyboard.press('5');
    await settle();
    t(`key 5 does nothing yet ${where}`, (await visible()).join() === 'outline' && (await hash()).startsWith('#outline/'), await hash());
    const coming = await p.evaluate(() => [...document.querySelectorAll('.thr-tabs a.is-coming')].map(a => [a.dataset.view, a.getAttribute('aria-disabled'), a.tabIndex, a.title]));
    t(`only Answers is marked coming, not focusable ${where}`, coming.map(c => c.join('|')).join() === 'answers|true|-1|Answers: coming', JSON.stringify(coming));
    await p.locator('.thr-tabs a[data-view="answers"]').click({force: true});
    await settle();
    t(`a coming tab does nothing ${where}`, (await visible()).join() === 'outline');
    await p.locator('.thr-tabs a[data-view="focus"]').click();
    await settle();
    t(`a tab opens its view ${where}`, (await visible()).join() === 'focus');
    await p.keyboard.press('1');
    await settle();

    // a title opens Focus on that thread; the selection is in the fragment and survives a reload
    await p.locator('.thr-view:not([hidden]) .thr-t > a[data-id="P4"]').click();
    await settle();
    t(`a title opens Focus on its thread ${where}`, await hash() === '#focus/P4' && (await p.locator('.thr-bigttl').textContent()) === 'ask before going on', await hash());
    await p.reload();
    await settle();
    t(`the selection survives a reload ${where}`, await hash() === '#focus/P4' && (await p.locator('.thr-bigttl').textContent()) === 'ask before going on', await hash());
    await p.keyboard.press('1');
    await settle();
    const rows = await p.evaluate(() => ({sel: [...document.querySelectorAll('.is-sel .thr-code')].map(e => e.dataset.id),
      pin: [...document.querySelectorAll('.thr-tree .thr-pin')].map(e => e.closest('.thr-node').querySelector('.thr-code').dataset.id),
      path: [...document.querySelectorAll('.is-onpath .thr-code')].map(e => e.dataset.id)}));
    t(`the selection and the pin are drawn apart ${where}`, rows.sel.join() === 'P4' && rows.pin.join() === 'P2' && rows.path.join() === 'G1', JSON.stringify(rows));
    await p.keyboard.press('h');
    await settle();
    t(`h returns to where the session is ${where}`, await hash() === '#outline/P2' && await p.locator('.is-sel .thr-pin').count() === 1, await hash());

    // the hint, on hover and on keyboard focus; Escape dismisses it
    await code('P4').hover();
    await settle();
    const hint = await p.locator('#thr-tip').innerText();
    t(`a code gives a hint on hover: title, state, next step, age ${where}`, await tipOpen() && /P4 · ask before going on/.test(hint) && /waiting/.test(hint) && /next: go on/.test(hint) && /touched/.test(hint), hint);
    await p.mouse.move(0, 0);
    await settle();
    t(`the hint goes with the pointer ${where}`, !(await tipOpen()));
    await code('P4').focus();
    await settle();
    t(`a code gives the hint on keyboard focus ${where}`, await tipOpen() && await p.evaluate(() => document.activeElement.getAttribute('aria-describedby')) === 'thr-tip');
    await p.keyboard.press('Escape');
    await settle();
    t(`Escape dismisses the hint ${where}`, !(await tipOpen()));

    // the card: focus to its close button and back to the code; no sideways scroll with it open
    await code('P4').click();
    await settle();
    const card = await p.locator('#thr-card').innerText();
    t(`the card offers Outline, Map, Focus and Board, not Answers ${where}`, (await p.locator('#thr-card .thr-jump button').allTextContents()).join() === 'Outline,Map,Focus,Board');
    t(`a click opens the card: path, next step, times, what is inside ${where}`, await cardOpen() && /PATH/i.test(card) && /Threads page/.test(card) && /go on/.test(card) && /OPENED/i.test(card) && /LAST TOUCHED/i.test(card), card);
    t(`focus is on the card's close button ${where}`, await p.evaluate(() => document.activeElement.matches('#thr-card .x')), await active());
    t(`no sideways scroll with the card open ${where}`, await p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth));
    if (w === 1280) await contrastBoth('with the card open');
    await p.keyboard.press('Escape');
    await settle();
    t(`Escape closes the card and focus returns to the code ${where}`, !(await cardOpen()) && await active() === 'thr-code|P4', await active());
    await code('P4').click();
    await settle();
    await p.locator('#thr-card .x').click();
    await settle();
    t(`the close button returns focus to the code ${where}`, !(await cardOpen()) && await active() === 'thr-code|P4', await active());
    await code('G1').click();
    await settle();
    t(`a goal's card lists what is inside ${where}`, /INSIDE/i.test(await p.locator('#thr-card').innerText()));
    await p.keyboard.press('Escape');
    await settle();

    // Focus: the path, the card, what is inside; a child opens in turn
    await p.keyboard.press('3');
    await settle();
    const focus = await p.evaluate(() => ({crumbs: [...document.querySelectorAll('.thr-crumbs .thr-code')].map(e => e.dataset.id), big: document.querySelector('.thr-bigttl')?.textContent}));
    t(`Focus shows the path from the root and the thread ${where}`, focus.crumbs.join() === 'G1,P2' && focus.big === 'draw the outline', JSON.stringify(focus));
    const capped = await p.locator('.thr-col:nth-child(1) .thr-mini').count();
    const more = (await p.locator('.thr-col:nth-child(1) a[data-go="outline"]').allTextContents()).join();
    t(`Focus lists four siblings then +k more ${where}`, capped === 4 && more === `+${7 + extra} more`, capped + ' ' + more);
    await p.locator('.thr-col:nth-child(1) a[data-go="outline"]').click();
    await settle();
    t(`+k more opens the Outline at the parent ${where}`, await hash() === '#outline/G1', await hash());
    await p.keyboard.press('3');
    await settle();
    t(`a goal's Focus lists the items inside it ${where}`, await hash() === '#focus/G1' && await p.locator('.thr-col:nth-child(2) .thr-mini').count() === 16 + extra);


    // Map: the tree in an SVG
    await p.goto(page + '#map/P4');
    await settle();
    t(`key 2 shows the map alone ${where}`, (await visible()).join() === 'map' && await p.locator('.thr-tabs a[aria-current="page"]').getAttribute('data-view') === 'map');
    const data = await p.evaluate(() => JSON.parse(document.querySelector('script[data-threads-data]').textContent));
    const roots = data.nodes.filter(n => !n.parent).length;
    const kinds = k => data.nodes.filter(n => n.kind === k).length;
    // the map groups a goal's children by kind (a stopgap); the pieces' group is open at P4, the others closed
    const shownAtFirst = roots + 3 + kinds('piece');
    const drawn = await p.evaluate(() => ({
      sel: [...document.querySelectorAll('.thr-map .is-sel .thr-scode')].map(e => e.dataset.id),
      pin: [...document.querySelectorAll('.thr-map .thr-spin')].map(e => e.closest('.thr-gnode').querySelector('.thr-scode').dataset.id),
      path: [...document.querySelectorAll('.thr-map .is-onpath .thr-scode')].map(e => e.dataset.id),
      lit: document.querySelectorAll('.thr-edge.is-path').length,
      edges: document.querySelectorAll('.thr-edge').length,
      nodes: document.querySelectorAll('.thr-gnode').length,
      states: [...new Set([...document.querySelectorAll('.thr-gnode:not(.is-group)')].map(g => g.getAttribute('class').match(/is-(unopened|live|waiting|parked|done|dropped)/)[1]))].sort().join(),
      parked: getComputedStyle(document.querySelector('.thr-gnode.is-parked .box')).strokeDasharray,
      dropped: getComputedStyle(document.querySelector('.thr-gnode.is-dropped .ttl')).textDecorationLine,
      words: [...document.querySelectorAll('.thr-gnode:not(.is-group)')].every(g => g.querySelector('.hd').textContent.startsWith(g.getAttribute('class').match(/is-(unopened|live|waiting|parked|done|dropped)/)[1]))}));
    t(`the map draws every thread and an edge to each child ${where}`, drawn.nodes === shownAtFirst && drawn.edges === shownAtFirst - roots, JSON.stringify(drawn) + ' ' + shownAtFirst);
    t(`the map names each state in words, parked dashed, dropped struck ${where}`, drawn.states === 'done,dropped,live,parked,unopened,waiting' && drawn.words && drawn.parked !== 'none' && /line-through/.test(drawn.dropped), JSON.stringify(drawn));
    t(`the map draws the selection and the pin apart, the path heavier ${where}`, drawn.sel.join() === 'P4' && drawn.pin.join() === 'P2' && drawn.path.join() === 'G1' && drawn.lit === 1, JSON.stringify(drawn));

    // tab order follows the drawing: top to bottom, then left to right
    const placed = await p.evaluate(() => [...document.querySelectorAll('.thr-map .thr-scode')].map(e => { const r = e.getBoundingClientRect(); return [e.dataset.id, r.top, r.left]; }));
    const eye = [...placed].sort((a, b) => a[1] - b[1] || a[2] - b[2]).map(c => c[0]);
    t(`the map's tab order follows the drawing ${where}`, placed.map(c => c[0]).join() === eye.join(), placed.map(c => c[0]).join() + ' / ' + eye.join());
    const stops = await p.evaluate(() => [...document.querySelectorAll('.thr-map .thr-scode, .thr-map a, .thr-map .thr-fold')].map(e => (e.getAttribute('class') || e.tagName) + '|' + e.dataset.id));
    await p.locator('.thr-map .thr-scode').first().focus();
    const walked = [await active()];
    for (let i = 0; i < 6; i++) { await p.keyboard.press('Tab'); walked.push(await active()); }
    t(`Tab walks code, title, fold node by node ${where}`, walked.join() === stops.slice(0, 7).join(), walked.join() + ' / ' + stops.slice(0, 7).join());

    // fold and unfold, by pointer and by keyboard; focus stays on the button
    const count = () => p.locator('.thr-map .thr-gnode').count();
    const fold = p.locator('.thr-fold[data-fold="G1"]');
    await reveal(fold);
    await fold.click();
    await settle();
    t(`a fold button folds the subtree ${where}`, await count() === roots && await fold.getAttribute('aria-expanded') === 'false' && /▸ \+\d+/.test(await p.locator('.thr-gnode').first().locator('.hd').textContent()), await count());
    t(`the fold button keeps focus through the redraw ${where}`, await active() === 'thr-fold|G1', await active());
    await reveal(fold);
    await fold.click();
    await settle();
    t(`it unfolds again ${where}`, await count() === shownAtFirst && await fold.getAttribute('aria-expanded') === 'true');
    await fold.focus();
    await p.keyboard.press('Enter');
    await settle();
    const byKey = await count();
    await p.keyboard.press(' ');
    await settle();
    t(`Enter folds and Space unfolds ${where}`, byKey === roots && await count() === shownAtFirst && await active() === 'thr-fold|G1', byKey + ' ' + await active());

    // the goal's children stand under a folding group node by kind, each with its count; a closed one opens by its button, the selection's opens by itself
    const groups = await p.evaluate(() => [...document.querySelectorAll('.thr-gnode.is-group')].map(g => [g.querySelector('.hd').textContent, g.querySelector('.thr-fold')?.getAttribute('aria-expanded')]));
    t(`the map groups the goal's children by kind, with counts and a fold each ${where}`, JSON.stringify(groups) === JSON.stringify([[`${kinds('piece')} pieces`, 'true'], [`${kinds('question')} questions`, 'false'], [`${kinds('noticed')} noticed`, 'false']]), JSON.stringify(groups));
    // by the keyboard: Firefox's click does not reach an SVG element far down a long page
    const clickFold = async id => { await p.locator(`.thr-fold[data-fold="${id}"]`).evaluate(e => e.focus()); await p.keyboard.press('Enter'); };
    await clickFold('G1/question');
    await settle();
    t(`a closed group opens by its button, focus kept ${where}`, await count() === shownAtFirst + kinds('question') && await scode('O1').isVisible() && await active() === 'thr-fold|G1/question', await count() + ' ' + await active());
    await clickFold('G1/question');
    await settle();
    t(`and closes again ${where}`, await count() === shownAtFirst);
    await p.evaluate(() => { location.hash = '#map/Z1'; });
    await settle();
    t(`a selection inside a closed group opens it ${where}`, await scode('Z1').isVisible() && await count() === shownAtFirst + kinds('noticed'), await count());
    await p.evaluate(() => { location.hash = '#map/P4'; });
    await settle();

    // a done goal with live or waiting threads inside says so beside its state, in every view
    const g1 = data.nodes.find(n => n.id === 'G1');
    const sayings = [];
    for (const [view, where2] of [['outline', '.thr-tree summary .thr-inside'], ['map', '.thr-gnode .hd'], ['focus', '.thr-big .thr-inside'], ['board', '.thr-bcol .thr-mini .thr-inside']]) {
      await p.goto(page + '#' + view + '/G1');
      await p.reload();
      await settle();
      sayings.push((await p.locator(where2, view === 'map' ? {hasText: 'live inside'} : {}).first().textContent()).trim());
    }
    const said = `· ${g1.inside} live inside`;
    t(`a done goal with live threads inside says "${said}" in the outline, map, Focus and board ${where}`, g1.inside > 0 && g1.state === 'done' && sayings[0] === said && sayings[1] === 'done ' + said && sayings[2] === said && sayings[3] === said, JSON.stringify(sayings));
    t(`the map heading's box is its text, so its ring fits ${where}`, await (async () => { await p.goto(page + '#map/P4'); await p.reload(); await settle(); return p.evaluate(() => document.querySelector('.thr-view[data-view="map"] h2').getBoundingClientRect().width < 200); })());

    // the hint and the card on a node's code, placed beside it; a title opens Focus
    await hoverAt(scode('P4'));
    await settle();
    const near = sel => p.evaluate(s => { const a = document.querySelector('.thr-view:not([hidden]) .thr-scode[data-id="P4"]').getBoundingClientRect(), r = document.querySelector(s).getBoundingClientRect();
      return {below: Math.abs(r.top - a.bottom), above: Math.abs(a.top - r.bottom), inside: r.left >= 0 && r.right <= innerWidth,
        dx: Math.abs((r.left + r.right) / 2 - document.documentElement.clientWidth / 2), dy: Math.abs((r.top + r.bottom) / 2 - innerHeight / 2)}; }, sel);
    let at = await near('#thr-tip');
    t(`a node's code gives its hint beside it ${where}`, await tipOpen() && /P4 · ask before going on/.test(await p.locator('#thr-tip').innerText()) && Math.min(at.below, at.above) < 40 && at.inside, JSON.stringify(at));
    await p.mouse.move(0, 0);
    await clickAt(scode('P4'));
    await settle();
    at = await near('#thr-card');
    t(`a click on it opens the card ${w < 600 ? 'as a panel in the middle of the window' : 'beside it'}, focus on the close button ${where}`, await cardOpen() && at.inside && (w < 600 ? at.dx < 4 && at.dy < 4 : Math.min(at.below, at.above) < 60) && await p.evaluate(() => document.activeElement.matches('#thr-card .x')), JSON.stringify(at));
    t(`no sideways scroll with the map's card open ${where}`, await noScroll());
    await p.keyboard.press('Escape');
    await settle();
    t(`Escape closes it and focus returns to the node's code ${where}`, !(await cardOpen()) && await active() === 'thr-scode|P4', await active());
    const box = await p.evaluate(() => { const m = document.querySelector('.thr-mapbox'); return [m.scrollWidth, m.clientWidth]; });
    t(`the map scrolls inside its own box when it is wider than it, the page never ${where}`, (w < 1000 ? box[0] > box[1] : box[0] <= box[1]) && await noScroll(), box.join('/'));
    await clickAt(p.locator('.thr-map a[data-id="P4"]'));
    await settle();
    t(`a title on the map opens Focus ${where}`, await hash() === '#focus/P4' && (await visible()).join() === 'focus', await hash());
    await p.keyboard.press('2');
    await settle();
    t(`key 2 comes back to the map, selection kept ${where}`, await hash() === '#map/P4');
    if (process.env.THREADS_SHOTS && which === 'chrome' && w === 1280) await p.screenshot({path: path.join(process.env.THREADS_SHOTS, 'threads-map.png'), fullPage: true});
    await contrastBoth(`${where}, map`);
    t(`no sideways scroll on the map ${where}`, await noScroll());

    // Board: a column per state
    const unopened = data.nodes.filter(n => n.state === 'unopened');
    await p.goto(page + '#board/' + unopened[0].id);
    await settle();
    t(`key 4 shows the board alone ${where}`, (await visible()).join() === 'board');
    const columns = () => p.evaluate(() => { const nodes = JSON.parse(document.querySelector('script[data-threads-data]').textContent).nodes;
      return [...document.querySelectorAll('.thr-bcol')].map(c => { const state = c.getAttribute('aria-label').split(',')[0];
        return {state, cards: c.querySelectorAll('.thr-mini').length, total: nodes.filter(n => n.state === state).length, count: c.querySelector('.thr-count').textContent, more: c.querySelector('.thr-more')?.textContent || ''}; }); });
    let cols = await columns();
    t(`the board has a column per state, in order ${where}`, cols.map(c => c.state).join() === 'unopened,live,waiting,parked,done,dropped', JSON.stringify(cols));
    t(`each column counts its threads, shows four at most and says "+k more" ${where}`, cols.every(c => c.count === String(c.total) && c.cards === Math.min(c.total, 4) && c.more === (c.total > 4 ? `+${c.total - 4} more` : '')), JSON.stringify(cols));
    t(`the unopened column is long enough to be cut ${where}`, unopened.length === 4 + extra && cols[0].more === `+${extra} more`, JSON.stringify(cols[0]));
    t(`the selected thread's card is marked ${where}`, await p.locator('.thr-bcol .thr-mini.is-sel .thr-code').first().getAttribute('data-id') === unopened[0].id);
    await p.locator('.thr-more[data-more="unopened"]').click();
    await settle();
    cols = await columns();
    t(`+k more shows the whole column and offers fewer, focus kept ${where}`, cols[0].cards === cols[0].total && cols[0].more === 'show fewer' && await active() === 'thr-more|more-unopened', JSON.stringify(cols[0]) + await active());
    await p.locator('.thr-more[data-more="unopened"]').click();
    await settle();
    t(`show fewer folds it again ${where}`, (await columns())[0].cards === 4);
    await p.goto(page + '#board/' + unopened[unopened.length - 1].id);
    await settle();
    t(`a selection beyond the cap opens its column ${where}`, (await columns())[0].cards === unopened.length && await p.locator('.thr-bcol .thr-mini.is-sel').count() === 1);
    await p.locator('.thr-bcol a[data-id="P4"]').click();
    await settle();
    t(`a card's title opens Focus ${where}`, await hash() === '#focus/P4' && (await visible()).join() === 'focus', await hash());
    await p.keyboard.press('4');
    await settle();
    await code('P4').hover();
    await settle();
    t(`a card's code gives the hint too ${where}`, await tipOpen());
    await p.mouse.move(0, 0);
    if (process.env.THREADS_SHOTS && which === 'chrome' && w === 1280) { await p.goto(page + '#board/P4'); await p.reload(); await settle(); await p.screenshot({path: path.join(process.env.THREADS_SHOTS, 'threads-board.png'), fullPage: true}); }
    await contrastBoth(`${where}, board`, 20);
    t(`no sideways scroll on the board ${where}`, await noScroll());
    await p.goto(page + '#focus/G1');
    await settle();

    t(`no sideways scroll in the outline or Focus ${where}`, await p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth));
    await p.keyboard.press('1');
    await settle();
    t(`no sideways scroll in the outline ${where}`, await p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth));
    await contrastBoth(where);
    await p.keyboard.press('h');
    await settle();
  }

  // the page notes its use as outcome rows
  const events = noted();
  t('the views and the cards opened are noted', events['view-opened'] >= 8 && events['card-opened'] >= 4 && seen.every(s => s === 204), JSON.stringify(events) + ' ' + seen.join());
  const viewsNoted = new Set(posted.filter(q => q.get('event') === 'view-opened').map(q => q.get('detail')));
  t('a view-opened note is posted for each view shown, the map and the board too', ['outline', 'map', 'focus', 'board'].every(v => viewsNoted.has(v)) && !viewsNoted.has('answers'), [...viewsNoted].join());
  t('a ledger item is never written by the page', updated() === opened, opened + ' ' + updated());

  // a settled parent (G1, done, holding every item) is folded unless the selection's path runs through it
  const open = () => p.evaluate(() => document.querySelector('details[data-id="G1"]').open);
  const shown = id => p.locator(`.thr-view:not([hidden]) .thr-code[data-id="${id}"]`).first().isVisible();
  await p.setViewportSize({width: 1280, height: 900});
  await p.goto(page + '#outline/G2');
  await settle();
  t('a done parent is folded by default, its children hidden', !(await open()) && !(await shown('P4')));
  await p.locator('details[data-id="G1"] > summary .thr-tw').click();
  await settle();
  t('a done parent unfolds on click', (await open()) && await shown('P4'));
  await p.goto(page + '#outline/G2');
  await settle();
  await p.evaluate(() => { location.hash = '#outline/P4'; });
  await settle();
  t('a done parent opens when the selection path runs through it', (await open()) && await shown('P4'));

  // a change made elsewhere is drawn in place, the focus kept on the same code
  await p.setViewportSize({width: 1280, height: 900});
  await p.goto(page + '#outline/P2');
  await settle();
  await p.evaluate(() => { window.__same = 1; });
  await code('P4').focus();
  const before = await p.locator('.thr-code').count();
  ledger('noticed', address, 'a late stray line');
  await p.waitForFunction(n => document.querySelectorAll('.thr-code').length > n, before, {timeout: 12000}).catch(() => {});
  await settle();
  t('a change elsewhere is drawn in place', await p.locator('.thr-code').count() === before + 1 && await p.evaluate(() => window.__same) === 1);
  t('the focus stays on the same code through the redraw', await active() === 'thr-code|P4', await active());
  t('the hash and the selection are kept through the redraw', await hash() === '#outline/P2');

  t('no script error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

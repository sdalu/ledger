// item_codes.cjs -- an item's code in a real browser: run by test/browser_run.rb
// as `node item_codes.cjs PAGE_URL BROWSER ADDRESS` against the ledger of
// test/support/item_codes_fixture.rb. At 1280 and at 390 px: a click on a
// code in each surface (the five views, the pane, the band, the rail, the
// Record, the links page, and on the index the queue, Resume and the
// mounted pane) selects its item in place and opens the pane on it with the
// focus on its heading; a code is a real link with its two halves, named
// "ID, title", one tip on hover and on focus (aria-describedby); a row has
// one tab stop; a record's code reveals its record, scrolled to, opened and
// focused; every state's code is at 4.5:1 in both schemes; at 390 px a code
// has a 24 px target. No page error. At 1280 px it saves the Outline and
// the index as $SHOTS/$SHOT-outline.png and $SHOTS/$SHOT-index.png (tmp/
// and p46-after by default). The one tip, in each of those places and on
// the links page: hovering the code (clickable or inert) and focusing it, or
// the link that holds it, gives the same content (state, next step, age;
// risk and plan for a piece), and the same item says the same everywhere;
// the pointer leaving or Escape closes it. Prints one ok/FAIL line per check; exit 1 on
// any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const {execFileSync} = require('child_process');
const [url, which, address] = process.argv.slice(2);
const base = url.replace(/\/l\/\w+$/, '');
const lid = url.replace(/^.*\/l\//, '');
const shots = process.env.SHOTS || path.join(__dirname, '../../tmp');
const shot = process.env.SHOT || 'p46-after';

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': codes: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  const settle = () => p.waitForTimeout(350);
  const hash = () => p.evaluate(() => decodeURIComponent(location.hash));
  // the pane shows ID and its heading holds the focus
  const paneOn = id => p.evaluate(i => !!document.querySelector(`#thr-pane [data-pane="${i}"]`) && document.activeElement?.id === 'thr-pane-h', id);
  const waitPane = id => p.waitForFunction(i => !!document.querySelector(`#thr-pane [data-pane="${i}"]`) && document.activeElement?.id === 'thr-pane-h', id, {timeout: 6000}).catch(() => {});
  const open = async (view, id) => { await p.goto(`${url}#${view}/${id}`); await p.reload(); await p.waitForSelector(`#thr-pane [data-pane="${id}"]`, {timeout: 8000}).catch(() => {}); await settle(); };
  const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
  // a click by the coordinates of an element's box: Firefox cannot work them out for an SVG element in a scrolled box
  const clickAt = async loc => {
    await loc.evaluate(e => { const box = e.closest('.thr-mapbox'); if (box) box.scrollLeft += e.getBoundingClientRect().left - box.getBoundingClientRect().left - 20; window.scrollTo({top: scrollY + e.getBoundingClientRect().top - innerHeight / 2, behavior: 'instant'}); });
    const [x, y] = await loc.evaluate(e => { const r = e.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; });
    await p.mouse.move(x, y); await p.mouse.down(); await p.mouse.up();
  };
  // the one tip: the fields it shows now, or null while it is closed
  const tipNow = () => p.evaluate(() => {
    const b = document.getElementById('code-tip');
    if (!b?.matches(':popover-open')) return null;
    const g = k => b.querySelector('.tip-' + k)?.textContent ?? null;
    return {head: b.querySelector('b')?.textContent, state: g('state'), next: g('next'), touched: g('touched'), risk: g('risk'), plan: g('plan')};
  });
  // a code brought to the middle at once and the page left still before the pointer moves: hover()
  // scrolls with the page's smooth scroll, and a pointer landing mid-scroll leaves the code, which
  // closes its tip as it should
  const still = async loc => {
    await loc.evaluate(e => e.scrollIntoView({block: 'center', inline: 'nearest', behavior: 'instant'}));
    await p.waitForFunction(() => new Promise(r => { const y = scrollY; requestAnimationFrame(() => requestAnimationFrame(() => r(scrollY === y))); }), null, {timeout: 3000}).catch(() => null);
  };
  const hoverAt = async loc => {
    await loc.evaluate(e => { const box = e.closest('.thr-mapbox'); if (box) box.scrollLeft += e.getBoundingClientRect().left - box.getBoundingClientRect().left - 20; window.scrollTo({top: scrollY + e.getBoundingClientRect().top - innerHeight / 2, behavior: 'instant'}); });
    const [x, y] = await loc.evaluate(e => { const r = e.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; });
    await p.mouse.move(x, y);
  };
  const tipWell = f => !!f && /^[A-Z]\d+/.test(f.head) && !!f.state && /^(next: .+|no next step recorded)$/.test(f.next) && /^(touched .+|no time recorded)$/.test(f.touched);
  const known = {};
  // hover CODE, then focus ON (the code, or the link or button that holds an inert one; none where no link holds it): the same tip,
  // closed by the pointer leaving and by Escape; the same item says the same in every place
  const tipHere = async (name, code, on, where, drawer = false) => {
    if (await code.evaluate(e => e instanceof SVGElement)) await hoverAt(code); else { await still(code); await code.hover(); }
    await settle();
    const h = await tipNow();
    await p.mouse.move(0, 0);
    await settle();
    const left = await tipNow();
    let f = h, esc = null;
    if (on) {
      await on.evaluate(e => e.focus({preventScroll: true}));
      await settle();
      f = await tipNow();
      // a phone's drawer closes on Escape and on blur, which is not the tip's
      if (!drawer) { await p.keyboard.press('Escape'); await settle(); esc = await tipNow(); await on.evaluate(e => e.blur()); }
    }
    const key = x => JSON.stringify({...x, touched: null});
    t(`${name}: hover${on ? ' and focus' : ''} give the one tip, closed on leaving${on ? ' and on Escape' : ''} ${where}`, tipWell(h) && tipWell(f) && key(h) === key(f) && left === null && esc === null, JSON.stringify({h, f, left, esc}));
    const id = h?.head?.split(' ')[0];
    if (id && !(id in known)) known[id] = key(h);
    else if (id) t(`${name}: ${id} says the same as everywhere else ${where}`, known[id] === key(h), known[id] + ' vs ' + key(h));
  };
  const shape = id => p.evaluate(i => { const a = document.querySelector(`.thr-view:not([hidden]) a.code[data-code="${i}"]`); return a && {tag: a.tagName.toLowerCase(), href: a.getAttribute('href') || a.getAttribute('xlink:href'), label: a.getAttribute('aria-label'), halves: [...a.querySelectorAll('.l, .n, .lt, .nt')].map(h => h.textContent).join('|')}; }, id);

  for (const [w, h] of [[1280, 900], [390, 844]]) {
    const where = 'at ' + w + ' px';
    await p.setViewportSize({width: w, height: h});

    // the five views: a code selects its item in the view shown; the pane opens on it, its heading focused
    const surfaces = [['outline', 'P14', 'P13'], ['map', 'P14', 'P13'], ['focus', 'P14', 'P13'], ['board', 'P15', 'P14'], ['answers', 'U1', 'P2']];
    for (const [view, id, from] of surfaces) {
      await open(view, from);
      const loc = p.locator(`.thr-view:not([hidden]) a.code[data-code="${id}"]`).first();
      const s = await shape(id);
      t(`the ${view} draws ${id} as a real link with its two halves, named for its title ${where}`, !!s && (s.tag === 'a') && s.href === `#${view}/${id}` && s.halves.replace('|', '').startsWith(id[0]) && new RegExp('^' + id + ', ').test(s.label), JSON.stringify(s));
      await tipHere(`the ${view}`, loc, loc, where);
      if (view === 'map') await clickAt(loc); else await loc.click();
      await waitPane(id);
      await settle();
      t(`a click on ${id} in the ${view} selects it there and opens its pane, the heading focused ${where}`, await hash() === `#${view}/${id}` && await paneOn(id), await hash());
      t(`no sideways scroll in the ${view} ${where}`, await noScroll());
    }

    // one tab stop for an item in a row: the title link beside a code is out of the tab order
    await open('outline', 'P13');
    const stops = await p.evaluate(() => [...document.querySelectorAll('.thr-view:not([hidden]) .thr-node')].filter(n => n.querySelector('a.code')).map(n => [...n.querySelectorAll('a[href]')].filter(a => a.tabIndex >= 0 && (a.matches('a.code') || a.dataset.go)).length));
    t(`every outline row has one tab stop for its item ${where}`, stops.length > 5 && stops.every(n => n === 1), stops.join());
    await open('board', 'P14');
    const cards = await p.evaluate(() => [...document.querySelectorAll('.thr-view:not([hidden]) .thr-mini')].map(n => [...n.querySelectorAll('a[href]')].filter(a => a.tabIndex >= 0 && (a.matches('a.code') || a.dataset.go)).length));
    t(`every board card has one tab stop for its item ${where}`, cards.length > 5 && cards.every(n => n === 1), cards.join());
    await open('answers', 'P2');
    const nested = await p.evaluate(() => document.querySelectorAll('.thr-view:not([hidden]) a a.code, .thr-view:not([hidden]) a a[href]').length);
    t(`no code sits inside a link in the answers ${where}`, nested === 0, String(nested));

    // the tip: one, on hover and on keyboard focus, tied to the code by aria-describedby
    await open('outline', 'P13');
    const code = p.locator('.thr-view:not([hidden]) a.code[data-code="P14"]').first();
    await still(code);
    await code.hover();
    await settle();
    const tip = () => p.evaluate(() => ({open: document.getElementById('code-tip')?.matches(':popover-open'), by: document.activeElement?.getAttribute('aria-describedby'), count: document.querySelectorAll('#code-tip').length, text: document.getElementById('code-tip')?.innerText}));
    let ti = await tip();
    t(`a code gives one tip on hover ${where}`, ti.open && ti.count === 1 && /P14/.test(ti.text), JSON.stringify(ti));
    await p.mouse.move(0, 0);
    await settle();
    await code.focus();
    await settle();
    ti = await tip();
    t(`a code gives the tip on keyboard focus, tied by aria-describedby ${where}`, ti.open && ti.by === 'code-tip', JSON.stringify(ti));
    await p.keyboard.press('Escape');
    await settle();
    t(`Escape dismisses the tip ${where}`, !(await tip()).open);

    // Enter on a focused code selects its item
    await code.focus();
    await p.keyboard.press('Enter');
    await waitPane('P14');
    t(`Enter on a code selects its item and focuses the pane's heading ${where}`, await hash() === '#outline/P14' && await paneOn('P14'), await hash());

    // the pane: a code in it selects that item
    await open('outline', 'P14');
    const paneCode = p.locator('#thr-pane a.code[data-code="P13"]').first();
    await tipHere('the pane', paneCode, paneCode, where);
    await paneCode.click();
    await waitPane('P13');
    t(`a code in the pane selects its item and focuses the heading ${where}`, await hash() === '#outline/P13' && await paneOn('P13'), await hash());
    const why = await p.locator('#thr-pane a.thr-why').first().getAttribute('aria-label');
    t(`the pane keeps a named Why link ${where}`, /^Why P13/.test(why || ''), String(why));

    // the band: a place is a row (a link) holding an inert code
    await open('outline', 'P2');
    await open('outline', 'P1');
    const band = p.locator('#thr-band .band-pos a[data-pick]:visible').first();
    if (await band.count()) {
      const inner = await band.evaluate(a => [a.querySelectorAll('span.code').length, a.querySelectorAll('a.code').length, a.dataset.pick]);
      t(`the band's place holds an inert code in its own link ${where}`, inner[0] === 1 && inner[1] === 0, inner.join());
      await tipHere('the band', band.locator('span.code').first(), band, where);
      await band.click();
      await waitPane(inner[2]);
      t(`a click on the band's place selects its item and opens its pane ${where}`, await paneOn(inner[2]), (await hash()) + ' ' + inner[2]);
    } else console.log('skip ' + which + ': no band place shown at ' + w);

    // the rail: its rows hold an inert code and open the item in place
    await open('outline', 'P1');
    if (w < 600) await p.locator('[data-rail-toggle]').click();
    else if (await p.locator('#rail').getAttribute('data-state') !== 'open') await p.locator('[data-rail-toggle]').click();
    await settle();
    const rail = p.locator('#rail a.rq-link[data-item]').first();
    if (await rail.count()) {
      const target = await rail.getAttribute('data-item');
      t(`a rail row holds an inert code, no link inside its link ${where}`, await rail.evaluate(a => a.querySelectorAll('span.code').length === 1 && a.querySelectorAll('a').length === 0));
      await tipHere('the rail', rail.locator('span.code').first(), rail, where, true);
      await rail.click();
      await waitPane(target);
      t(`a click on a rail row opens its item in place on this page, the pane's heading focused ${where}`, await paneOn(target) && (await p.evaluate(() => location.pathname)).endsWith('/l/' + lid), await hash());
    } else console.log('skip ' + which + ': no queue row in the rail at ' + w);

    // the Record: a code of a record reveals it; a code of an item selects it
    await open('record', 'P13');
    await p.waitForSelector('.thr-view[data-view="record"] [data-record]', {timeout: 8000}).catch(() => {});
    const rec = await p.evaluate(() => ({x: [...document.querySelectorAll('[data-record]')].map(e => e.dataset.record), inert: document.querySelectorAll('.thr-view[data-view="record"] span.code').length, links: [...document.querySelectorAll('.thr-view[data-view="record"] a.code')].map(a => a.dataset.code)}));
    t(`the Record draws its records, their own codes inert and its references links ${where}`, rec.x.includes('F1') && rec.x.includes('C1') && rec.inert > 0 && rec.links.includes('F1'), JSON.stringify(rec));
    const ref = p.locator('.thr-view[data-view="record"] a.code[data-code="F1"]').first();
    await p.evaluate(() => document.querySelectorAll('.thr-view[data-view="record"] details').forEach(d => { d.open = false; }));
    await ref.evaluate(a => a.scrollIntoView({block: 'start'})).catch(() => {});
    await p.evaluate(() => document.querySelectorAll('.thr-view[data-view="record"] details').forEach(d => { d.open = true; }));
    await ref.click();
    await settle();
    const rev = await p.evaluate(() => { const a = document.activeElement; const r = a?.getBoundingClientRect(); return {id: a?.dataset?.record, inView: !!r && r.top >= 0 && r.bottom <= innerHeight, open: a?.closest('details')?.open ?? true}; });
    t(`a record's code reveals its record: focused, in view, its fold open ${where}`, rev.id === 'F1' && rev.inView && rev.open, JSON.stringify(rev));
    await p.goto(base + '/');
    await p.goto(`${url}#record/C1`);
    await p.waitForSelector('[data-record="C1"]', {timeout: 8000}).catch(() => {});
    await settle();
    t(`a fragment naming a record reveals it from another view, on load ${where}`, await p.evaluate(() => document.activeElement?.dataset?.record) === 'C1', await p.evaluate(() => document.activeElement?.outerHTML.slice(0, 60)));
    await open('record', 'P13');
    await p.waitForSelector('.thr-view[data-view="record"] a.code[data-code="P13"], .thr-view[data-view="record"] a.code[data-code="P14"]', {timeout: 8000}).catch(() => {});
    await p.evaluate(() => document.querySelectorAll('.thr-view[data-view="record"] details').forEach(d => { d.open = true; }));
    const itemRef = p.locator('.thr-view[data-view="record"] a.code:visible:not([data-code^="X"]):not([data-code^="F"]):not([data-code^="C"]):not([data-code^="D"]):not([data-code^="N"])').first();
    if (await itemRef.count()) {
      const id = await itemRef.getAttribute('data-code');
      await tipHere('the Record', itemRef, itemRef, where);
      await itemRef.click();
      await waitPane(id);
      t(`a code of an item in the Record selects it and opens its pane ${where}`, await paneOn(id), id + ' ' + await hash());
    } else console.log('skip ' + which + ': no item code in the Record at ' + w);

    // the links page: its codes are links, its own navigation kept
    await p.goto(`${base}/l/${lid}/why/P14`);
    const wl = await p.evaluate(() => ({links: [...document.querySelectorAll('a.code')].map(a => a.getAttribute('href')), inert: document.querySelectorAll('span.code').length}));
    t(`the links page draws its codes as links, the heading's to the ledger page ${where}`, wl.links.length >= 1 && wl.links.every(h => h.startsWith('/l/' + lid)) && wl.links.some(h => h === `/l/${lid}#outline/P14`), JSON.stringify(wl));
    await tipHere('the links page heading', p.locator('h1 a.code').first(), p.locator('h1 a.code').first(), where);
    if (await p.locator('span.code[data-state]').count()) await tipHere('the links page, an inert code', p.locator('span.code[data-state]').first(), null, where);
    await p.locator(`h1 a.code`).first().click();
    await p.waitForURL(new RegExp(`/l/${lid}#outline/P14`));
    await p.waitForSelector('#thr-pane [data-pane="P14"]', {timeout: 8000}).catch(() => {});
    t(`a code in the page's heading leads to the item on the ledger page ${where}`, await hash() === '#outline/P14' && await p.evaluate(() => !!document.querySelector('#thr-pane [data-pane="P14"]')), await hash());

    // the index: the queue, Resume and the mounted pane
    await p.goto(base + '/');
    await settle();
    const rowCodes = await p.evaluate(() => ({inRows: document.querySelectorAll('.q-link span.code, .res-item span.code, .rq-link span.code').length, nestedLinks: document.querySelectorAll('a a.code, a a').length}));
    t(`the index's rows hold inert codes, no link inside a link ${where}`, rowCodes.inRows > 0 && rowCodes.nestedLinks === 0, JSON.stringify(rowCodes));
    const qrow = p.locator('.q-link:visible').first();
    if (await qrow.count()) {
      const item = await qrow.getAttribute('data-item');
      const tabs = await p.evaluate(() => [...document.querySelectorAll('.q-item')].map(li => [...li.querySelectorAll('a[href]')].filter(a => a.tabIndex >= 0 && !a.dataset.att).length));
      t(`each queue row has one tab stop ${where}`, tabs.every(n => n === 1), tabs.join());
      await tipHere('the queue', qrow.locator('span.code').first(), qrow, where);
      await qrow.click();
      await waitPane(item);
      t(`a click on a queue row opens its item in the mounted pane, the heading focused ${where}`, await paneOn(item), item);
      const inPane = p.locator('#thr-pane a.code').first();
      if (await inPane.count()) {
        const id = await inPane.getAttribute('data-code');
        await inPane.click();
        await waitPane(id);
        t(`a code in the mounted pane opens that item in the pane ${where}`, await paneOn(id), id);
      } else console.log('skip ' + which + ': the first queue item has no code in its pane at ' + w);
      if (w === 1280) await p.screenshot({path: path.join(shots, `${shot}-index.png`)});
      await p.keyboard.press('Escape');
    }
    await p.goto(base + '/');
    await settle();
    const res = p.locator('.res-item:visible').first();
    if (await res.count()) {
      const item = await res.getAttribute('data-item');
      await tipHere('Resume', res.locator('span.code').first(), res, where);
      await res.click();
      await waitPane(item);
      t(`a click on a Resume row opens its item in the pane, the heading focused ${where}`, await paneOn(item), item);
    }
    await p.goto(base + '/');
    await settle();
    if (w === 1280) {
      // mark the ledger seen, then move it: the index lists what moved since
      await p.locator('[data-seen]').first().evaluate(b => b.click());
      await p.waitForTimeout(1500);
      execFileSync(path.join(__dirname, '../../bin/ledger'), ['piece', address, 'P2', '--doing', 'moving along for the index'], {env: process.env, stdio: 'ignore'});
      await p.goto(base + '/');
      await p.waitForSelector('#since a.pk', {timeout: 8000}).catch(() => {});
      await p.evaluate(() => document.querySelectorAll('#since details').forEach(d => { d.open = true; }));
    }
    const since = p.locator('#since a.pk:visible').first();
    if (await since.count()) {
      const item = await since.getAttribute('data-item');
      await tipHere('the moved-since list', since.locator('span.code').first(), since, where);
      await since.click();
      await waitPane(item);
      t(`a click on a moved-since row opens its item in the pane ${where}`, await paneOn(item), item);
    } else console.log('skip ' + which + ': nothing moved since, no row at ' + w);
    await p.goto(base + '/');
    await settle();
    t(`no sideways scroll on the index ${where}`, await noScroll());

    // the target: 24 px each way on a phone, centred on the code
    if (w < 600) {
      await open('outline', 'P13');
      const sizes = await p.evaluate(() => [...document.querySelectorAll('.thr-view:not([hidden]) a.code')].map(a => { const r = a.getBoundingClientRect(); return [Math.round(r.width * 10) / 10, Math.round(r.height * 10) / 10]; }));
      t(`every code is a target of 24 px each way on a phone ${where}`, sizes.length > 5 && sizes.every(([x, y]) => x >= 24 && y >= 24), sizes.filter(([x, y]) => x < 24 || y < 24).slice(0, 4).join(' | '));
    }
  }

  // the colour of each state, 4.5:1 on its own halves in both schemes; the six states are all on the Board
  await p.setViewportSize({width: 1280, height: 900});
  await open('board', 'P14');
  for (const scheme of ['light', 'dark']) {
    await p.emulateMedia({colorScheme: scheme});
    await settle();
    const r = await p.evaluate(() => {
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
      const worst = {};
      for (const code of document.querySelectorAll('a.code, span.code')) {
        const state = (code.className.match(/is-(\w+)/) || [, 'none'])[1];
        for (const half of code.querySelectorAll('.l, .n')) {
          const under = ground(half), fg = over(rgba(getComputedStyle(half).color), under), r = ratio(fg, under);
          if (!worst[state] || r < worst[state]) worst[state] = r;
        }
      }
      return worst;
    });
    const states = Object.keys(r);
    const low = Object.entries(r).filter(([, v]) => v < 4.5).map(([k, v]) => `${k} ${v.toFixed(2)}`);
    t(`every state's code is at 4.5:1, ${scheme} (${states.join(' ')}; lowest ${Math.min(...Object.values(r)).toFixed(2)})`, ['unopened', 'live', 'waiting', 'done'].every(s => states.includes(s)) && low.length === 0, low.join('; '));
  }
  await p.emulateMedia({colorScheme: 'light'});
  await open('outline', 'P13');
  await p.screenshot({path: path.join(shots, `${shot}-outline.png`)});

  t('no page error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });

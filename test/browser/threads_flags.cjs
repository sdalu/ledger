// threads_flags.cjs -- the threads page with the thread rules' flags in a real
// browser: run by test/browser_run.rb as `node threads_flags.cjs PAGE_URL
// BROWSER ADDRESS` against the ledger of test/support/threads_flags_fixture.rb
// (the threads fixture plus a noticed line untouched for 15 days, a goal with
// four side goals that a twin ledger at the same place repeats, and a piece
// untouched for 8 days with a live piece under it). Checks, at 1280 and at
// 390 px: each flagged thread carries a badge in words in the Outline, the
// Board and Focus and in the Map's box, and an item that is not flagged
// carries none; the list above the views names every flag with its code and
// what to do; the card gives a flagged thread a row; the list's codes take
// keyboard focus with a visible ring and keep it across a redraw of the views;
// every badge and the list at 4.5:1 in both schemes; no sideways scroll; the
// first command that reads the flags records each once for the day, and no
// more. Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const { execFileSync } = require('child_process');
const [url, which, address] = process.argv.slice(2);
const page = url;

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': threads flags: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const ledger = (...args) => execFileSync(path.join(__dirname, '../../bin/ledger'), args, {env: process.env, stdio: ['ignore', 'pipe', 'inherit']}).toString();
  const events = mechanism => (JSON.parse(ledger('threads-report', address, '--json')).mechanisms.find(m => m.mechanism === mechanism) || {}).events || {};
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));

  const settle = () => p.waitForTimeout(250);
  // the flagged list is a section of the band's panel, which its button opens
  const panel = async () => { if (!(await p.locator('#thr-wpanel').isVisible())) await p.locator('#thr-band [data-flag="flagged"]').click(); await settle(); };
  const open = async (view, id) => { await p.goto(`${page}#${view}/${id}`); await p.reload(); await settle(); };
  const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
  // the badges on the item `id` of the view shown
  const onItem = id => p.evaluate(i => { const c = document.querySelector(`.thr-view:not([hidden]) .thr-code[data-id="${i}"]`); const row = c && (c.closest('summary, .thr-node, .thr-mini') || c.parentElement); return row ? [...row.querySelectorAll('.thr-flag')].map(e => e.textContent.trim()) : null; }, id);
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
    const rows = [...document.querySelectorAll('.thr-flag, #thr-wpanel [data-flagged] .thr-owes, #thr-card dd')].filter(el => el.getClientRects().length && el.textContent.trim());
    const worst = Math.min(...rows.map(el => { const under = ground(el); return ratio(over(rgba(getComputedStyle(el).color), under), under); }));
    return {checked: rows.length, worst};
  });
  const contrastBoth = async where => {
    for (const scheme of ['light', 'dark']) {
      await p.emulateMedia({colorScheme: scheme});
      await settle();
      const r = await contrast();
      t(`every flag badge and the list are at 4.5:1, ${scheme}, ${where} (${r.checked} checked, lowest ${r.worst.toFixed(2)})`, r.checked > 0 && r.worst >= 4.5, String(r.worst));
    }
    await p.emulateMedia({colorScheme: 'light'});
  };

  // a noticed line is numbered by its row in the journal, which a run shares with other ledgers: found by its flag
  await open('outline', 'P13');
  await panel();
  const z = await p.evaluate(() => [...document.querySelectorAll('#thr-wpanel [data-flagged] li')].find(li => /unopened and untouched/.test(li.textContent)).querySelector('a').dataset.pick);

  for (const [w, h] of [[1280, 900], [390, 844]]) {
    const where = 'at ' + w + ' px';
    await p.setViewportSize({width: w, height: h});

    await open('outline', z);
    t(`the Outline says the noticed line is untouched, in words ${where}`, (await onItem(z))?.join() === 'flagged: untouched, drop?', String(await onItem(z)));
    t(`the Outline says the thread with live threads under it is idle ${where}`, (await onItem('P13'))?.join() === 'flagged: idle, live inside', String(await onItem('P13')));
    t(`the Outline names both flags of the goal ${where}`, (await onItem('G2'))?.join() === 'flagged: many side goals; duplicate goal', String(await onItem('G2')));
    t(`the Outline marks nothing else ${where}`, (await onItem('P1'))?.length === 0 && (await onItem('P14'))?.length === 0, String(await onItem('P1')));
    t(`no sideways scroll in the Outline ${where}`, await noScroll());

    // the list in the band's panel
    await open('outline', z);
    await panel();
    const list = await p.evaluate(() => { const el = document.querySelector('#thr-wpanel [data-flagged]'); return {shown: !!el && el.getClientRects().length > 0, rows: [...el.querySelectorAll('li')].map(li => li.querySelector('a').dataset.pick + ' ' + li.querySelector('.thr-owes').textContent.replace(/^[^:]*: /, '').trim())}; });
    t(`the list names each of the four rule flags and the kept piece without evidence with its code and what to do ${where}`, list.shown && list.rows.length === 5 && list.rows.some(r => /^P12 kept without evidence/.test(r)) && list.rows.some(r => /^Z\d+ unopened and untouched/.test(r)) && list.rows.some(r => /^P13 untouched with 1 live threads/.test(r)) && list.rows.some(r => /^G2 4 side goals/.test(r)) && list.rows.some(r => /^G2 same goal as L\d+/.test(r)), JSON.stringify(list));

    await open('focus', z);
    t(`Focus says it beside the state ${where}`, (await p.locator('.thr-big .thr-flag').innerText()) === 'flagged: untouched, drop?');
    t(`no sideways scroll in Focus ${where}`, await noScroll());
    await open('board', z);
    t(`the Board's card for it says it ${where}`, (await onItem(z))?.join() === 'flagged: untouched, drop?', String(await onItem(z)));
    t(`no sideways scroll in the Board ${where}`, await noScroll());
    await open('map', z);
    const box = await p.evaluate(zid => { const g = [...document.querySelectorAll('.thr-map .thr-gnode')].find(e => e.querySelector(`.thr-scode[data-id="${zid}"]`)); if (!g) return null; const r = g.querySelector('.box').getBBox(); const words = [...g.querySelectorAll('text')].filter(x => /flagged/.test(x.textContent)); return {words: words.length, fits: words.every(x => { const b = x.getBBox(); return b.x >= r.x && b.x + b.width <= r.x + r.width + 1; })}; }, z);
    t(`the Map's box for it carries the word, inside the box ${where}`, !!box && box.words === 1 && box.fits, JSON.stringify(box));
    t(`no sideways scroll beside the Map's own box ${where}`, await noScroll());

    // the card
    await open('outline', 'P13');
    await p.locator('.thr-view:not([hidden]) .thr-code[data-id="P13"]').first().click();
    await settle();
    const card = await p.locator('#thr-card').innerText();
    t(`the card gives the flag a row with what to do ${where}`, /FLAGGED\s+untouched with 1 live threads under it: split one into its own root, or close/i.test(card), card);
    await contrastBoth(`${where}, card open`);
    await p.keyboard.press('Escape');
    await settle();

    // keyboard: the band's button for the list takes focus with a ring and keeps it across a redraw of the views
    await open('outline', 'P1');
    const flagged = p.locator('#thr-band [data-flag="flagged"]');
    await flagged.focus();
    const ring = await flagged.evaluate(el => { const s = getComputedStyle(el); return el.matches(':focus-visible') && s.outlineStyle !== 'none' && parseFloat(s.outlineWidth) >= 2; });
    t(`the band's flagged button shows a focus ring ${where}`, ring);
    await p.keyboard.press('2');
    await settle();
    t(`its focus survives a switch of view ${where}`, await p.evaluate(() => document.activeElement.matches('#thr-band [data-flag="flagged"]')), await p.evaluate(() => document.activeElement.outerHTML.slice(0, 80)));
    await open('outline', 'P1');
    await panel();
    await contrastBoth(`${where}, outline and list`);
  }

  // the first command that reads the flags records each, once for the day
  ledger('status', address);
  ledger('status', address);
  const flagged = events('threads').flagged;
  t('the first command that read the flags recorded each, once', flagged === 4, String(flagged));
  t('no script error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

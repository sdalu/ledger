// threads_triggers.cjs -- the threads page with triggers in a real browser: run
// by test/browser_run.rb as `node threads_triggers.cjs PAGE_URL BROWSER ADDRESS`
// against the ledger of test/support/threads_triggers_fixture.rb (the threads
// fixture plus a parked piece, P13, whose trigger has fired). Checks, at 1280
// and at 390 px: a fired trigger is a badge in words on the item in the
// Outline, the Board and Focus, and in the Map's box, and the card gives it a
// row; a parked piece armed elsewhere is drawn armed after a reload and then
// fired once what it names has happened; a trigger armed on a piece that is not
// parked shows nothing; an item with none shows nothing; the first command
// that reads a fired trigger records it, once; every badge at 4.5:1 in both
// schemes; no sideways scroll. At 1280 px it saves the Focus view of the
// parked piece P3 before it is armed and after, as $SHOTS/trigger-before.png
// and trigger-after.png (tmp/ by default). Prints one ok/FAIL line per check;
// exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const { execFileSync } = require('child_process');
const [url, which, address] = process.argv.slice(2);
const page = url + '/threads';
const shots = process.env.SHOTS || path.join(__dirname, '../../tmp');

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': threads triggers: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const ledger = (...args) => execFileSync(path.join(__dirname, '../../bin/ledger'), args, {env: process.env, stdio: ['ignore', 'pipe', 'inherit']}).toString();
  const events = mechanism => (JSON.parse(ledger('threads-report', address, '--json')).mechanisms.find(m => m.mechanism === mechanism) || {}).events || {};
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));

  const settle = () => p.waitForTimeout(250);
  const open = async (view, id) => { await p.goto(`${page}#${view}/${id}`); await p.reload(); await settle(); };
  const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
  // the badges of the view shown, by the item they sit on
  const badges = () => p.evaluate(() => [...document.querySelectorAll('.thr-view:not([hidden]) .thr-trig')].map(e => e.textContent.trim()));
  const onItem = id => p.evaluate(i => { const c = document.querySelector(`.thr-view:not([hidden]) .thr-code[data-id="${i}"]`); const row = c && (c.closest('summary, .thr-node, .thr-mini') || c.parentElement); return row ? [...row.querySelectorAll('.thr-trig')].map(e => e.textContent.trim()) : null; }, id);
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
    const rows = [...document.querySelectorAll('.thr-trig, #thr-card dd')].filter(el => el.getClientRects().length && el.textContent.trim());
    const worst = Math.min(...rows.map(el => { const under = ground(el); return ratio(over(rgba(getComputedStyle(el).color), under), under); }));
    return {checked: rows.length, worst};
  });
  const contrastBoth = async where => {
    for (const scheme of ['light', 'dark']) {
      await p.emulateMedia({colorScheme: scheme});
      await settle();
      const r = await contrast();
      t(`every trigger badge is at 4.5:1, ${scheme}, ${where} (${r.checked} checked, lowest ${r.worst.toFixed(2)})`, r.checked > 0 && r.worst >= 4.5, String(r.worst));
    }
    await p.emulateMedia({colorScheme: 'light'});
  };

  // a trigger armed on a piece that is not parked: it is kept, and the page shows nothing
  ledger('piece', address, 'P9', '--trigger', 'commit');

  for (const [w, h] of [[1280, 900], [390, 844]]) {
    const where = 'at ' + w + ' px';
    await p.setViewportSize({width: w, height: h});

    // the fired trigger, on the item, in each view
    await open('outline', 'P13');
    t(`the Outline says the trigger fired, in words, on the parked piece ${where}`, (await onItem('P13'))?.join() === 'trigger fired: state P1 verified', String(await onItem('P13')));
    t(`the Outline shows none on a piece not parked, whatever it carries ${where}`, (await onItem('P9'))?.length === 0, String(await onItem('P9')));
    if (w === 1280) t(`the Outline shows none on an item with none ${where}`, (await onItem('P3'))?.length === 0, String(await onItem('P3')));
    t(`no sideways scroll in the Outline ${where}`, await noScroll());
    await open('focus', 'P13');
    t(`Focus says it beside the state ${where}`, (await p.locator('.thr-big .thr-trig.is-fired').innerText()) === 'trigger fired: state P1 verified');
    t(`no sideways scroll in Focus ${where}`, await noScroll());
    await open('board', 'P13');
    t(`the Board's card for it says it ${where}`, (await onItem('P13'))?.join() === 'trigger fired: state P1 verified', String(await onItem('P13')));
    t(`no sideways scroll in the Board ${where}`, await noScroll());
    await open('map', 'P13');
    const box = await p.evaluate(() => { const g = [...document.querySelectorAll('.thr-map .thr-gnode')].find(e => e.querySelector('.thr-scode[data-id="P13"]')); if (!g) return null; const r = g.querySelector('.box').getBBox(); const words = [...g.querySelectorAll('text')].filter(x => /trigger fired/.test(x.textContent)); return {words: words.length, fits: words.every(x => { const b = x.getBBox(); return b.x >= r.x && b.x + b.width <= r.x + r.width + 1; })}; });
    t(`the Map's box for it carries the word, inside the box ${where}`, !!box && box.words === 1 && box.fits, JSON.stringify(box));
    t(`no sideways scroll beside the Map's own box ${where}`, await noScroll());

    // the card
    await open('outline', 'P13');
    await p.locator('.thr-view:not([hidden]) .thr-code[data-id="P13"]').first().click();
    await settle();
    const card = await p.locator('#thr-card').innerText();
    t(`the card gives the trigger a row: its state, its text and when ${where}`, /TRIGGER\s+fired: state P1 verified, \d{4}-/i.test(card), card);
    await contrastBoth(`${where}, card open`);
    await p.keyboard.press('Escape');
    await settle();

    // armed live: before and after
    await open('focus', 'P3');
    if (w === 1280) t(`a parked piece with no trigger shows none ${where}`, (await badges()).length === 0, (await badges()).join());
    if (w === 1280) {
      await p.locator('.thr-view:not([hidden])').screenshot({path: path.join(shots, 'trigger-before.png')});
      ledger('piece', address, 'P3', '--trigger', 'commit');
    }
    await open('focus', 'P3');
    t(`a trigger armed elsewhere is drawn armed, parked piece, in words ${where}`, (await p.locator('.thr-big .thr-trig.is-armed').innerText()) === 'trigger armed: commit');
    if (w === 1280) await p.locator('.thr-view:not([hidden])').screenshot({path: path.join(shots, 'trigger-after.png')});
    await open('outline', 'P3');
    await contrastBoth(`${where}, outline`);
  }

  // what it names happens: armed turns fired once the commit is recorded
  ledger('piece', address, 'P1', '--commits', 'a1b2c3d');
  await open('focus', 'P3');
  t('the commit recorded elsewhere turns it to fired on the next draw', (await p.locator('.thr-big .thr-trig.is-fired').innerText()) === 'trigger fired: commit');

  // the first command that reads a fired trigger records it, once
  ledger('status', address);
  ledger('status', address);
  const fired = events('triggers');
  t('the first command that read the triggers fired recorded each, once', fired.fired === 2 && fired.armed >= 1, JSON.stringify(fired));
  t('no script error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

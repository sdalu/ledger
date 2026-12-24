// threads.cjs -- the threads page in a real browser: run by test/browser_run.rb
// as `node threads.cjs PAGE_URL BROWSER ADDRESS` against the ledger of
// test/support/threads_fixture.rb (PAGE_URL is the ledger's page; the threads
// page is its /threads). Checks, at 1280 and at 390 px: the page opens on the
// outline at where the session is, the keys 1 to 5 and the tabs switch the
// views (three of them say they are coming), a title opens Focus, the
// selection lives in the URL's fragment and survives a reload, the pin (where
// the session is) is drawn apart from the selection and h returns to it, a
// code gives a hint on hover or on keyboard focus which Escape dismisses and
// a card on a click, focus moving to the card's close button and back to the
// code, the page notes the view and the card opened (as outcome rows, never a
// ledger item), a change made elsewhere is drawn in place and keeps focus on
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
  const opened = updated();
  const noted = () => JSON.parse(ledger('threads-report', address, '--json')).mechanisms.find(m => m.mechanism === 'page').events;
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [], seen = [];
  p.on('pageerror', e => errors.push(String(e)));
  p.on('response', r => { if (r.url().endsWith('/threads/seen')) seen.push(r.status()); });

  const hash = () => p.evaluate(() => decodeURIComponent(location.hash));
  const visible = () => p.evaluate(() => [...document.querySelectorAll('.thr-view')].filter(s => !s.hidden).map(s => s.dataset.view));
  const active = () => p.evaluate(() => { const a = document.activeElement; return a ? (a.className || a.tagName) + '|' + (a.dataset.id || '') : ''; });
  const tipOpen = () => p.evaluate(() => document.getElementById('thr-tip').matches(':popover-open'));
  const cardOpen = () => p.evaluate(() => document.getElementById('thr-card').matches(':popover-open'));
  const code = id => p.locator(`.thr-view:not([hidden]) .thr-code[data-id="${id}"]`).first();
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
    const sels = ['.thr-chip', '.thr-pin', '.thr-ttl', '.thr-nx', '.thr-code', '.thr-code .l', '.thr-code .n', '.thr-tabs a', '.thr-tabs kbd', '.thr-selbar', '.thr-selbar b',
      '.thr-why', '.thr-where', '.thr-label', '.thr-col h3', '.thr-bigttl', '.thr-crumbs .c', '.thr-crumbs a', '.thr-mini a', '.thr-jump button', '#thr-tip', '#thr-card', '#thr-card dt', '#thr-card dd', '#thr-card b'];
    const worst = {};
    let checked = 0;
    for (const sel of sels) for (const el of document.querySelectorAll(sel)) {
      if (!el.getClientRects().length || !el.textContent.trim()) continue;
      const fg = over(rgba(getComputedStyle(el).color), ground(el));
      const r = ratio(fg, ground(el));
      checked++;
      if (!worst[sel] || r < worst[sel]) worst[sel] = r;
    }
    return {checked, low: Object.entries(worst).filter(([, r]) => r < 4.5).map(([s, r]) => s + ' ' + r.toFixed(2)), min: Math.min(...Object.values(worst))};
  });
  const contrastBoth = async where => {
    for (const scheme of ['light', 'dark']) {
      await p.emulateMedia({colorScheme: scheme});
      await settle();
      const r = await contrast();
      t(`every chip and text is at 4.5:1, ${scheme}, ${where}` + ` (${r.checked} checked, lowest ${r.min.toFixed(2)})`, r.checked > 30 && r.low.length === 0, r.low.join('; '));
    }
    await p.emulateMedia({colorScheme: 'light'});
  };

  for (const [w, h] of [[1280, 900], [390, 844]]) {
    const where = 'at ' + w + ' px';
    await p.setViewportSize({width: w, height: h});
    await p.goto(page);
    await settle();

    // keys and tabs
    for (const [key, view] of [['3', 'focus'], ['1', 'outline']]) {
      await p.keyboard.press(key);
      await settle();
      const tab = await p.evaluate(() => document.querySelector('.thr-tabs a[aria-current="page"]')?.dataset.view);
      t(`key ${key} shows ${view} alone ${where}`, (await visible()).join() === view && tab === view && (await hash()).startsWith('#' + view + '/'), await hash());
    }
    for (const key of ['2', '4', '5']) await p.keyboard.press(key);
    await settle();
    t(`keys 2, 4 and 5 do nothing yet ${where}`, (await visible()).join() === 'outline' && (await hash()).startsWith('#outline/'), await hash());
    const coming = await p.evaluate(() => [...document.querySelectorAll('.thr-tabs a.is-coming')].map(a => [a.dataset.view, a.getAttribute('aria-disabled'), a.tabIndex, a.title]));
    t(`Map, Board and Answers are marked coming, not focusable ${where}`, coming.map(c => c.join('|')).join() === 'map|true|-1|Map: coming,board|true|-1|Board: coming,answers|true|-1|Answers: coming', JSON.stringify(coming));
    await p.locator('.thr-tabs a[data-view="map"]').click({force: true});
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
    t(`Focus lists four siblings then +k more ${where}`, capped === 4 && more === '+7 more', capped + ' ' + more);
    await p.locator('.thr-col:nth-child(1) a[data-go="outline"]').click();
    await settle();
    t(`+k more opens the Outline at the parent ${where}`, await hash() === '#outline/G1', await hash());
    await p.keyboard.press('3');
    await settle();
    t(`a goal's Focus lists the items inside it ${where}`, await hash() === '#focus/G1' && await p.locator('.thr-col:nth-child(2) .thr-mini').count() === 16);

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

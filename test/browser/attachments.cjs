// attachments.cjs -- the attachments marker in a real browser: run by
// test/browser_run.rb as `node attachments.cjs PAGE_URL BROWSER ADDRESS`
// against the ledger of test/support/attachments_fixture.rb (P2 two pictures,
// P6 a figure, O1 a page, P13 a picture and a diff, every other item none; the
// Answers view groups U1 under P2 and U4 under O1). At 390, 1280 and 1920 px
// every view that lists items carries the marker on the ones that have
// something and on no other (the Outline, the Map's boxes, Focus, the Board,
// the Answers groups, the Record's rows, the band's waiting entries), each
// under its accessible name, none of them a sideways scroll, the legend names
// the four glyphs, a click opens the item in the pane on its Pictures fold or
// its change (the Outline's fold not toggled by it), the keyboard does the
// same, and the index's queue row opens the right item of the right ledger.
// The marker's text and glyph are at 4.5:1 in both schemes. $ATT_SHOT names a
// PNG to save of the Outline at 1280 px. Prints one ok/FAIL line per check;
// exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [url, which] = process.argv.slice(2);

const NAMES = {P2: '2 pictures', P6: 'a figure', O1: 'a page', P13: 'a picture, a diff'};
const NONE = ['G1', 'G2', 'P1', 'P3', 'P4', 'P5'];

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': attachments: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  const settle = () => p.waitForTimeout(300);
  const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
  const view = name => `.thr-view[data-view="${name}"]`;
  const go = async (where) => { await p.goto(url + '#' + where); await p.locator(view(where.split('/')[0])).waitFor(); await settle(); };
  // [id, accessible name] of the markers of a box, in the order drawn
  const markers = (box, sel = '[data-att]') => p.locator(`${box} ${sel}`).evaluateAll(l => l.map(e => [e.dataset.att, e.getAttribute('aria-label')]));
  const named = (list, id) => (list.find(([i]) => i === id) || [])[1];
  const byName = (list, want) => Object.entries(want).every(([id, name]) => named(list, id) === name);
  // whether the pane's element is on show inside the pane's own scroll box
  const shown = sel => p.evaluate(s => {
    const el = document.querySelector(s), box = document.querySelector('#thr-pane .thr-pane-scroll');
    if (!el || !box) return false;
    const a = el.getBoundingClientRect(), r = box.getBoundingClientRect();
    return a.height > 0 && a.top >= r.top - 2 && a.top < r.bottom - 8;
  }, sel);
  const pane = id => p.locator(`#thr-pane [data-pane="${id}"]`).waitFor();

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
    const svgGround = el => {
      for (let e = el.parentElement; e && e.tagName !== 'svg'; e = e.parentElement) {
        const r = [...e.children].find(c => c.tagName === 'rect');
        if (r) return over(rgba(getComputedStyle(r).fill), ground(el.ownerSVGElement));
      }
      return ground(el.ownerSVGElement);
    };
    const low = [];
    let checked = 0, min = 21;
    // the count of an HTML marker and its glyph's stroke, on the marker's own ground; an SVG marker's text and strokes on its pill
    for (const el of document.querySelectorAll('.thr-att .k, .thr-att-key')) {
      if (!el.getClientRects().length) continue;
      const under = ground(el);
      const r = ratio(over(rgba(getComputedStyle(el).color), under), under);
      const g = el.querySelector('path');
      const stroke = g ? ratio(over(rgba(getComputedStyle(g).stroke), under), under) : 21;
      checked++; min = Math.min(min, r, stroke);
      if (r < 4.5 || stroke < 4.5) low.push(`${el.textContent.trim()} ${Math.min(r, stroke).toFixed(2)}`);
    }
    for (const el of document.querySelectorAll('g.thr-att text, g.thr-att path')) {
      if (!el.getClientRects().length) continue;
      const under = svgGround(el);
      const color = el.tagName === 'text' ? getComputedStyle(el).fill : getComputedStyle(el).stroke;
      const r = ratio(over(rgba(color), under), under);
      checked++; min = Math.min(min, r);
      if (r < 4.5) low.push(`svg ${el.tagName} ${r.toFixed(2)}`);
    }
    return {checked, low, min};
  });
  const contrastBoth = async (where) => {
    for (const scheme of ['light', 'dark']) {
      await p.emulateMedia({colorScheme: scheme});
      await settle();
      const r = await contrast();
      t(`the markers' text and glyphs are at 4.5:1, ${scheme}, ${where} (${r.checked} checked, lowest ${r.min.toFixed(2)})`, r.checked >= 2 && r.low.length === 0, r.low.join('; '));
    }
    await p.emulateMedia({colorScheme: 'light'});
  };

  if (process.env.ATT_SHOT) { await go('outline/P2'); await p.screenshot({path: process.env.ATT_SHOT}); }

  for (const w of [390, 1280, 1920]) {
    const at = `at ${w} px`;
    await p.setViewportSize({width: w, height: w === 390 ? 844 : 900});

    // the Outline: a marker on each item that has something, named in words, and on no other
    await go('outline/P1');
    const outline = await markers(view('outline'));
    t(`the outline marks exactly the four items, by name, ${at}`, outline.length === 4 && byName(outline, NAMES), JSON.stringify(outline));
    t(`the outline marks none of the others, ${at}`, NONE.every(id => !named(outline, id)));
    const size = await p.locator(`${view('outline')} [data-att="P13"]`).boundingBox();
    t(`a marker is a target of 24 px at least, ${at}`, size && size.height >= 24 && size.width >= 24, JSON.stringify(size));
    t(`the marker's glyphs are not read aloud, only its name, ${at}`, await p.locator(`${view('outline')} [data-att="P13"]`).evaluate(e => e.getAttribute('aria-label') === 'a picture, a diff' && [...e.querySelectorAll('.k, svg')].every(x => x.getAttribute('aria-hidden') === 'true')));
    t(`no sideways scroll in the outline, ${at}`, await noScroll());
    if (w === 1280) {
      await contrastBoth(`${at}, outline`);
    }

    // the Map: the boxes' own markers, on their bottom edge
    await go('map/P2');
    const map = await markers(view('map'), 'g.thr-att');
    t(`the map marks the boxes of the pieces that have something, ${at}`, map.length >= 3 && byName(map, {P2: NAMES.P2, P6: NAMES.P6, P13: NAMES.P13}) && map.every(([id, name]) => NAMES[id] === name), JSON.stringify(map));
    await go('map/O1');
    t(`the map marks the question's box once it is shown, ${at}`, named(await markers(view('map'), 'g.thr-att'), 'O1') === 'a page');
    t(`a map marker is a button for the keyboard, ${at}`, await p.locator(`${view('map')} g.thr-att`).evaluateAll(l => l.every(e => e.getAttribute('role') === 'button' && e.tabIndex === 0)));
    t(`no sideways scroll with the map, ${at}`, await noScroll());
    if (w === 1280) await contrastBoth(`${at}, map`);

    // Focus: the large thread and the cards around it
    await go('focus/P13');
    t(`focus marks the selected thread, ${at}`, named(await markers(`${view('focus')} .thr-big`), 'P13') === 'a picture, a diff');
    const cards = await markers(`${view('focus')} .thr-mini`);
    t(`focus marks the cards around it that have something, ${at}`, cards.length > 0 && cards.every(([id, name]) => NAMES[id] === name), JSON.stringify(cards));

    // the Board: a card each, the others' columns cut to four
    await go('board/P2');
    const board = await markers(view('board'));
    t(`the board marks its cards that have something, ${at}`, board.length >= 2 && named(board, 'P2') === '2 pictures' && board.every(([id, name]) => NAMES[id] === name), JSON.stringify(board));
    t(`no sideways scroll with the board, ${at}`, await noScroll());

    // Answers: the heading of the thread an ask sits under
    await go('answers/U1');
    const answers = await markers(`${view('answers')} .thr-agroup h3`);
    t(`the answers mark the threads their asks sit under, ${at}`, answers.length === 3 && byName(answers, {P2: NAMES.P2, P6: NAMES.P6, O1: NAMES.O1}), JSON.stringify(answers));

    // the Record: the rows of the lists, the folds opened
    await go('record/P6');
    await p.locator(`${view('record')} .done-fold`).first().waitFor();
    await p.evaluate(() => document.querySelectorAll('.thr-view[data-view="record"] details').forEach(d => { d.open = true; }));
    const record = await markers(view('record'));
    t(`the record marks its done pieces and open questions that have something, ${at}`, named(record, 'P13') === 'a picture, a diff' && named(record, 'P6') === 'a figure' && named(record, 'O1') === 'a page', JSON.stringify(record));
    t(`the record marks none of the others, ${at}`, record.every(([id, name]) => NAMES[id] === name));
    t(`no sideways scroll with the record, ${at}`, await noScroll());

    // the band: the waiting entries
    await go('outline/P1');
    await p.locator('#thr-wait').click();
    await p.locator('#thr-wpanel').waitFor({state: 'visible'});
    const band = await markers('#thr-wpanel');
    t(`the band's waiting entries are marked, ${at}`, named(band, 'O1') === 'a page' && band.every(([id, name]) => NAMES[id] === name), JSON.stringify(band));
    await p.keyboard.press('Escape');
    t(`no sideways scroll with the band open, ${at}`, await noScroll());

    // the legend names the four glyphs beside the states
    await p.locator('.legend-btn').click();
    await p.locator('#thr-legend').waitFor({state: 'visible'});
    const keys = await p.locator('.thr-akeys .thr-att-key').allTextContents();
    t(`the legend names the four glyphs, ${at}`, keys.map(k => k.trim()).join() === 'picture,page,figure,diff', keys.join());
    t(`the legend's keys are drawn, ${at}`, await p.locator('.thr-akeys svg').evaluateAll(l => l.length === 4 && l.every(s => s.getBoundingClientRect().width > 0)));
    await p.keyboard.press('Escape');
  }

  // the click, at 1280 px: the item opens in the pane on its Pictures fold or its change
  await p.setViewportSize({width: 1280, height: 900});
  await go('outline/P1');
  const row = p.locator(`${view('outline')} summary:has([data-att="P2"])`);
  const before = await row.evaluate(s => s.parentElement.open);
  await p.locator(`${view('outline')} [data-att="P2"]`).click();
  await pane('P2');
  await settle();
  t('a click on the marker selects the item', await p.evaluate(() => location.hash) === '#outline/P2');
  t('it opens the pane on the Pictures fold, open', await p.locator('#thr-pane details[data-key="pics"]').evaluate(d => d.open) && await shown('#thr-pane details[data-key="pics"]'));
  t('it does not fold or unfold the outline row', await row.evaluate(s => s.parentElement.open) === before);

  await p.locator(`${view('outline')} [data-att="P13"] [data-att-fold="diff"]`).click();
  await pane('P13');
  await settle();
  t('the diff glyph opens the pane on the change', await shown('#thr-pane [data-section="change"]'));
  await p.locator(`${view('outline')} [data-att="P13"] [data-att-fold="pics"]`).click();
  await settle();
  t('the picture glyph of the same marker opens the Pictures fold', await shown('#thr-pane details[data-key="pics"]'));
  // settled items stand in closed groups of the outline: open them
  await p.evaluate(() => document.querySelectorAll('.thr-view[data-view="outline"] details').forEach(d => { d.open = true; }));
  await p.locator(`${view('outline')} [data-att="P6"]`).click();
  await pane('P6');
  await settle();
  t('a marker of a figure opens its Pictures fold, the pane following the item', await shown('#thr-pane details[data-key="pics"]'));

  // the keyboard: Enter on the marker, in the outline and in the map
  await p.locator(`${view('outline')} [data-att="O1"]`).focus();
  await p.keyboard.press('Enter');
  await pane('O1');
  await settle();
  t('Enter on a marker opens its Pictures fold', await shown('#thr-pane details[data-key="pics"]'));
  await go('map/P1');
  await p.locator(`${view('map')} g.thr-att[data-att="P2"]`).focus();
  await p.keyboard.press('Enter');
  await pane('P2');
  await settle();
  t('Enter on a map marker opens the item on its Pictures fold', await p.evaluate(() => location.hash) === '#map/P2' && await shown('#thr-pane details[data-key="pics"]'));

  // the same click in the Record, where the fold the user closed is opened again
  await go('record/P1');
  await p.evaluate(() => document.querySelectorAll('.thr-view[data-view="record"] details').forEach(d => { d.open = true; }));
  await p.locator(`${view('record')} [data-att="P13"] [data-att-fold="diff"]`).first().click();
  await pane('P13');
  await settle();
  t('a marker in the Record opens the pane on the change, the Record staying', await shown('#thr-pane [data-section="change"]') && await p.locator(view('record')).isVisible());

  // narrow: the pane is a sheet under the views, raised from its minimum
  await p.setViewportSize({width: 390, height: 844});
  await go('outline/P1');
  await go('outline/P2');
  t('control: no sideways scroll with P2 selected, at 390 px', await noScroll());
  await go('outline/P1');
  await p.locator('#thr-pane [data-sheet-set="min"]').click();
  await p.locator(`${view('outline')} [data-att="P2"]`).click();
  await pane('P2');
  await settle();
  t('narrow, a click raises a minimised sheet and opens the Pictures fold', await p.locator('#thr-pane').getAttribute('data-sheet') !== 'min' && await shown('#thr-pane details[data-key="pics"]'));
  const wide = await p.evaluate(() => [...document.querySelectorAll('body *')].filter(e => e.getBoundingClientRect().right > document.documentElement.clientWidth + 1 && ![...(function* () { for (let x = e.parentElement; x; x = x.parentElement) yield x; })()].some(x => /auto|scroll|hidden|clip/.test(getComputedStyle(x).overflowX))).slice(0, 4).map(e => (e.closest('[data-id]') || e.closest('li') || e).textContent.slice(0, 40) + '|' + e.tagName + '.' + e.className + '@' + Math.round(e.getBoundingClientRect().right) + '/' + document.documentElement.clientWidth + '/' + document.documentElement.scrollWidth).join(' '));
  t('no sideways scroll after the click, at 390 px', await noScroll(), wide);

  // the index: the queue's row opens the right item of the right ledger on its fold
  const lid = new URL(url).pathname.split('/').pop();
  await p.setViewportSize({width: 1280, height: 900});
  await p.goto(new URL('/', url).href);
  // the queue lives in the rail, folded to squares at 1280: open it
  if ((await p.locator('#rail').getAttribute('data-state')) !== 'open') await p.locator('[data-rail-toggle]').click();
  await settle();
  await p.locator('.q-item:visible').first().waitFor();
  await p.locator('[data-expand-all]').click();
  const entry = p.locator(`.q-item [data-att="O1"][data-att-lid="${lid}"]`);
  t('the index marks the queue entry of this ledger by name', await entry.count() === 1 && await entry.getAttribute('aria-label') === 'a page');
  t('the index marks no entry that carries nothing', await p.locator('.q-item .thr-att').evaluateAll(l => l.every(e => e.getAttribute('aria-label')) ));
  await entry.scrollIntoViewIfNeeded();
  await entry.click();
  await p.locator('#thr-pane [data-pane="O1"]').waitFor();
  await settle();
  t('a click in the queue opens the item in the pane on its Pictures fold', await p.evaluate(() => location.hash) === `#open/${lid}/O1` && await shown('#thr-pane details[data-key="pics"]'));
  for (const w of [390, 1920]) {
    await p.setViewportSize({width: w, height: 900});
    t(`no sideways scroll on the index with the pane open, at ${w} px`, await noScroll());
  }

  t('the page raised no error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.log('FAIL ' + which + ': attachments: ' + e.stack); process.exit(1); });

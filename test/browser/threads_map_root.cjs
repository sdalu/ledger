// threads_map_root.cjs -- the Map's path in a real browser: run by
// test/browser_run.rb as `node threads_map_root.cjs PAGE_URL BROWSER ADDRESS`
// against the ledger of test/support/threads_deep_fixture.rb (G2 and a chain
// of six pieces under it, P13 to P18). Checks, at 1280 px, at 390 px (the pane
// sheet at Half) and at 1920 px (the Map as the second view beside the
// Outline), after opening the Map on the deepest thread: the boxes of the
// path from the goal to it stand on one row; the path does not fit the Map's
// box, so the selection is wholly in the visible area, the goal's chip (a
// button named for the goal, its code in it) shows in a gutter at the Map's
// left edge, beside the scrolling box and not over it, with its text at 4.5:1
// in both schemes, the goal's box is out of view, and a click on the chip
// brings the goal's box into view and moves focus to the goal's code; the chip
// also works from the keyboard (Enter). With the chip shown, the element at the
// centre of every fold button and box code in view is that element, never the
// chip, at the first scroll and after the click. A path that
// fits (P14 at 1280 px) shows both ends and no chip. No sideways scroll. At
// 1280 px it saves the page as $SHOTS/$SHOT.png (tmp/ and map-after by
// default). Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const [url, which] = process.argv.slice(2);
const shots = process.env.SHOTS || path.join(__dirname, '../../tmp');
const shot = process.env.SHOT || 'map-after';
const CHAIN = ['G2', 'P13', 'P14', 'P15', 'P16', 'P17', 'P18'];

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': map root: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  const settle = () => p.waitForTimeout(250);
  // the boxes of the chain: their place in the SVG and on screen, and the Map's own box
  const read = () => p.evaluate(ids => {
    const mb = document.querySelector('.thr-view:not([hidden]) .thr-mapbox');
    const m = mb.getBoundingClientRect();
    const box = id => {
      const g = document.querySelector(`.thr-map .thr-scode[data-id="${id}"]`)?.closest('.thr-gnode');
      const r = g?.querySelector('.box');
      if (!r) return null;
      const s = r.getBoundingClientRect();
      return {y: Number(r.getAttribute('y')), left: s.left, right: s.right};
    };
    return {area: {left: m.left, right: m.right}, boxes: ids.map(box)};
  }, CHAIN);
  const inside = (x, area) => !!x && x.left >= area.left - 1 && x.right <= area.right + 1;
  const chip = () => p.locator('.thr-view:not([hidden]) .thr-rootchip');
  // the fold buttons and box codes whose centre is in the Map's box: how many, and which of them have something else at their centre
  const covered = () => p.evaluate(() => {
    const mb = document.querySelector('.thr-view:not([hidden]) .thr-mapbox'), m = mb.getBoundingClientRect();
    const hit = [...mb.querySelectorAll('.thr-fold, .thr-scode')].map(e => {
      const r = e.getBoundingClientRect(), x = r.left + r.width / 2, y = r.top + r.height / 2;
      return {id: e.dataset.id, x, y, top: document.elementFromPoint(x, y), e};
    }).filter(h => h.x >= m.left && h.x <= m.right && h.y >= m.top && h.y <= m.bottom);
    return {seen: hit.length, bad: hit.filter(h => !h.e.contains(h.top)).map(h => `${h.id}:${h.top?.className?.baseVal ?? h.top?.className}`)};
  });
  // the chip's text against its own ground (it is solid), in the scheme given
  const ratio = scheme => p.emulateMedia({colorScheme: scheme}).then(() => p.evaluate(() => {
    const el = document.querySelector('.thr-view:not([hidden]) .thr-rootchip');
    const ctx = document.createElement('canvas').getContext('2d', {willReadFrequently: true});
    const rgba = css => { ctx.clearRect(0, 0, 1, 1); ctx.fillStyle = '#000'; ctx.fillStyle = css; ctx.fillRect(0, 0, 1, 1); const d = ctx.getImageData(0, 0, 1, 1).data; return [d[0], d[1], d[2]]; };
    const lum = c => { const f = v => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; }; return 0.2126 * f(c[0]) + 0.7152 * f(c[1]) + 0.0722 * f(c[2]); };
    const [x, y] = [lum(rgba(getComputedStyle(el).color)), lum(rgba(getComputedStyle(el).backgroundColor))].sort((m, n) => n - m);
    return (x + 0.05) / (y + 0.05);
  }));

  for (const [w, h, view] of [[1280, 900, 'map'], [390, 844, 'map'], [1920, 1000, 'outline']]) {
    const where = 'at ' + w + ' px';
    await p.emulateMedia({colorScheme: 'light'});
    await p.setViewportSize({width: w, height: h});
    await p.goto(`${url}#${view}/P18`);
    await p.reload();
    await settle();
    if (w < 1024) { await p.click('[data-sheet-set="half"]'); await settle(); }
    const {area, boxes} = await read();
    t(`the whole chain is drawn ${where}`, boxes.every(Boolean), JSON.stringify(boxes));
    const ys = boxes.map(x => x && x.y);
    t(`the path stands on one row ${where}`, new Set(ys).size === 1, ys.join(' '));
    const root = boxes[0], sel = boxes[boxes.length - 1];
    t(`the path does not fit the Map's box ${where}`, sel.right - root.left > area.right - area.left, JSON.stringify({root, sel, area}));
    t(`the selection is wholly in the Map's visible area ${where}`, inside(sel, area), `sel ${sel.left}-${sel.right}, area ${area.left}-${area.right}`);
    t(`the goal's box is out of view ${where}`, !inside(root, area));
    const c = chip();
    t(`the goal's chip shows with its code ${where}`, await c.isVisible() && (await c.textContent()).includes('G2'), await c.count() + '');
    t(`the chip is a button with a name ${where}`, await c.evaluate(e => e.tagName === 'BUTTON' && /G2/.test(e.getAttribute('aria-label') || '')));
    const left = await c.evaluate(e => e.getBoundingClientRect().left), edge = await p.evaluate(() => document.querySelector('.thr-view:not([hidden]) .thr-mapwrap').getBoundingClientRect().left);
    t(`the chip stands at the Map's left edge, left of its scrolling box ${where}`, left >= edge && left < edge + 24 && await c.evaluate(e => e.getBoundingClientRect().right) <= area.left, `${left} vs ${edge}, box from ${area.left}`);
    const cov = await covered();
    t(`nothing the box draws lies under the chip: the codes and fold buttons in view are what a point at their centre hits ${where}`, cov.seen > 0 && cov.bad.length === 0, `${cov.seen} seen, under something else: ${cov.bad.join(' ')}`);
    if (w === 1280) await p.screenshot({path: path.join(shots, shot + '.png')});
    for (const scheme of ['light', 'dark']) { const r = await ratio(scheme); t(`the chip's text is at 4.5:1 in the ${scheme} scheme ${where}`, r >= 4.5, r.toFixed(2)); }
    await p.emulateMedia({colorScheme: 'light'});
    await c.click();
    await settle();
    const back = await read();
    t(`a click on the chip brings the goal's box into view ${where}`, inside(back.boxes[0], back.area), JSON.stringify(back.boxes[0]));
    t(`and focus is on the goal's code ${where}`, await p.evaluate(() => document.activeElement?.dataset?.id === 'G2'));
    const after = await covered();
    t(`still nothing under the chip after the click ${where}`, after.seen > 0 && after.bad.length === 0, `${after.seen} seen, under something else: ${after.bad.join(' ')}`);
    // from the keyboard: the same, with Enter
    await p.goto(`${url}#${view}/P18`);
    await p.reload();
    await settle();
    if (w < 1024) { await p.click('[data-sheet-set="half"]'); await settle(); }
    await c.focus();
    await p.keyboard.press('Enter');
    await settle();
    const key = await read();
    t(`Enter on the chip brings the goal's box into view ${where}`, inside(key.boxes[0], key.area), JSON.stringify(key.boxes[0]));
    t(`no sideways scroll ${where}`, await p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth));
  }

  // a path that fits: the goal and the selection both in the area, no chip
  await p.setViewportSize({width: 1280, height: 900});
  await p.goto(`${url}#map/P14`);
  await p.reload();
  await settle();
  const near = await read();
  t('a path that fits has its goal and its selection in the Map\'s area at 1280 px', inside(near.boxes[0], near.area) && inside(near.boxes[2], near.area), JSON.stringify(near));
  t('and shows no chip', !(await chip().isVisible()));
  t('no script error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

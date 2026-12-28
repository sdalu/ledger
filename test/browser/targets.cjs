// targets.cjs -- the small click targets keep a hit area of 24 by 24 CSS px
// (WCAG 2.2, 2.5.8): run by test/browser_run.rb as `node targets.cjs BASE
// LEDGER BROWSER` on the fixture's ledger and the index, at 1280 and 390 px
// wide. For the sort and filter choices of .waiting-view the element that
// takes the click is the label around the radio; for an a.code and for
// the "in a new tab" link under a picture it is the link, whose hit area may
// reach past its drawn box, so each is probed with elementFromPoint at the
// four corners of a 24 px square centred on it. $TARGETS_SHOT names a
// directory to save PNGs of the Order/Show controls and of a card head with
// its id link. Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const crypto = require('crypto');
const [base, ledger, which] = process.argv.slice(2);
const page = '/l/' + crypto.createHash('sha1').update(ledger).digest('hex').slice(0, 10);
const MIN = 24;

(async () => {
  let fails = 0;
  const t = (n, ok, why) => {
    console.log((ok ? 'ok   ' : 'FAIL ') + which + ': ' + n + (ok || !why ? '' : ' -- ' + why));
    if (!ok) fails++;
  };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});

  // The hit area of the nth element matching SEL: the drawn box, and whether
  // the four corners of a MIN px square centred on it still reach it (or
  // something inside it).
  const probe = (p, sel, n) => p.evaluate(([sel, n, MIN]) => {
    const el = [...document.querySelectorAll(sel)].filter(e => e.getClientRects().length)[n];
    el.scrollIntoView({block: 'center', inline: 'nearest'});
    const r = el.getBoundingClientRect();
    const cx = r.left + r.width / 2, cy = r.top + r.height / 2, h = MIN / 2 - 0.5;
    const reach = [[-h, -h], [h, -h], [-h, h], [h, h]].map(([dx, dy]) => {
      const hit = document.elementFromPoint(cx + dx, cy + dy);
      return !!hit && el.contains(hit);
    });
    return {w: r.width, h: r.height, reach: reach.every(Boolean)};
  }, [sel, n, MIN]);
  const size = x => x.w.toFixed(1) + 'x' + x.h.toFixed(1);

  for (const width of [1280, 390]) {
    const p = await b.newPage({viewport: {width, height: 900}});
    const errors = [];
    p.on('pageerror', e => errors.push(String(e)));
    for (const [where, url] of [['ledger page', base + page], ['index', base + '/']]) {
      await p.goto(url);
      await p.waitForTimeout(500);
      // the ledger page's order and filter are in the band's panel, which the Waiting button opens
      if (where === 'ledger page') await p.locator('#thr-wait').click();
      const labels = where === 'ledger page' ? '.thr-waits-view label' : '.waiting-view label';
      const n = await p.locator(labels + ':visible').count();
      if (n === 0) {
        console.log('skip ' + which + ': ' + where + ' at ' + width + ' has no Order/Show controls');
      } else {
        for (let i = 0; i < n; i++) {
          const x = await probe(p, labels, i);
          t(where + ' ' + width + ': choice ' + (i + 1) + ' of Order/Show takes the click in a ' + size(x) + ' box',
            x.w >= MIN && x.h >= MIN && x.reach);
        }
      }
    }
    await p.goto(base + page);
    await p.waitForTimeout(500);
    await p.evaluate(() => document.querySelectorAll('details').forEach(d => { d.open = true; }));
    // an item code is a 24 px target on a phone only (public/viewer.css); its own check is test/browser/item_codes.cjs
    for (const [name, sel] of [...(width < 600 ? [['item code', 'a.code']] : []), ['link under a picture', ':is(.mockup, .mock-tile) figcaption a']]) {
      const n = await p.locator(sel + ':visible').count();
      if (n === 0) { console.log('skip ' + which + ': no ' + name + ' in the pane of the first item at ' + width); continue; }
      for (let i = 0; i < Math.min(n, 6); i++) {
        const x = await probe(p, sel, i);
        t(name + ' ' + (i + 1) + ' at ' + width + ': hit area reaches 24 px each way (drawn ' + size(x) + ')', x.reach);
      }
    }
    // no row reflows: the page does not scroll sideways
    t('no horizontal scroll at ' + width, await p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth));
    t('no page error at ' + width, errors.length === 0, errors.join('; '));
    await p.close();
  }

  if (process.env.TARGETS_SHOT) {
    const p = await b.newPage({viewport: {width: 1280, height: 900}});
    await p.goto(base + page);
    await p.waitForTimeout(800);
    await p.evaluate(() => document.querySelectorAll('details').forEach(d => { d.open = true; }));
    const dir = process.env.TARGETS_SHOT;
    await p.locator('#thr-wait').click();
    const wv = p.locator('.thr-waits-view').first();
    if (await wv.isVisible()) await wv.screenshot({path: dir + '/' + which + '-order-show.png'});
    await p.close();
  }
  await b.close();
  process.exit(fails ? 1 : 0);
})();

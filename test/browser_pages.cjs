// browser_pages.cjs -- every live ledger's page of a running viewer, in one
// browser: run by test/browser_run.rb as `node browser_pages.cjs BASE
// BROWSER`, BROWSER chrome or firefox, PLAYWRIGHT_CORE the library (the
// signed-in shim). Each page loads with no script error and no refused
// request, holds no horizontal scroll at 1300 and 390 pixels, and every
// picture it names is served. Prints one ok/FAIL line per check; exit 1
// on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [base, which] = process.argv.slice(2);

(async () => {
  let fails = 0;
  const t = (n, ok, why) => {
    console.log((ok ? 'ok   ' : 'FAIL ') + which + ': ' + n + (ok || !why ? '' : ' -- ' + why));
    if (!ok) fails++;
  };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1300, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  p.on('response', r => { if (r.status() >= 400) errors.push(r.status() + ' ' + r.url()); });

  await p.goto(base + '/');
  const pages = await p.evaluate(() =>
    [...document.querySelectorAll('.tree a.nm-link[href^="/l/"]')].map(a => a.getAttribute('href')));
  t('the index lists the ledgers', pages.length > 0);
  for (const page of pages) {
    for (const width of [1300, 390]) {
      errors.length = 0;
      await p.setViewportSize({width, height: 900});
      await p.goto(base + page);
      const wide = await p.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
      t(page + ' at ' + width + 'px: no horizontal scroll', wide <= 0, wide + 'px');
      t(page + ' at ' + width + 'px: no error, no refused request', errors.length === 0, errors.join('; '));
    }
    const pictures = await p.evaluate(() =>
      [...new Set([...document.querySelectorAll('[data-src^="/m/"], a[href^="/m/"]')]
        .map(e => e.getAttribute('data-src') || e.getAttribute('href')))]);
    for (const url of pictures) {
      const r = await p.request.get(base + url);
      t(url + ' is served', r.status() === 200, String(r.status()));
    }
  }
  // a mockup placed as a directory is drawn by its index.html in a tile;
  // its page and the image it loads are fetched by that tile's frame,
  // asserted from outside (the frame is an opaque origin). The tile's
  // iframe is lazy: it is scrolled into view before anything is awaited.
  errors.length = 0;
  await p.setViewportSize({width: 1300, height: 900});
  // the pane draws the tile open, so its frame may fetch before any wait
  // starts: collect the responses from before the navigation
  const seen = {};
  const keep = r => { for (const name of ['index.html', 'logo.svg']) if (r.url().endsWith('/deck/' + name)) seen[name] = r; };
  p.on('response', keep);
  // the ledger that holds the directory mockup, whatever order the index lists the ledgers in
  const deck = p.locator('iframe[src$="/deck/index.html"]');
  for (const page of pages) {
    await p.goto(base + page + '#outline/O3');
    await p.waitForTimeout(800);
    if (await deck.count() === 1) break;
  }
  t('a directory mockup is drawn in a tile', await deck.count() === 1);
  if (await deck.count() === 1) {
    const waitFor = async (name) => {
      for (let i = 0; i < 100 && !seen[name]; i++) await p.waitForTimeout(100);
      return seen[name] || null;
    };
    // O3 is answered: its mockups sit in the closed "Change your answer"
    // fold, whose content is not rendered, so open the folds around it
    await deck.evaluate(el => {
      for (let d = el.closest('details'); d; d = d.parentElement?.closest('details')) d.open = true;
    });
    await deck.scrollIntoViewIfNeeded();
    const frame = await (await deck.elementHandle()).contentFrame();
    const [html, svg] = await Promise.all([waitFor('index.html'), waitFor('logo.svg')]);
    p.off('response', keep);
    const box = await deck.boundingBox();
    t('the tile\'s frame loads the directory\'s index.html', html?.status() === 200 && html.frame() === frame, String(html?.status()));
    t('the tile\'s frame loads the directory\'s image', svg?.status() === 200 && svg.frame() === frame, String(svg?.status()));
    t('the tile\'s frame has a size', !!box && box.width > 0 && box.height > 0, JSON.stringify(box));
    t('no refused request for the directory', errors.length === 0, errors.join('; '));
  }
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });

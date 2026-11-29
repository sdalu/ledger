// pairs.cjs -- a text Before/After pair and an HTML mockup in the picture
// pane: run by test/browser_run.rb as `node pairs.cjs PAGE_URL BROWSER`
// against the ledger of test/support/pairs_fixture.rb (P1's text pair, O1's
// page). Checks that each side of the pair opens its own full text in the
// pane, and that the HTML tile's caption Expand opens its page there, with
// no page error. $PAIR_SHOT names a PNG to save of the pane opened on the
// After side. Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [url, which] = process.argv.slice(2);

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  await p.goto(url);

  const pair = p.locator('figure.mock-tile.is-pair').first();
  const sides = pair.locator('.side');
  t('the pair has two sides', await sides.count() === 2);
  t('a text side has no iframe', await pair.locator('iframe').count() === 0);
  t('each side holds its own full text', await sides.evaluateAll(
    els => els.every(e => e.querySelectorAll('pre.figure-full[hidden]').length === 1)));
  // the open pane may lie over a button of a wide page; the click is the button's own
  const press = loc => loc.evaluate(e => e.click());
  const pane = p.locator('aside.mock-pane');
  const paneText = async () => (await pane.locator('.pane-view pre').first().textContent().catch(() => '')) || '';

  await press(sides.nth(0).locator('button.a-expand'));
  await pane.waitFor();
  let text = await paneText();
  t('Before opens the before text', text.startsWith('BEFORE the reorder'), text.slice(0, 40));
  t('the pane is titled with the side', /\(before\)/.test(await pane.locator('.pane-title').textContent()));

  await press(sides.nth(1).locator('button.a-expand'));
  text = await paneText();
  t('After opens the after text', text.startsWith('AFTER the reorder'), text.slice(0, 40));
  t('the pane shows the whole text, not its thumbnail',
    text.includes('row 18: item 1 in new order'), text.slice(-40));
  // a transition may still be running: settle, then look
  await p.waitForTimeout(800);
  if (process.env.PAIR_SHOT) await p.screenshot({path: process.env.PAIR_SHOT});

  const tile = p.locator('#q-O1 figure.mock-tile').first();
  const expand = tile.locator('figcaption button.a-expand[data-kind="page"]');
  t('the HTML tile has an Expand beside Open in a new tab',
    await expand.count() === 1 && await expand.isVisible()
      && await tile.locator('figcaption a[target="_blank"]').count() === 1);
  await press(expand);
  const frame = pane.locator('.pane-view iframe');
  t('Expand opens the page in the pane', await frame.count() === 1
    && /page\.html/.test(await frame.getAttribute('src') || ''));
  t('the page stays where it was', new URL(p.url()).pathname === new URL(url).pathname);
  t('no page error', errors.length === 0, errors.join(' | '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

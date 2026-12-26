// threads_pane_pictures.cjs -- the pictures of an item's pane in a real
// browser: run by test/browser_run.rb as `node threads_pane_pictures.cjs
// PAGE_URL BROWSER` against the ledger of test/support/pane_pictures_fixture.rb
// (P2's SVG before/after, P1's text pair, O1's page and its option A's own
// picture). At 1280 px a thumbnail of the pane opens the lightbox beside the
// page, Esc closes it and leaves the item's pane as it was, the focus back on
// the thumbnail; at 390 px the lightbox is a dialog, closed the same way. The
// pictures fold is open, the option's picture sits under it in the answer
// form, and nothing scrolls sideways. $PANE_PICS_SHOT names a PNG to save of
// the pane at 1280 px with P2's pair drawn. Prints one ok/FAIL line per check;
// exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [url, which] = process.argv.slice(2);

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': pane pictures: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  const settle = () => p.waitForTimeout(300);
  const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
  const focused = () => p.evaluate(() => { const a = document.activeElement; return a ? a.getAttribute('data-label') || a.tagName : ''; });
  const select = async id => {
    await p.goto(url + '#focus/' + id);
    await p.locator(`[data-pane-body] [data-pane="${id}"]`).waitFor();
    await settle();
  };
  const fold = () => p.locator('[data-pane-body] details[data-key="pics"]');

  // wide: the lightbox beside the page
  await select('P2');
  t('the pictures fold is open', await fold().evaluate(e => e.open));
  const pair = fold().locator('figure.mock-tile.is-pair');
  t('a before/after is one tile of two thumbnails', await pair.count() === 1 && await pair.locator('.side button.a-expand img').count() === 2);
  t('the thumbnails are drawn', await pair.locator('img').evaluateAll(l => l.every(i => i.complete && i.naturalWidth > 0)));
  t('no text link stands in for a tile', await fold().locator('a[href^="/m/"]:not(figcaption a)').count() === 0);
  await fold().evaluate(e => e.scrollIntoView({block: 'start'}));
  await settle();
  if (process.env.PANE_PICS_SHOT) await p.screenshot({path: process.env.PANE_PICS_SHOT});
  const thumb = pair.locator('.side button.a-expand').first();
  await thumb.click();
  const lightbox = p.locator('aside.mock-pane');
  await lightbox.waitFor();
  await settle();
  t('a click opens the lightbox on that picture', await lightbox.locator('.pane-view img').count() === 1 && /before/.test(await lightbox.locator('.pane-title').textContent()));
  await p.keyboard.press('Escape');
  await settle();
  t('Escape closes the lightbox', await lightbox.isHidden());
  t('the item pane stays as it was', await p.locator('[data-pane-body] [data-pane="P2"]').count() === 1 && await p.locator('#thr-pane').isVisible() && await fold().evaluate(e => e.open));
  t('the focus is back on the thumbnail', /before/.test(await focused()), await focused());

  // a text pair, and a question's page with its option's picture
  await select('P1');
  t('a text pair is one tile too', await fold().locator('figure.mock-tile.is-pair .side').count() === 2);
  await select('O1');
  t('the question\'s picture is a tile', await fold().locator('figure.mock-tile > button.a-expand[data-kind="page"]').count() === 1);
  const shot = p.locator('[data-pane-body] form[data-form="answer"] .thr-shot button.a-expand');
  t('the option\'s own picture sits under it in the answer form', await shot.count() === 1);
  await shot.click();
  await lightbox.waitFor();
  t('the option\'s thumbnail opens the lightbox', await lightbox.isVisible());
  await p.keyboard.press('Escape');
  await settle();
  t('Escape closes it, the pane and the form stay', await lightbox.isHidden() && await p.locator('[data-pane-body] form[data-form="answer"]').count() === 1);
  t('no sideways scroll at 1280 px', await noScroll());

  // narrow: a dialog over the page
  await p.setViewportSize({width: 390, height: 844});
  await select('P2');
  t('no sideways scroll at 390 px', await noScroll());
  const narrow = fold().locator('.side button.a-expand').first();
  await narrow.scrollIntoViewIfNeeded();
  await narrow.click();
  const dialog = p.locator('dialog.mock-dialog');
  await dialog.waitFor();
  t('narrow, the lightbox is a modal dialog', await dialog.evaluate(d => d.open));
  await p.keyboard.press('Escape');
  await settle();
  t('Escape closes the dialog', await dialog.evaluate(d => !d.open));
  t('the item pane stays', await p.locator('[data-pane-body] [data-pane="P2"]').count() === 1 && await fold().evaluate(e => e.open));
  t('the focus is back on the thumbnail', /before/.test(await focused()), await focused());
  await select('O1');
  const optionShot = p.locator('[data-pane-body] form[data-form="answer"] .thr-shot button.a-expand');
  await optionShot.scrollIntoViewIfNeeded();
  await optionShot.click();
  await dialog.waitFor();
  t('narrow, the option\'s thumbnail opens the dialog', await dialog.evaluate(d => d.open));
  await p.keyboard.press('Escape');
  await settle();
  t('and Escape closes it', await dialog.evaluate(d => !d.open));
  t('no page error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

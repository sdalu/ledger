// commit_diff.cjs -- the staged diff under a card awaiting its commit word,
// in a real browser: run by test/browser_run.rb as `node commit_diff.cjs
// PAGE_URL BROWSER ADDRESS` against test/support/diff_fixture.rb: P1 and P2
// hold one staged tree of three files (one long and wide). Checks: the
// shared tree drawn once and linked, git's header lines gone, Open all and
// Close all (a button, by keyboard too), an opened fold capped at 60vh
// with its own scroll both ways. $DIFF_SHOT names a png for a screenshot
// of the card with every fold open. Prints one ok/FAIL line per check;
// exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [url, which] = process.argv.slice(2);

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1100, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  await p.goto(url);

  const card = p.locator('li[id="p-P1"]');
  const folds = card.locator('details.diff-file');
  if (process.env.DIFF_SHOT) {
    await folds.evaluateAll(a => a.forEach(d => { d.open = true; }));
    await card.scrollIntoViewIfNeeded();
    await card.screenshot({path: process.env.DIFF_SHOT});
    await folds.evaluateAll(a => a.forEach(d => { d.open = false; }));
  }

  t('the first card draws the diff as a summary of three folds', await folds.count() === 3);
  const later = p.locator('li[id="p-P2"] section.commit-diff');
  t('the later card draws no diff', await later.locator('.diff-text').count() === 0);
  t('the later card says it holds the same tree, linked to P1',
    (await later.innerText()).includes('Same staged tree as P1') && await later.locator('a[href="#p-P1"]').count() === 1, await later.innerText());

  const text = await card.locator('section.commit-diff').innerText();
  await folds.evaluateAll(a => a.forEach(d => { d.open = true; }));
  const all = await card.locator('.diff-text').allInnerTexts();
  t('no git header line in any file', !all.some(s => /^(diff --git|index |--- |\+\+\+ |new file mode)/m.test(s)), all.join('').slice(0, 200));
  t('the hunk lines stay', all.every(s => /^@@ /m.test(s)));
  await folds.evaluateAll(a => a.forEach(d => { d.open = false; }));

  const button = card.locator('button.diff-toggle');
  t('the control is a button of type button, labelled Open all',
    await button.count() === 1 && await button.evaluate(e => e.tagName === 'BUTTON' && e.type === 'button') && (await button.innerText()).trim() === 'Open all', text);
  const states = () => folds.evaluateAll(a => a.map(d => d.open));
  t('every fold starts closed', (await states()).every(o => !o));
  await button.click();
  t('Open all opens every fold', (await states()).every(Boolean));
  t('the label then reads Close all', (await button.innerText()).trim() === 'Close all');

  const long = folds.first().locator('.diff-text');
  const m = await long.evaluate(e => ({h: e.clientHeight, sh: e.scrollHeight, w: e.clientWidth, sw: e.scrollWidth, oy: getComputedStyle(e).overflowY, ox: getComputedStyle(e).overflowX, vh: innerHeight}));
  t('an opened fold is at most 60vh tall', m.h <= m.vh * 0.6 + 1, JSON.stringify(m));
  t('the long file scrolls vertically in the fold', m.sh > m.h && m.oy === 'auto', JSON.stringify(m));
  t('the wide file scrolls sideways in the fold', m.sw > m.w && m.ox === 'auto', JSON.stringify(m));
  const moved = await long.evaluate(e => { e.scrollTop = 200; e.scrollLeft = 100; return [e.scrollTop, e.scrollLeft]; });
  t('the fold scrolls on its own, both ways', moved[0] > 0 && moved[1] > 0, String(moved));
  t('the page has no sideways overflow', await p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth));

  await button.click();
  t('Close all closes every fold', (await states()).every(o => !o));
  t('the label reads Open all again', (await button.innerText()).trim() === 'Open all');

  await button.focus();
  await p.keyboard.press('Enter');
  t('the button works from the keyboard', (await states()).every(Boolean));
  await folds.nth(1).locator('summary').click();
  // the toggle event is asynchronous: the label follows it
  await p.waitForFunction(() => document.querySelector('#p-P1 .diff-toggle').textContent.trim() === 'Open all', null, {timeout: 3000}).catch(() => {});
  t('closing one fold makes the label Open all', (await button.innerText()).trim() === 'Open all');
  t('no page error', errors.length === 0, errors.join(' '));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });

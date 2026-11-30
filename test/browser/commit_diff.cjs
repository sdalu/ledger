// commit_diff.cjs -- the staged diff under a card awaiting its commit word,
// in a real browser: run by test/browser_run.rb as `node commit_diff.cjs
// PAGE_URL BROWSER ADDRESS` against test/support/diff_fixture.rb: P1 and P2
// hold one staged tree of fourteen files in directories (one long and
// wide). Checks: the +/- counts aligned across rows at 1280 and 390 px
// with no sideways page scroll and the folds opening, the grouping and
// order, the scope text once and clamped, one row's note, the shared tree
// drawn once and linked, git's header lines gone, Open all and Close all
// (a button, by keyboard too), an opened fold capped at 60vh with its own
// scroll both ways. $DIFF_SHOT names a png for a screenshot of the card
// with every fold closed. Prints one ok/FAIL line per check; exit 1 on
// any FAIL.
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
    await card.scrollIntoViewIfNeeded();
    await card.screenshot({path: process.env.DIFF_SHOT});
  }

  t('the first card draws the diff as a summary of fourteen folds', await folds.count() === 14);
  const rows = () => card.locator('details.diff-file > summary').evaluateAll(a => a.map(s => {
    const col = c => s.querySelector(c)?.getBoundingClientRect();
    const r = s.getBoundingClientRect();
    return {add: col('.add')?.right, del: col('.del')?.right, bin: col('.diff-binary')?.right, right: r.right, name: s.querySelector('.diff-name').textContent};
  }));
  const layout = async w => {
    await p.setViewportSize({width: w, height: 900});
    const r = await rows();
    const counted = r.filter(x => x.add !== undefined);
    t(w + ' px: the +N counts end on one line', counted.every(x => Math.abs(x.add - counted[0].add) < 1), JSON.stringify(counted.map(x => x.add)));
    t(w + ' px: the -N counts end on one line', counted.every(x => Math.abs(x.del - counted[0].del) < 1), JSON.stringify(counted.map(x => x.del)));
    t(w + ' px: the counts stay inside the row', r.every(x => (x.del ?? x.bin) <= x.right + 1));
    t(w + ' px: the page has no sideways overflow', await p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth));
    const first = card.locator('details.diff-file').first();
    await first.locator('summary').click();
    t(w + ' px: a fold opens', await first.evaluate(d => d.open));
    await first.locator('summary').click();
    t(w + ' px: and closes', await first.evaluate(d => !d.open));
  };
  await layout(1280);
  await layout(390);
  await p.setViewportSize({width: 1100, height: 900});

  const heads = await card.locator('.diff-dir').allInnerTexts();
  t('a directory of several files heads them, the lone ones stand at the top level',
    heads.includes('hw/drivers/dw1000/') && heads.includes('docs/') && !heads.some(h => h.startsWith('zephyr')), heads.join('|'));
  const names = await card.locator('.diff-name').allInnerTexts();
  t('largest first: long.txt leads, a lone path stays whole', names[0] === 'long.txt' && names.includes('zephyr/Kconfig'), names.join('|'));
  const scope = card.locator('details.diff-scope');
  const closed = await scope.locator('.diff-scope-text').evaluate(e => e.clientHeight / parseFloat(getComputedStyle(e).lineHeight));
  t('the scope text is shown once, clamped to two lines', await scope.count() === 1 && closed <= 2.2, String(closed));
  await scope.locator('summary').click();
  const opened = await scope.locator('.diff-scope-text').evaluate(e => e.getBoundingClientRect().height);
  t('the scope text opens in full', await scope.evaluate(d => d.open) && opened > 0);
  await scope.locator('summary').click();
  const notes = await card.locator('.diff-what').evaluateAll(a => a.map(e => e.closest('summary').querySelector('.diff-name').textContent));
  t('one row carries a note, the root README', notes.length === 1 && notes[0] === 'README.md', notes.join('|'));
  const later = p.locator('li[id="p-P2"] section.commit-diff');
  t('the later card draws no diff', await later.locator('.diff-text').count() === 0);
  t('the later card says it holds the same tree, linked to P1',
    (await later.innerText()).includes('Same staged tree as P1') && await later.locator('a[href="#p-P1"]').count() === 1, await later.innerText());

  const text = await card.locator('section.commit-diff').innerText();
  await folds.evaluateAll(a => a.forEach(d => { d.open = true; }));
  const all = await card.locator('.diff-text').allInnerTexts();
  t('no git header line in any file', !all.some(s => /^(diff --git|index |--- |\+\+\+ |new file mode)/m.test(s)), all.join('').slice(0, 200));
  t('the hunk lines stay', all.filter(s => !/^Binary files/m.test(s)).every(s => /^@@ /m.test(s)));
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

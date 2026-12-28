// closed.cjs -- a closed ledger's read-only page, in a real browser: run by
// test/browser_run.rb as `node closed.cjs PAGE_URL BROWSER ADDRESS` against
// the abandoned ledger of test/support/closed_fixture.rb (PAGE_URL is the
// live address of its URL id, which a closed ledger does not keep: the page
// is found from the list at /closed, through the index's link). Checks: the
// list, the banner, no form and no control that writes, no switch or tray
// the script adds, no /stamp or /events fetched and no reload, the links
// page read-only too, a fold that still opens, no overflow at 390 px, the
// one tip of a code (state, next step, age) on hover at 1280 and 390 px.
// Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [url, which] = process.argv.slice(2);
const base = new URL(url).origin;

// what a page that writes nothing holds none of
const WRITES = ['form', 'textarea', 'select', 'input', 'button[type="submit"]',
  '.waker', '.waker-switch', '.waker-unread', '.batch-switch', '.a-batch',
  '.tray-bar', '.tray-line', '.say', '.give-all', '.drop-fold', '.abandon-fold',
  '.close-fold', '.comment-fold', '.note-fold', '#say-note', '#inbox',
  'section.waiting', '.waiting-view'];

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 390, height: 844}});
  const live = [];
  p.on('request', r => { if (/\/(stamp|events)(\?|$)/.test(new URL(r.url()).pathname + new URL(r.url()).search)) live.push(r.url()); });

  await p.goto(base + '/');
  const link = await p.locator('a[href="/closed"]').first();
  t('the index links to Closed ledgers', (await link.textContent()).trim() === 'Closed ledgers');
  await link.click();
  await p.waitForURL('**/closed');
  const project = 'closed-' + which;
  const row = p.locator('tbody tr', {has: p.locator('td', {hasText: new RegExp('^' + project + '$')})});
  t('the list holds the ledger, abandoned', (await row.count()) === 1 && (await row.locator('.state').textContent()).trim() === 'abandoned', await p.locator('tbody').innerText());
  const listWrites = await p.evaluate(sels => sels.filter(s => document.querySelector(s)), WRITES);
  t('the list draws nothing that writes', listWrites.length === 0, listWrites.join(' '));
  await row.locator('a').first().click();
  await p.waitForURL(/\/closed\/L\d+$/);
  await p.waitForLoadState('load');
  // what the index and the list fetched before is not this page's
  live.length = 0;

  const banner = (await p.locator('.closed-banner').textContent()).trim();
  t('the banner says when and how', /^Closed \d{4}-\d\d-\d\d, abandoned$/.test(banner), banner);
  t('the page is the closed kind', await p.evaluate(() => document.body.dataset.page) === 'closed');
  t('the page is the ledger\'s', (await p.locator('h1').first().textContent()).trim() === project);
  const writes = await p.evaluate(sels => sels.filter(s => document.querySelector(s)), WRITES);
  t('no form, no control that writes, no section of what waits', writes.length === 0, writes.join(' '));
  t('no form element at all', await p.evaluate(() => document.forms.length) === 0);
  t('no switch', await p.evaluate(() => document.querySelectorAll('[role="switch"]').length) === 0);

  // the one tip: an inert code of the page gives it on hover, closed on leaving
  for (const w of [1280, 390]) {
    await p.setViewportSize({width: w, height: 844});
    const code = p.locator('span.code[data-state]:visible').first();
    await code.scrollIntoViewIfNeeded();
    await code.hover();
    await p.waitForTimeout(350);
    const tip = await p.evaluate(() => {
      const b = document.getElementById('code-tip');
      if (!b?.matches(':popover-open')) return null;
      const g = k => b.querySelector('.tip-' + k)?.textContent ?? null;
      return {head: b.querySelector('b')?.textContent, state: g('state'), next: g('next'), touched: g('touched')};
    });
    t(`a code gives the one tip on hover: state, next step, age, at ${w} px`, !!tip && /^[A-Z]\d+/.test(tip.head) && !!tip.state && /^(next: .+|no next step recorded)$/.test(tip.next) && /^(touched .+|no time recorded)$/.test(tip.touched), JSON.stringify(tip));
    await p.mouse.move(0, 0);
    await p.waitForTimeout(350);
    t(`the tip closes when the pointer leaves, at ${w} px`, await p.evaluate(() => !document.getElementById('code-tip')?.matches(':popover-open')));
  }
  await p.setViewportSize({width: 390, height: 844});

  // the script has run (it keeps its folds): a fold opens and closes
  const fold = p.locator('details.done-fold').first();
  await fold.locator('summary').click();
  t('a fold opens', await fold.evaluate(d => d.open));
  await p.evaluate(() => { window.__same = 1; });
  await p.waitForTimeout(4500);
  t('no /stamp or /events fetched', live.length === 0, live.join(' '));
  t('the page was not reloaded', await p.evaluate(() => window.__same) === 1);
  t('nothing the script adds writes', await p.evaluate(sels => sels.filter(s => document.querySelector(s)), WRITES).then(a => a.length === 0));
  t('no horizontal overflow', await p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth));

  // the record's pictures: a verified piece's before and after, and the
  // picture of the option a decision chose, each loaded under the page's
  // signed key, and each opens the picture's pane (a dialog at this width)
  for (const key of ['pieces-settled', 'decisions']) {
    await p.locator('details.done-fold[id$="-' + key + '"]').evaluate(d => { d.open = true; });
  }
  const pair = p.locator('details[id$="-pieces-settled"] figure.mock-tile.is-pair');
  t('a verified piece shows its before and after', await pair.count() === 1 && await pair.locator('.side-name').allTextContents().then(a => a.join() === 'Before,After'));
  const chosen = p.locator('details[id$="-decisions"] figure.mock-tile');
  t('a decision shows the picture of the option it chose', await chosen.count() === 1 && (await chosen.locator('button.a-expand').getAttribute('data-src')).endsWith('/flat.svg'));
  const pictures = () => [...document.querySelectorAll('details[id$="-pieces-settled"] .mock-tile img, details[id$="-decisions"] .mock-tile img')].map(i => i.complete && i.naturalWidth > 0);
  // the thumbnails load lazily, so each is brought into view first
  for (const img of await p.locator('details[id$="-pieces-settled"] .mock-tile img, details[id$="-decisions"] .mock-tile img').all()) await img.scrollIntoViewIfNeeded();
  await p.waitForFunction(() => [...document.querySelectorAll('details[id$="-pieces-settled"] .mock-tile img, details[id$="-decisions"] .mock-tile img')].every(i => i.complete && i.naturalWidth > 0), null, {timeout: 5000}).catch(() => {});
  const loaded = await p.evaluate(pictures);
  t('the record\'s pictures load', loaded.length === 3 && loaded.every(Boolean), JSON.stringify(loaded));
  t('no horizontal overflow with the record open', await p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth));
  if (process.env.RECORD_SHOT) {
    await p.locator('details[id$="-decisions"]').scrollIntoViewIfNeeded();
    await p.screenshot({path: process.env.RECORD_SHOT.replace('.png', '-' + which + '.png')});
  }
  await chosen.locator('button.a-expand').click();
  const pane = p.locator('aside.mock-pane, dialog.mock-dialog').first();
  await pane.waitFor();
  t('the picture opens in the pane from the record', await pane.isVisible());
  await p.keyboard.press('Escape');

  // its links page: read-only, among the closed
  const why = p.locator('a.why-icon[href*="/closed/"]').first();
  await why.click();
  await p.waitForURL(/\/closed\/L\d+\/why\/[PX]\d+$/);
  t('the links page is the closed kind', await p.evaluate(() => document.body.dataset.page) === 'closed');
  t('the links page writes nothing', await p.evaluate(sels => sels.filter(s => document.querySelector(s)), WRITES).then(a => a.length === 0));
  t('the links page leads back to the closed ledger', await p.evaluate(() => [...document.querySelectorAll('a')].every(a => !/^\/l\//.test(a.getAttribute('href') || ''))));

  // a live ledger's page is still a live page
  const lid = new URL(url).pathname;
  await p.goto(base + '/');
  t('the index still lists live ledgers', (await p.locator('.tree li.node').count()) >= 1);
  t('the live address of a closed ledger is not found', (await p.goto(base + lid)).status() === 404);
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });

// index_risk.cjs -- the index's queue ordered and filtered by risk, in a real
// browser: run by test/browser_run.rb as `node index_risk.cjs PAGE_URL
// BROWSER` with the address of the ledger of test/support/risk_fixture.rb
// (O1 rated 8, the pieces P1 to P7 rated 3, 9, none, 5, 7, 2, 4); the index
// at / also lists the other ledgers of the run, so the checks read this
// ledger's rows only, by their links. Sends nothing. Prints one ok/FAIL
// line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [url, which] = process.argv.slice(2);

const HIGHEST = ['outline/P2', 'outline/O1', 'outline/P5', 'outline/P4', 'outline/P7', 'outline/P1', 'outline/P6', 'outline/P3'];

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1300, height: 1000}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  const lid = new URL(url).pathname.split('/').pop();
  const index = new URL('/', url).href;
  await p.goto(index);

  // this ledger's anchors, in the order of the queue as drawn: all of them or the shown ones
  const mine = (shown = true) => p.evaluate(([lid, shown]) => [...document.querySelectorAll('section.index-queue > ol.queue > li')]
    .filter(li => !shown || !li.hidden)
    .map(li => li.querySelector('a.answer').getAttribute('href'))
    .filter(h => h.startsWith('/l/' + lid + '#')).map(h => h.split('#')[1]), [lid, shown]);
  const status = () => p.evaluate(() => document.querySelector('section.index-queue > .view-status')?.textContent.trim() || '');
  const stored = () => p.evaluate(() => localStorage.getItem('waiting-view'));
  const same = (a, c) => JSON.stringify(a) === JSON.stringify(c);
  const choose = label => p.getByRole('radio', {name: label}).check();

  // the server's order, read off the page it sends
  const sent = await (await p.request.get(index)).text();
  const queue = sent.slice(sent.indexOf('<ol class="queue">'));
  const OLDEST = [...queue.matchAll(new RegExp('href="/l/' + lid + '#([^"]+)"', 'g'))].map(m => m[1]);
  t('the server writes the eight rows of the ledger', OLDEST.length === 8, OLDEST.join(' '));

  // the ledgers' table is above the queue
  const above = await p.evaluate(() => document.querySelector('section.ledgers').getBoundingClientRect().bottom
    <= document.querySelector('section.index-queue').getBoundingClientRect().top);
  t('the ledgers table is above the queue', above);

  // each row draws the ledger page's meter
  const meters = await p.evaluate(lid => {
    const li = [...document.querySelectorAll('ol.queue > li')].find(l => l.querySelector('a.answer').getAttribute('href') === '/l/' + lid + '#outline/P2');
    return {lit: li.querySelectorAll('.rating .meter > span.is-on').length, label: li.querySelector('.rating').getAttribute('aria-label')};
  }, lid);
  t('a row draws its risk as the meter', meters.lit === 9 && meters.label === 'risk 9 out of 10', JSON.stringify(meters));

  // the defaults
  t('the control is shown', await p.locator('.waiting-view').isVisible());
  t('the defaults are Oldest wait and All', await p.getByRole('radio', {name: 'Oldest wait'}).isChecked()
    && await p.getByRole('radio', {name: 'All', exact: true}).isChecked());
  t('by default the rows are in the server order', same(await mine(), OLDEST.map(id => id)), (await mine()).join(' '));
  t('by default nothing is said hidden', await status() === '', await status());

  // Highest risk reorders the queue, the unrated last
  await choose('Highest risk');
  const high = await mine();
  t('Highest risk orders the rows by rating, the unrated last', same(high, HIGHEST), high.join(' '));

  // Risk 7+ hides what is below and the unrated; the unrated are counted apart
  await choose('Risk 7+');
  t('Risk 7+ shows the rows rated 7 or more', same(await mine(), ['outline/P2', 'outline/O1', 'outline/P5']), (await mine()).join(' '));
  const said = await status();
  t('Risk 7+ says how many are hidden and how many of them are unrated',
    /^\d+ hidden by the risk filter \(\d+ unrated\) Show all$/.test(said), said);
  const hiddenMine = (await mine(false)).length - (await mine()).length;
  t('the rows hidden are this ledger\'s five and the others', hiddenMine === 5 && parseInt(said, 10) >= 5, said);
  await choose('Risk 4+');
  t('Risk 4+ shows the rows rated 4 or more', same(await mine(), ['outline/P2', 'outline/O1', 'outline/P5', 'outline/P4', 'outline/P7']), (await mine()).join(' '));

  // the choice is the ledger pages' own, kept and survives a reload
  t('the choice is kept in one key', await stored() === JSON.stringify({order: 'risk', show: '4'}), await stored());
  await p.reload();
  t('the choice survives a reload', await p.getByRole('radio', {name: 'Highest risk'}).isChecked()
    && same(await mine(), ['outline/P2', 'outline/O1', 'outline/P5', 'outline/P4', 'outline/P7']), (await mine()).join(' '));

  // Show all restores every row
  await p.getByRole('button', {name: 'Show all'}).click();
  t('Show all restores every row', same(await mine(), HIGHEST), (await mine()).join(' '));
  t('Show all clears the status', await status() === '', await status());
  await choose('Oldest wait');
  t('Oldest wait restores the server order', same(await mine(), OLDEST), (await mine()).join(' '));
  t('no script error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });

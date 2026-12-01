// recommend.cjs -- a question whose recommendation moved, in a real
// browser: run by test/browser_run.rb as `node recommend.cjs PAGE_URL BROWSER
// ADDRESS` against the ledger of test/support/recommend_fixture.rb (O1
// recommends A). Checks that the card shows no changed line, then moves the
// recommendation to B with bin/ledger and checks, at 1280 and at 390 px,
// that the card shows the changed line with the pick it replaced and the
// reason, the new pick marked recommended, and that the page does not scroll
// sideways. $RECOMMEND_SHOT_DIR names a directory for recommend-before.png
// and recommend-after.png, pictures of the card. Prints one ok/FAIL line per
// check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const { execFileSync } = require('child_process');
const path = require('path');
const [url, which, address] = process.argv.slice(2);

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  const shot = async name => {
    const dir = process.env.RECOMMEND_SHOT_DIR;
    if (dir && which === 'chrome') await p.locator('#q-O1').screenshot({path: path.join(dir, name)});
  };
  // the option codes whose recommended tag shows
  const picks = () => p.evaluate(() => [...document.querySelectorAll('#q-O1 .tag')]
    .filter(e => e.textContent.trim() === 'recommended')
    .map(e => (e.parentElement.querySelector('strong') || e.parentElement).textContent.trim().slice(0, 20)));

  await p.goto(url);
  t('an unchanged recommendation has no changed line', await p.locator('#q-O1 .rec-moved').count() === 0);
  await shot('recommend-before.png');

  execFileSync(path.join(__dirname, '../../bin/ledger'),
    ['ask', address, 'O1', '--recommend', 'B, diag still answers when the file is gone',
     '--reason', 'rxinfo went away with the old firmware'], {env: process.env, encoding: 'utf8'});

  for (const width of [1280, 390]) {
    await p.setViewportSize({width, height: 900});
    await p.goto(url);
    const line = p.locator('#q-O1 .rec-moved');
    t(`${width}: the card shows the changed line`, await line.count() === 1 && await line.isVisible());
    const text = (await line.textContent().catch(() => '')) || '';
    t(`${width}: it names the pick it replaced and the reason`,
      /changed/.test(text) && /from A/.test(text) && text.includes('rxinfo went away with the old firmware'), text);
    t(`${width}: the line stays inside the card`, await p.evaluate(() => {
      const li = document.getElementById('q-O1'), e = li.querySelector('.rec-moved');
      return e.scrollWidth <= e.clientWidth && e.getBoundingClientRect().right <= li.getBoundingClientRect().right + 1;
    }));
    t(`${width}: no sideways scroll`, await p.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth));
    if (width === 1280) {
      const now = await picks();
      t('the new pick is the one marked recommended', now.length === 1 && now[0].startsWith('B'), JSON.stringify(now));
      await shot('recommend-after.png');
    }
  }
  t('no page error', errors.length === 0, errors.join(' | '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

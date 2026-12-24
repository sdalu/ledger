// head.cjs -- the ledger's last write in the head of its page, in a real
// browser: run by test/browser_run.rb as `node head.cjs PAGE_URL BROWSER`
// against the ledger of test/support/head_fixture.rb (written three hours
// ago, its session working 25 minutes past that write). Checks, at 1280 and
// at 390 px, that the receipt line of the head says `Last written HH:MM`
// then `stale since HH:MM`, the stale part set apart from the muted rest,
// all of it inside the viewport, and that the page does not scroll sideways.
// HEAD_SHOT=FILE: a picture of the head (FILE-390.png at 390 px). Prints one
// ok/FAIL line per check; exit 1 on any FAIL.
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

  const WHEN = '(?:\\d{4}-\\d\\d-\\d\\d )?\\d\\d:\\d\\d';
  const line = new RegExp('^Last written ' + WHEN + ' · stale since ' + WHEN + '$');
  const receipt = () => p.evaluate(() => {
    const r = document.querySelector('.ledger-head .receipt');
    const s = r && r.querySelector('.stale');
    const box = r && r.getBoundingClientRect();
    const sbox = s && s.getBoundingClientRect();
    const text = e => e && e.textContent.replace(/\s+/g, ' ').trim();
    return {text: text(r), stale: text(s), right: box && box.right, srRight: sbox && sbox.right,
      weight: s && getComputedStyle(s).fontWeight, rest: r && getComputedStyle(r).fontWeight,
      inner: innerWidth};
  });

  for (const [w, h] of [[1280, 900], [390, 844]]) {
    await p.setViewportSize({width: w, height: h});
    const where = ' at ' + w + ' px';
    const r = await receipt();
    t('the head says when it was last written, then since when it is stale' + where,
      !!r.text && line.test(r.text), JSON.stringify(r));
    t('the stale part is set apart in weight' + where,
      Number(r.weight) > Number(r.rest), JSON.stringify(r));
    t('the line stays inside the viewport' + where,
      r.right <= r.inner && r.srRight <= r.inner, JSON.stringify(r));
    t('the page does not scroll sideways' + where,
      await p.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth));
    if (process.env.HEAD_SHOT) {
      const file = process.env.HEAD_SHOT.replace(/\.png$/, w === 1280 ? '.png' : '-' + w + '.png');
      await p.locator('.ledger-head').screenshot({path: file});
    }
  }
  t('no script error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

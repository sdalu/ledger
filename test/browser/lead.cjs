// lead.cjs -- what opens a piece's card, in a real browser: run by
// test/browser_run.rb as `node lead.cjs PAGE_URL BROWSER` against the ledger
// of test/support/lead_fixture.rb (P1 awaits a word, serves D2 and D3 and was
// chosen in the answered O1, P2 is a card in flight serving D2 with a long
// text, P3 is verified, P4 has none of it). Checks, at 1280 and at 390 px,
// that the Context comes first, then the Serves line with one line per
// criterion, then the fold named Technical scope, and that the page does not
// scroll sideways. Prints one ok/FAIL line per check; exit 1 on any FAIL.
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

  // LEAD_SHOT=FILE: a picture of P1's card, for a review of the look
  if (process.env.LEAD_SHOT) {
    await p.locator('#p-P1').screenshot({path: process.env.LEAD_SHOT});
    await p.setViewportSize({width: 390, height: 844});
    await p.locator('#p-P1').screenshot({path: process.env.LEAD_SHOT.replace(/\.png$/, '-390.png')});
    await p.setViewportSize({width: 1280, height: 900});
  }

  const open = id =>p.evaluate(id => {
    for (let e = document.getElementById(id); e; e = e.parentElement) if (e.tagName === 'DETAILS') e.open = true;
  }, id);
  // the order of the parts under the head of the card with ID, and the
  // lines of its Serves, and the label of its fold
  const parts = id => p.evaluate(id => {
    const card = document.getElementById(id);
    const at = sel => { const e = card.querySelector(sel); return e ? e.getBoundingClientRect().top : null; };
    return {context: at('.context'), serves: at('.serves'), fold: at('details.covers'),
      lines: [...card.querySelectorAll('.serves .serve')].map(li => li.textContent.trim()),
      summary: card.querySelector('details.covers > summary')?.textContent.trim(),
      chips: [...card.querySelectorAll('.serves a.id-link')].map(a => a.getAttribute('href'))};
  }, id);
  const ordered = r => r.context !== null && r.context < r.serves && r.serves < r.fold;

  for (const [w, h] of [[1280, 900], [390, 844]]) {
    await p.setViewportSize({width: w, height: h});
    const where = ' at ' + w + ' px';
    for (const id of ['p-P1', 'piece-P2']) {
      await open(id);
      const r = await parts(id);
      t(id + ': Context, then Serves, then the fold' + where, ordered(r), JSON.stringify(r));
      t(id + ': the fold is named Technical scope' + where, r.summary === 'Technical scope', r.summary);
    }
    const r1 = await parts('p-P1');
    t('P1 serves D2 and D3, one line each, and says where it was chosen' + where,
      r1.lines.length === 3 && /^D2 /.test(r1.lines[0]) && /^D3 /.test(r1.lines[1])
      && /^chosen in O1: Lead choice$/.test(r1.lines[2]) && r1.chips[0] === '#crit-D2', JSON.stringify(r1.lines));
    t('the Context paragraph is shown in full' + where,
      await p.evaluate(() => { const e = document.querySelector('#p-P1 .context'); return e.scrollWidth <= e.clientWidth && e.offsetHeight > 0; }));
    const lines = await p.evaluate(() => [...document.querySelectorAll('#piece-P2 .serves .serve')].map(li =>
      li.scrollWidth <= li.clientWidth && li.getBoundingClientRect().right <= innerWidth));
    t('a long criterion wraps inside the card' + where, lines.length === 1 && lines.every(Boolean), JSON.stringify(lines));
    t('the page does not scroll sideways' + where,
      await p.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth));
  }
  await p.setViewportSize({width: 1280, height: 900});
  const done = await p.evaluate(() => { const c = document.getElementById('piece-P3'); return c && c.textContent.includes('Context:') && c.textContent.includes('Serves'); });
  t('a piece on record opens the same way', !!done);
  const plain = await p.evaluate(() => { const c = document.getElementById('piece-P4'); return c && !c.querySelector('.context, .serves'); });
  t('a piece with none of it shows none', !!plain);
  t('no page error', errors.length === 0, errors.join(' | '));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.log('FAIL ' + which + ': ' + e.message); process.exit(1); });

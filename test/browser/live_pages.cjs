// live_pages.cjs -- the index and the links pages drawn in place when a
// change is made elsewhere, in a real browser: run by test/browser_run.rb as
// `node live_pages.cjs PAGE_URL BROWSER ADDRESS` against the ledger of
// test/support/ported_fixture.rb (P1 is the piece whose links page is
// opened), which the checks change with bin/ledger's words. Each case sets
// a marker on window before the change and finds it after: the page was
// never left; the focus stays on its element and the page does not scroll.
// At 1280 and 390 px. Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const crypto = require('crypto');
const {execFileSync} = require('child_process');
const [url, which, address] = process.argv.slice(2);
const base = new URL(url).origin;

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': live pages: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  // a change made as anyone else makes it: bin/ledger's words against the journal in LEDGER_JOURNAL
  const runAt = (at, word, ...args) => execFileSync(path.join(__dirname, '../../bin/ledger'), [word, at, ...args], {env: process.env, stdio: ['ignore', 'ignore', 'inherit']});
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const errors = [];
  let renamed = 0, made = 0;

  const pass = async width => {
    const w = ' at ' + width + ' px';
    const p = await b.newPage({viewport: {width, height: width > 600 ? 700 : 800}});
    p.on('pageerror', e => errors.push(String(e)));
    const until = (fn, arg) => p.waitForFunction(fn, arg, {timeout: 10000}).then(() => true, () => false);
    const marked = () => p.evaluate(() => window.__mark === 1);
    const open = async to => {
      await p.goto(to);
      // the stream open, so that a change is pushed at once
      await p.waitForTimeout(1500);
      await p.evaluate(() => { window.__mark = 1; });
    };
    // the focus on a link at the top, the window not scrolled
    const hold = sel => p.evaluate(sel => { window.scrollTo(0, 0); const f = document.querySelector(sel); f.focus({preventScroll: true}); window.__focus = f; return f.getAttribute('href'); }, sel);
    const kept = () => p.evaluate(() => document.activeElement === window.__focus && window.scrollY === 0);

    // a new ledger on the index is drawn in place as a row
    const second = path.join(path.dirname(path.dirname(address)) + '-live-' + (++made), '.claude', 'LEDGER.md');
    const lid2 = crypto.createHash('sha1').update(second).digest('hex').slice(0, 10);
    await open(base + '/');
    const rowsWas = await p.evaluate(() => document.querySelectorAll('a.nm-link').length);
    await hold('a.nm-link');
    runAt(second, 'new', '--goal', 'a live ledger', '--title', 'Live ' + made, '--short', 'a live ledger', '--date', '2026-12-27');
    let ok = await until(lid => !!document.querySelector('a.nm-link[href="/l/' + lid + '"]'), lid2);
    t('a new ledger on the index is drawn in place as a row, no navigation' + w, ok && await marked() && await p.evaluate(n => document.querySelectorAll('a.nm-link').length > n, rowsWas));
    t('the focus stays on its link and the page does not scroll' + w, await kept());
    runAt(second, 'close', '--abandon');
    ok = await until(lid => !document.querySelector('a.nm-link[href="/l/' + lid + '"]'), lid2);
    t('a ledger closed leaves the index in place, no navigation' + w, ok && await marked());

    // a ledger page follows its own ledger's views through its model: another
    // ledger's change costs it one request, the index's model for the rail
    // (the stamp's polls and the stream aside); its own, one request of its
    // model and the same one for the rail, besides the pane's fragment when
    // the change touched the item shown: never the page
    await open(url);
    const pagePath = new URL(url).pathname;
    let asked = 0, modelAsked = 0, pageAsked = 0, railAsked = 0, paneAsked = 0;
    p.on('request', r => {
      const at = new URL(r.url()).pathname;
      if (r.method() !== 'GET' || /\/(stamp|events)$/.test(at)) return;
      asked++;
      if (at === pagePath + '/model') modelAsked++;
      if (at === '/model') railAsked++;
      if (at.includes('/pane/')) paneAsked++;
      if (at === pagePath) pageAsked++;
    });
    runAt(path.join(path.dirname(path.dirname(address)) + '-live-' + (++made), '.claude', 'LEDGER.md'),
        'new', '--goal', 'another ledger', '--title', 'Other ' + made, '--short', 'another', '--date', '2026-12-27');
    await p.waitForTimeout(3500);
    t('a change to another ledger costs a ledger page one request, the rail\'s model' + w, asked === 1 && railAsked === 1 && modelAsked === 0, asked + ' requests, ' + railAsked + ' of /model');
    asked = railAsked = paneAsked = 0;
    runAt(address, 'piece', 'P1', '--title', 'write the lexer, renamed ' + (++renamed));
    for (let waited = 0; modelAsked === 0 && waited < 10000; waited += 250) await p.waitForTimeout(250);
    await p.waitForTimeout(1500);
    t('a change to its own ledger fetches its model, once' + w, modelAsked === 1, modelAsked + ' requests');
    t('and costs two requests besides the pane\'s fragment, one of them the rail\'s, never the page' + w, asked - paneAsked <= 2 && railAsked === 1 && pageAsked === 0, asked + ' requests, ' + paneAsked + ' of the pane, ' + railAsked + ' of /model, ' + pageAsked + ' of the page');

    // the links page: its parts drawn in place
    await open(url + '/why/P1');
    t('the links page is a page of parts' + w, await p.evaluate(() => document.body.dataset.page === 'links'));
    await hold('main a[href]');
    runAt(address, 'piece', 'P1', '--title', 'write the lexer, renamed ' + (++renamed));
    ok = await until(() => /renamed/.test(document.querySelector('.links-head')?.textContent || ''));
    t('the links page changing is drawn in place, no navigation' + w, ok && await marked());
    t('the focus stays on its link and the page does not scroll' + w + ' (links)', await kept());
    await p.close();
  };

  await pass(390);
  await pass(1280);
  t('no page error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.log('FAIL ' + which + ': live pages: ' + e.message); process.exit(1); });

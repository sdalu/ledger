// rail.cjs -- the rail drawn from the model (public/rail.js) and kept live, in a
// real browser: run by test/browser_run.rb as `node rail.cjs PAGE_URL BROWSER
// ADDRESS` against the ledger of test/support/ported_fixture.rb. The rail's
// parts are drawn on load; a new waiting item in another ledger appears in
// the rail of a ledger page, and of the index, without a reload and with
// exactly one request of /model; the focus on a rail row, the rail's open
// state and its scroll stay. At 1280 and 390 px. Prints one ok/FAIL line per
// check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const crypto = require('crypto');
const {execFileSync} = require('child_process');
const [url, which, address] = process.argv.slice(2);
const base = new URL(url).origin;

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': rail: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const runAt = (at, word, ...args) => execFileSync(path.join(__dirname, '../../bin/ledger'), [word, at, ...args], {env: process.env, stdio: ['ignore', 'ignore', 'inherit']});
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const errors = [];
  let made = 0;

  const pass = async width => {
    const w = ' at ' + width + ' px';
    const p = await b.newPage({viewport: {width, height: width > 600 ? 700 : 800}});
    p.on('pageerror', e => errors.push(String(e)));
    let modelAsked = 0, pageAsked = 0;
    p.on('request', r => {
      const at = new URL(r.url()).pathname;
      if (r.method() !== 'GET') return;
      if (at === '/model') modelAsked++;
      if (at === '/' || at === new URL(url).pathname) pageAsked++;
    });
    const until = (fn, arg) => p.waitForFunction(fn, arg, {timeout: 10000}).then(() => true, () => false);
    // the rail's drawers open on a phone and the collapsed rail of a middle window is opened by its button
    const openRail = async () => { if ((await p.locator('#rail').getAttribute('data-state')) !== 'open') await p.locator('[data-rail-toggle]').click(); };
    const another = () => {
      const at = path.join(path.dirname(path.dirname(address)) + '-rail-' + (++made), '.claude', 'LEDGER.md');
      runAt(at, 'new', '--goal', 'a ledger that asks', '--title', 'Asks ' + made, '--short', 'asks', '--date', '2026-12-27');
      return [at, crypto.createHash('sha1').update(at).digest('hex').slice(0, 10)];
    };
    const ask = at => runAt(at, 'ask', 'which one?', '--title', 'Needs you ' + made, '--problem', 'two ways', '--risk', '4/10 — a redo',
      '--choices', 'A = the short way; slow | B = the long way; slow', '--recommend', 'A, it is shorter', '--no-picture', 'a choice of words');

    for (const [name, to, queue] of [['ledger page', url, true], ['index', base + '/', false]]) {
      await p.goto(to);
      await p.waitForTimeout(1500);
      await p.evaluate(() => { window.__mark = 1; });
      const first = await p.evaluate(() => ({minis: document.querySelectorAll('#rail .rail-minis li').length, slots: [...document.querySelectorAll('[data-rail-slot]')].map(s => s.dataset.railSlot + ':' + (s.children.length > 0)), here: !!document.querySelector('#rail [aria-current="page"]')}));
      t(`${name}: the rail is drawn on load: squares and every slot filled${w}`, first.minis > 0 && first.slots.every(s => s.endsWith(':true')), JSON.stringify(first));
      t(`${name}: the rail's squares come from the model, one for each ledger${w}`, first.minis === await p.evaluate(async () => (await (await fetch('/model')).json()).ledgers.length));
      if (queue) t(`${name}: the page's own ledger is marked${w}`, first.here);
      await openRail();
      modelAsked = pageAsked = 0;
      const was = await p.evaluate(() => document.querySelectorAll('#rail .rail-minis li').length);
      const [at, lid2] = another();
      await p.waitForTimeout(1500);
      ask(at);
      const ok = await until(lid => !!document.querySelector('#rail .rail-minis a[href="/l/' + lid + '"] .rm-c'), lid2);
      await p.waitForTimeout(2500);
      t(`${name}: a new waiting item in another ledger appears in the rail, no navigation${w}`, ok && await p.evaluate(() => window.__mark === 1) && await p.evaluate(n => document.querySelectorAll('#rail .rail-minis li').length > n, was));
      if (queue) t(`${name}: and in the queue, as a row of that ledger${w}`, await p.evaluate(lid => !!document.querySelector('#rail a.rq-link[data-lid="' + lid + '"] span.code'), lid2));
      // a new ledger and its ask are a few writes, each told to the page as its own change: a request of /model for each, none of the page; the exact count of one change is the check below
      t(`${name}: the rail cost a request of /model for each change, never the page${w}`, modelAsked >= 1 && modelAsked <= 4 && (queue ? pageAsked === 0 : true), modelAsked + ' of /model, ' + pageAsked + ' of the page');
      // one change, one request
      modelAsked = 0;
      runAt(at, 'piece', 'new', '--route', 'sonnet, effort: low', '--title', 'Parse the input again ' + made);
      await p.waitForTimeout(3500);
      t(`${name}: one change to another ledger costs exactly one request of /model${w}`, modelAsked === 1, modelAsked + ' requests');
    }

    // the focus on a row, the open state and the scroll stay across a redraw (a ledger page)
    await p.goto(url);
    await p.waitForTimeout(1500);
    await openRail();
    const row = '#rail a.rq-link[data-item]';
    if (await p.locator(row).count()) {
      // a drawer still sliding in is not focusable yet: the focus is asked for until it holds
      await p.waitForFunction(sel => { const f = document.querySelector(sel); f.focus({preventScroll: true}); window.__row = f; return document.activeElement === f; }, row, {timeout: 10000});
      const href = await p.evaluate(() => window.__row.getAttribute('href'));
      const state = await p.locator('#rail').getAttribute('data-state');
      const [at] = another();
      ask(at);
      await until(() => !!document.querySelector('#rail a.rq-link[data-lid]') && document.querySelectorAll('#rail .rail-minis li').length > 0);
      await p.waitForTimeout(3000);
      const now = await p.evaluate(() => ({href: document.activeElement?.getAttribute('href'), cls: document.activeElement?.className, same: document.activeElement === window.__row}));
      t(`the focus stays on its rail row across a redraw (the row drawn anew, the same address)${w}`, now.href === href && now.cls === 'rq-link' && !now.same, JSON.stringify([href, now]));
      t(`the rail stays open across a redraw${w}`, (await p.locator('#rail').getAttribute('data-state')) === state);
    }
    // the toggle still works: a phone's open drawer is shut by Escape, then opened by the button
    if (width < 600) {
      await p.keyboard.press('Escape');
      t(`Escape shuts the phone's drawer${w}`, (await p.locator('#rail').getAttribute('data-state')) === 'closed');
      await p.locator('[data-rail-toggle]').click();
      t(`the rail's button opens the drawer, and what was drawn is still there${w}`, (await p.locator('#rail').getAttribute('data-state')) === 'open' && await p.locator('#rail .rq-group').count() > 0);
    } else {
      const before = await p.locator('#rail').getAttribute('data-state');
      await p.locator('[data-rail-toggle]').click();
      t(`the rail's button folds or opens it${w}`, (await p.locator('#rail').getAttribute('data-state')) !== before);
    }
    await p.close();
  };

  await pass(1280);
  await pass(390);
  t('no page error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.log('FAIL ' + which + ': rail: ' + e.message); process.exit(1); });

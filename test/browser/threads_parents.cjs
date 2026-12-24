// threads_parents.cjs -- the threads page with parents in a real browser: run by
// test/browser_run.rb as `node threads_parents.cjs PAGE_URL BROWSER ADDRESS`
// against the ledger of test/support/threads_parents_fixture.rb (the threads
// fixture plus a piece under the second goal, a piece under it, a piece under
// that, a noticed line and a piece moved under the first of them). Checks, at
// 1280 and at 390 px: the Map draws the real depth (a column for each level
// below the goal, the edge of each level drawn heavier on the path to the
// selection) and still folds the items that have no parent by kind under their
// goal, and only those; the Outline nests each child inside its parent; Focus
// shows the next step and the return point of a thread and its path; the card
// shows both and the page notes that a return point was shown (and only when
// it has one); a parent given elsewhere is drawn after a reload; no sideways
// scroll. At 1280 px it saves the Map as $SHOTS/map-after.png (tmp/ by
// default). Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const { execFileSync } = require('child_process');
const [url, which, address] = process.argv.slice(2);
const page = url + '/threads';
const shots = process.env.SHOTS || path.join(__dirname, '../../tmp');

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': threads parents: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const ledger = (...args) => execFileSync(path.join(__dirname, '../../bin/ledger'), args, {env: process.env, stdio: ['ignore', 'pipe', 'inherit']}).toString();
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [], posted = [];
  p.on('pageerror', e => errors.push(String(e)));
  await p.exposeFunction('__posted', body => posted.push(new URLSearchParams(body)));
  await p.addInitScript(() => { const f = window.fetch; window.fetch = (u, o) => { if (String(u).endsWith('/threads/seen') && o && o.body) window.__posted(String(o.body)); return f(u, o); }; });

  const settle = () => p.waitForTimeout(250);
  const open = async (view, id) => { await p.goto(`${page}#${view}/${id}`); await p.reload(); await settle(); };
  const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
  // the left edge of a map box by the code in it
  const mapX = id => p.evaluate(i => { const r = document.querySelector(`.thr-map .thr-scode[data-id="${i}"] rect`); return r ? Number(r.getAttribute('x')) : null; }, id);
  const groups = () => p.evaluate(() => [...document.querySelectorAll('.thr-map .is-group')].map(g => g.querySelector('.hd').textContent + '@' + g.querySelector('[data-fold]')?.dataset.fold));
  const pathEdges = () => p.evaluate(() => document.querySelectorAll('.thr-map .thr-edge.is-path').length);
  // how many lists an outline row sits inside
  const depth = id => p.evaluate(i => { let n = 0; for (let e = document.querySelector(`.thr-tree .thr-code[data-id="${i}"]`); e; e = e.parentElement) if (e.tagName === 'UL') n++; return n; }, id);

  for (const [w, h] of [[1280, 900], [390, 844]]) {
    const where = 'at ' + w + ' px';
    await p.setViewportSize({width: w, height: h});

    // Outline: each child inside its parent, three levels below the goal
    await open('outline', 'P15');
    const [g2, p13, p14, p15] = [await depth('G2'), await depth('P13'), await depth('P14'), await depth('P15')];
    t(`the Outline nests a child inside its parent, three levels below the goal ${where}`, p13 === g2 + 1 && p14 === g2 + 2 && p15 === g2 + 3, [g2, p13, p14, p15].join());
    t(`the Outline lists the unparented items directly under their goal ${where}`, await depth('P1') === await depth('G1') + 1, await depth('P1') + ' ' + await depth('G1'));
    t(`the Outline holds the moved piece under its last parent ${where}`, await depth('P9') === p13 + 1);
    t(`no sideways scroll in the Outline ${where}`, await noScroll());

    // Map: a column a level, the path heavier, the unparented grouped by kind
    await open('map', 'P15');
    const xs = [await mapX('G2'), await mapX('P13'), await mapX('P14'), await mapX('P15')];
    t(`the Map draws a column for each level below the goal ${where}`, xs.every((x, i) => x !== null && (i === 0 || x > xs[i - 1])), xs.join());
    t(`the Map draws the path to the selection heavier, one edge a level ${where}`, await pathEdges() === 3, String(await pathEdges()));
    await open('map', 'P1');
    const grouped = await groups();
    t(`the Map folds only the unparented items by kind, under their goal ${where}`, grouped.every(g => g.endsWith('@G1/piece') || g.endsWith('@G1/question') || g.endsWith('@G1/noticed')) && grouped.length === 3, grouped.join());
    t(`the fold counts leave out what has a parent ${where}`, grouped.some(g => g.startsWith('11 pieces')) && grouped.some(g => g.startsWith('2 noticed')), grouped.join());
    t(`no sideways scroll beside the Map's own box ${where}`, await noScroll());
    if (w === 1280) await p.locator('.thr-mapbox').screenshot({path: path.join(shots, 'map-after.png')});

    // Focus: the path and the thread's next step and return point
    await open('focus', 'P14');
    const focus = await p.evaluate(() => ({crumbs: [...document.querySelectorAll('.thr-crumbs .thr-code')].map(e => e.dataset.id), big: document.querySelector('.thr-big')?.innerText || '', inside: [...document.querySelectorAll('.thr-focus .thr-mini .thr-code')].map(e => e.dataset.id)}));
    t(`Focus shows the path through the parents ${where}`, focus.crumbs.join() === 'G2,P13,P14', focus.crumbs.join());
    t(`Focus shows the next step and the return point ${where}`, /next: run the browsers/.test(focus.big) && /come back to: P13, once the rules are in/.test(focus.big), focus.big);
    t(`Focus lists what is inside the thread ${where}`, focus.inside.includes('P15'), focus.inside.join());
    t(`no sideways scroll in Focus ${where}`, await noScroll());

    // the card: next step and return point, and the note that one was shown
    await open('outline', 'P13');
    const before = posted.length;
    await p.locator('.thr-view:not([hidden]) .thr-code[data-id="P13"]').first().click();
    await settle();
    const card = await p.locator('#thr-card').innerText();
    t(`the card shows the next step and the return point ${where}`, /write the rules/.test(card) && /RETURN POINT/i.test(card) && /back at the tidy goal/.test(card), card);
    const notes = posted.slice(before).map(q => q.get('event') + ':' + q.get('ref'));
    t(`the page notes the return point shown ${where}`, notes.includes('return-point-shown:P13') && notes.includes('card-opened:P13'), notes.join());
    await p.keyboard.press('Escape');
    await settle();
    const mark = posted.length;
    await p.locator('.thr-view:not([hidden]) .thr-code[data-id="P15"]').first().click();
    await settle();
    t(`a card with no return point notes none, and says so ${where}`, !posted.slice(mark).some(q => q.get('event') === 'return-point-shown') && /none recorded/.test(await p.locator('#thr-card').innerText()));
    await p.keyboard.press('Escape');
    await settle();
  }

  // a parent given elsewhere is drawn after a reload; opening a child is an event
  ledger('piece', address, 'P15', '--parent', 'P13');
  await p.setViewportSize({width: 1280, height: 900});
  await open('map', 'P15');
  t('a re-parent made elsewhere is drawn: the piece moves up a level', await mapX('P15') === await mapX('P14') && await pathEdges() === 2, `${await mapX('P15')} ${await mapX('P14')} ${await pathEdges()}`);
  ledger('piece', address, 'new', '--route', 'sonnet, effort: low', '--title', 'a piece opened live', '--parent', 'P15', '--next', 'say what it is');
  const report = JSON.parse(ledger('threads-report', address, '--json')).mechanisms;
  const fired = (mechanism, event) => (report.find(m => m.mechanism === mechanism)?.events || {})[event] || 0;
  t('the page and the commands left their events: opened, re-parented, return point shown', fired('threads', 'opened') >= 1 && fired('threads', 're-parented') >= 1 && fired('return-points', 'shown') >= 1, JSON.stringify(report.filter(m => /threads|return/.test(m.mechanism)).map(m => [m.mechanism, m.events])));
  // for the record, when $SHOTS is set: the Map of the same ledger as it was drawn before parents, every item a child of the first goal
  if (process.env.SHOTS) {
    await p.addInitScript(() => {
      const parse = JSON.parse;
      JSON.parse = function (...args) {
        const d = parse.apply(this, args);
        if (d && Array.isArray(d.nodes) && d.nodes.length && 'parented' in d.nodes[0]) {
          const first = d.nodes.find(n => !n.parent && n.kind === 'goal').id;
          for (const n of d.nodes) if (n.kind !== 'goal') { n.parent = first; n.parented = false; n.children = n.kind === 'ask' ? n.children : []; }
          const flat = d.nodes.filter(n => n.kind !== 'goal');
          d.nodes.find(n => n.id === first).children = flat.map(n => n.id);
          for (const n of d.nodes) if (n.kind === 'goal' && n.id !== first) n.children = [];
        }
        return d;
      };
    });
    await open('map', 'P15');
    await p.locator('.thr-mapbox').screenshot({path: path.join(shots, 'map-before.png')});
  }
  t('no script error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

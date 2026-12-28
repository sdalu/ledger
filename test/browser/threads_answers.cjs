// threads_answers.cjs -- the Answers view of the threads page in a real
// browser: run by test/browser_run.rb as `node threads_answers.cjs PAGE_URL
// BROWSER ADDRESS` against the ledger of test/support/threads_answers_fixture.rb
// (the threads fixture and seven asks, three of them unread answers). Checks,
// at 1280 and at 390 px: key 5 and the tab show the view, the tab counts the
// unread answers, the asks are grouped by the thread they sit under (those
// with unread answers first), each once, with one Mark read per unread answer
// outside the one open in the pane and a "Mark all N read", a replaced ask or
// one not answered says so, opening an answer marks nothing, the asks hang under their item in the Outline, the Map and the
// Board with their unread badges and are listed on a thread's Focus card, no
// sideways scroll, and every chip, badge and text at 4.5:1 in both schemes.
// At 1280 px: "Mark read" posts a read entry on the ask (and nothing else),
// the button says it was sent and keeps the focus, the ask stays unread until
// a session files the entry, and once it does the page draws it read in
// place, the focus kept. $THREADS_SHOTS, when set, is where a picture of the
// view is saved. Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const { execFileSync } = require('child_process');
const [url, which, address] = process.argv.slice(2);
const page = url;

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': answers: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const ledger = (...args) => execFileSync(path.join(__dirname, '../../bin/ledger'), args, {env: process.env, stdio: ['ignore', 'pipe', 'inherit']}).toString();
  const asks = () => JSON.parse(ledger('show', address, '--json')).asks;
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [], posts = [];
  p.on('pageerror', e => errors.push(String(e)));
  // the bodies the page posts to /say, read from its own fetch (Firefox gives no body for a request event)
  await p.exposeFunction('__posted', body => posts.push(body));
  await p.addInitScript(() => { const f = window.fetch; window.fetch = (u, o) => { if (String(u).endsWith('/say') && o && o.body) window.__posted(String(o.body)); return f(u, o); }; });

  const settle = () => p.waitForTimeout(250);
  const hash = () => p.evaluate(() => decodeURIComponent(location.hash));
  const visible = () => p.evaluate(() => [...document.querySelectorAll('.thr-view')].filter(s => !s.hidden).map(s => s.dataset.view));
  const text = sel => p.locator(sel).first().evaluate(e => e.textContent.replace(/\s+/g, ' ').trim());
  const ids = () => p.evaluate(() => [...document.querySelectorAll('.thr-view[data-view="answers"] .thr-acard .thr-atitle a')].map(e => e.dataset.id));
  const unreadTab = () => text('[data-unread-count]');
  const reader = () => p.locator('.thr-view[data-view="answers"] .thr-reader').first();
  const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
  const active = () => p.evaluate(() => { const a = document.activeElement; return a ? (a.getAttribute('class') || a.tagName) + '|' + (a.dataset.id || '') : ''; });
  const pending = () => ledger('inbox', address);

  const contrast = () => p.evaluate(() => {
    const ctx = document.createElement('canvas').getContext('2d', {willReadFrequently: true});
    const rgba = css => { ctx.clearRect(0, 0, 1, 1); ctx.fillStyle = '#000'; ctx.fillStyle = css; ctx.fillRect(0, 0, 1, 1); const d = ctx.getImageData(0, 0, 1, 1).data; return [d[0], d[1], d[2], d[3] / 255]; };
    const over = (top, under) => top.slice(0, 3).map((v, i) => v * top[3] + under[i] * (1 - top[3])).concat([1]);
    const ground = el => {
      const layers = [];
      for (let e = el; e; e = e.parentElement) { layers.push(rgba(getComputedStyle(e).backgroundColor)); if (layers[layers.length - 1][3] === 1) break; }
      return layers.reduceRight((under, l) => over(l, under), [255, 255, 255, 1]);
    };
    const lum = c => { const f = v => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; }; return 0.2126 * f(c[0]) + 0.7152 * f(c[1]) + 0.0722 * f(c[2]); };
    const ratio = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((m, n) => n - m); return (x + 0.05) / (y + 0.05); };
    const sels = ['.thr-chip', '.thr-badge', '.thr-unread', '.thr-tabs a', '.thr-nx', '.thr-order', '.thr-asum', '.thr-atitle a', '.thr-yours q', '.thr-clamp',
      '.thr-full', '.thr-agroup h3 a', '.thr-acard .thr-mark', '.thr-expand', '.thr-error', '.thr-owes'];
    const worst = {};
    let checked = 0;
    for (const sel of sels) for (const el of document.querySelectorAll(sel)) {
      if (!el.getClientRects().length || !el.textContent.trim()) continue;
      const under = ground(el);
      const r = ratio(over(rgba(getComputedStyle(el).color), under), under);
      checked++;
      if (!worst[sel] || r < worst[sel]) worst[sel] = r;
    }
    // the map's disc: its number in the surface colour on the ink disc
    for (const g of document.querySelectorAll('.thr-ubadge')) {
      if (!g.getClientRects().length) continue;
      const r = ratio(rgba(getComputedStyle(g.querySelector('text')).fill), rgba(getComputedStyle(g.querySelector('circle')).fill));
      checked++;
      if (!worst['.thr-ubadge'] || r < worst['.thr-ubadge']) worst['.thr-ubadge'] = r;
    }
    return {checked, low: Object.entries(worst).filter(([, r]) => r < 4.5).map(([s, r]) => s + ' ' + r.toFixed(2)), min: Math.min(...Object.values(worst))};
  });
  const contrastBoth = async where => {
    for (const scheme of ['light', 'dark']) {
      await p.emulateMedia({colorScheme: scheme});
      await settle();
      const r = await contrast();
      t(`every chip, badge and text of the view is at 4.5:1, ${scheme}, ${where} (${r.checked} checked, lowest ${r.min.toFixed(2)})`, r.checked > 20 && r.low.length === 0, r.low.join('; '));
    }
    await p.emulateMedia({colorScheme: 'light'});
  };

  const TITLES = {U1: 'How do the tabs work?', U2: 'Which key goes back?', U3: 'Is the map readable?', U4: 'Which tab opens first?',
    U5: 'Show the old layout', U6: 'Keep the page offline?', U7: 'The old layout, shorter'};
  const ORDER = ['U2', 'U3', 'U5', 'U6', 'U1', 'U4', 'U7'];

  for (const [w, h] of [[1280, 900], [390, 844]]) {
    const where = 'at ' + w + ' px';
    await p.setViewportSize({width: w, height: h});
    await p.goto(page);
    await settle();

    await p.keyboard.press('5');
    await settle();
    const tab = await p.evaluate(() => document.querySelector('.thr-tabs a[aria-current="page"]')?.dataset.view);
    t(`key 5 shows the answers alone ${where}`, (await visible()).join() === 'answers' && tab === 'answers' && (await hash()).startsWith('#answers/'), await hash());
    t(`the tab counts the unread answers ${where}`, await unreadTab() === '3 unread', await unreadTab());
    const cards = await ids();
    t(`every ask is drawn once ${where}`, [...cards].sort().join() === ['U1', 'U2', 'U3', 'U4', 'U5', 'U6', 'U7'].join(), cards.join());
    const groups = await p.evaluate(() => [...document.querySelectorAll('.thr-view[data-view="answers"] .thr-agroup')].map(g => ({head: g.querySelector('h3').textContent.replace(/\s+/g, ' ').trim(), unread: g.querySelectorAll('.thr-acard.is-unread').length})));
    t(`the asks are grouped by the thread they sit under, those with unread answers first ${where}`, groups.length >= 3 && groups.every(g => /^Under /.test(g.head)) && groups[0].unread > 0 && groups.every((g, i) => i === 0 || g.unread <= groups[i - 1].unread), JSON.stringify(groups));
    t(`there is no reader column repeating the pane ${where}`, await p.locator('.thr-view[data-view="answers"] .thr-reader').count() === 0);
    const unreadCards = await p.locator('.thr-view[data-view="answers"] .thr-acard.is-unread').count();
    const buttons = await p.locator('.thr-view[data-view="answers"] .thr-acard .thr-mark').count();
    const open = await p.locator('.thr-view[data-view="answers"] .thr-acard.is-sel.is-unread').count();
    t(`one Mark read per unread answer, none on the one the pane holds ${where}`, unreadCards === 3 && buttons === unreadCards - open, `${unreadCards} unread, ${buttons} buttons, ${open} open`);
    const all = await p.locator('[data-markall]').allTextContents();
    t(`a "Mark all N read" counts what is left to mark ${where}`, all.length === 1 && /^Mark all 3 read$/.test(all[0].trim()), all.join());
    t(`a replaced ask says so, with its chip ${where}`, /dropped|superseded/.test(await text('.thr-acard:has(a[data-id="U5"])')) && await p.locator('.thr-acard:has(a[data-id="U5"]) .thr-mark').count() === 0);
    t(`an ask not answered yet says whose turn it is ${where}`, /session's turn/.test(await text('.thr-acard:has(a[data-id="U4"])')));
    t(`a read answer has no mark read button ${where}`, await p.locator('.thr-acard:has(a[data-id="U2"]) .thr-mark').count() === 0 && /The h key\./.test(await text('.thr-acard:has(a[data-id="U2"])')));
    t(`opening answers marks nothing ${where}`, /nothing pending/.test(await pending()) && posts.length === 0, pending() + posts.join());

    // the asks in the tree, with their badges
    await p.goto(page + '#outline/P2');
    await settle();
    const outline = await p.evaluate(() => [...document.querySelectorAll('.thr-view[data-view="outline"] .thr-node')].filter(n => n.querySelector('.thr-badge')).map(n => n.querySelector('a.code')?.dataset.code + ':' + n.querySelector('.thr-badge').textContent));
    t(`the outline marks a thread holding unread answers, and the ask ${where}`, outline.includes('P2:1 unread') && outline.includes('U1:1 unread') && !outline.some(o => o.startsWith('U2:')), outline.join());
    t(`an ask hangs under its item in the outline ${where}`, await p.locator('.thr-view[data-view="outline"] details[data-id="P2"] a.code[data-code="U1"]').count() === 1);
    await p.goto(page + '#map/P2');
    await settle();
    t(`the map draws the unread count on a thread's box ${where}`, await p.locator('.thr-map .thr-ubadge').count() >= 3);
    await p.goto(page + '#board/U1');
    await settle();
    const column = state => p.evaluate(s => [...document.querySelectorAll('.thr-bcol')].filter(c => new RegExp('^' + s).test(c.getAttribute('aria-label'))).flatMap(c => [...c.querySelectorAll('a.code')].map(e => e.dataset.code)), state);
    for (const state of ['waiting', 'live']) {
      const more = p.locator(`.thr-more[data-more="${state}"]`);
      if (await more.count() && /more/.test(await more.textContent())) { await more.click(); await settle(); }
    }
    const waiting = await column('waiting');
    const live = await column('live');
    t(`the board holds only the answers unread under waiting ${where}`, ['U1', 'U3', 'U6'].every(id => waiting.includes(id)) && !['U2', 'U4', 'U7'].some(id => waiting.includes(id)), waiting.join());
    t(`the board holds an ask not yet answered under live, the session's turn ${where}`, ['U4', 'U7'].every(id => live.includes(id)) && !live.includes('U1'), live.join());
    await p.goto(page + '#focus/P2');
    await settle();
    const card = await p.locator('.thr-view[data-view="focus"] .thr-ask').allTextContents();
    t(`Focus lists the asks of the thread apart from what is inside it ${where}`, card.length === 1 && /How do the tabs work\?/.test(card[0]) && /Read the answer/.test(card[0]), card.join('|'));
    await p.locator('.thr-view[data-view="focus"] .thr-ask a[data-go]').click();
    await settle();
    await p.waitForSelector('#thr-pane [data-pane="U1"]', {timeout: 8000}).catch(() => {});
    t(`its link opens that answer, in the pane ${where}`, (await hash()) === '#answers/U1' && /Tabs switch views\./.test(await text('#thr-pane')), await hash());
    t(`no sideways scroll in the answers view ${where}`, await noScroll());
    await contrastBoth(where);
    if (process.env.THREADS_SHOTS && which === 'chrome') {
      await p.goto(page + '#answers/U1');
      await p.reload();
      await settle();
      await p.screenshot({path: path.join(process.env.THREADS_SHOTS, w === 1280 ? 'threads-answers.png' : 'threads-answers-390.png'), fullPage: true});
    }
  }

  // Mark read: a read entry, nothing else; the session files it, then the page shows it read
  await p.setViewportSize({width: 1280, height: 900});
  await p.goto(page + '#answers/U1');
  await settle();
  const markU3 = '.thr-acard:has(a[data-id="U3"]) .thr-mark';
  t('before the mark, U3 is an unread answer with its button', (await text(markU3)) === 'Mark read' && (await unreadTab()) === '3 unread');
  await p.evaluate(() => { window.__same = 1; });
  await p.locator(markU3).click();
  await p.waitForFunction(() => /Marked read/.test(document.querySelector('.thr-acard .thr-mark[data-mark="U3"]')?.textContent || ''), null, {timeout: 12000}).catch(() => {});
  await settle();
  const sent = new URLSearchParams(posts[0] || '');
  t('the mark is one post of the ask and the token, no text', posts.length === 1 && sent.get('ref') === 'U3' && sent.get('token') && !sent.get('text') && [...sent.keys()].sort().join() === 'ref,token', posts.join());
  t('the button says it was sent and keeps the focus', (await text(markU3)) === 'Marked read: the session files it' && (await active()) === 'thr-mark|U3', await active());
  t('the button is then disabled to a second click', await p.locator(markU3).getAttribute('aria-disabled') === 'true');
  const waiting = await pending();
  t('the entry waits in the inbox as an answer marked read', /answer U3 marked read/.test(waiting), waiting);
  const u3 = asks().find(a => a.id === 'U3');
  t('the ask itself is not changed: still answered, unread, counted', u3.state === 'answered' && u3.read_at === null && (await unreadTab()) === '3 unread', JSON.stringify(u3));
  await p.locator(markU3).click({force: true});
  await settle();
  t('a second click sends nothing', posts.length === 1);

  // the session files it: the page draws U3 read, in place, the focus kept on the same ask
  await p.locator('.thr-acard a[data-id="U1"]').focus();
  const entry = /^N(\d+) /m.exec(waiting)[1];
  ledger('user-ask', address, 'U3', '--read', '--take', 'N' + entry);
  await p.waitForFunction(() => document.querySelector('[data-unread-count]').textContent === '2 unread', null, {timeout: 12000}).catch(() => {});
  await settle();
  t('the tab counts one less once the session filed it', await unreadTab() === '2 unread', await unreadTab());
  t('the page was drawn in place, not reloaded', await p.evaluate(() => window.__same) === 1);
  t('the focus stays on the same ask through the redraw', await active() === 'A|U1', await active());
  const r3 = await text('.thr-acard:has(a[data-id="U3"])');
  t('U3 is drawn read, with no button', /read/.test(r3) && await p.locator(markU3).count() === 0, r3);
  const filed = asks().find(a => a.id === 'U3');
  t('the journal says it was read by the page', filed.state === 'read' && filed.read_by === 'page', JSON.stringify(filed));

  // Mark all: one entry for each answer still to mark, in the order shown
  const before = posts.length;
  await p.locator('[data-markall]').click();
  await p.waitForFunction(n => window.__posts_n >= n, before + 2, {timeout: 3000}).catch(() => {});
  await settle();
  const refs = posts.slice(before).map(b => new URLSearchParams(b).get('ref')).sort();
  t('Mark all sends one read for each answer left, and no more', refs.join() === 'U1,U6', refs.join());

  t('no script error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

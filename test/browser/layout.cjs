// layout.cjs -- the shell of the ledger page and of the index at 390, 1280,
// 1920 and 2560 px, in a real browser: run by test/browser_run.rb as
// `node layout.cjs PAGE_URL BROWSER ADDRESS` on the ledger of
// test/support/layout_fixture.rb. Checks M1 to M9:
//   M1 margins at most 1rem a side          M2 the columns of each width class
//   M3 the pane 22-34rem, the rail 3 and 16-18rem, the context 28rem
//   M4 a view at least 30rem, Board columns in one row at least 11/12rem
//   M5 the same text sizes at every width   M6 from 64rem the page does not
//   scroll, each column does                M7 a phone: band, tabs, sheet
//   M8 the index and the ledger page share their edges
//   M9 rows: first within 6.5rem, settled 1.75rem, live 3.5rem, Board card
//   5rem, 30 settled rows at 1920x1080, no "Selected:" line, legend behind [?]
// then the splitter (role, keys, kept per width class) and the band's marks.
// LAYOUT_SHOT=DIR keeps a picture of each page at each width. Prints one
// ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [url, which] = process.argv.slice(2);
const base = new URL(url).origin;
const WIDTHS = [[390, 844], [1280, 800], [1920, 1080], [2560, 1440]];

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 800}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));

  const at = async (w, h, where) => {
    await p.setViewportSize({width: w, height: h});
    await p.goto(where);
    await p.evaluate(() => { try { localStorage.clear(); } catch (e) {} });
    await p.reload();
    await p.waitForSelector('#thr-band .band-id, #idx-band');
    await p.waitForTimeout(300);
  };
  const shot = async (name) => { if (process.env.LAYOUT_SHOT) await p.screenshot({path: `${process.env.LAYOUT_SHOT}/${name}.png`}); };

  // what the page says of its columns: boxes in rem, what shows, what scrolls
  const geo = () => p.evaluate(() => {
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
    const box = e => { if (!e) return null; const r = e.getBoundingClientRect(); return {x: r.x / rem, y: r.y / rem, w: r.width / rem, h: r.height / rem, r: r.right / rem, b: r.bottom / rem}; };
    const shown = e => !!e && e.getClientRects().length > 0 && getComputedStyle(e).visibility !== 'hidden' && !e.closest('[hidden]');
    const q = s => document.querySelector(s), qa = s => [...document.querySelectorAll(s)];
    const scrolls = e => !!e && /(auto|scroll)/.test(getComputedStyle(e).overflowY);
    const stage = q('.shell-stage');
    const views = qa('.shell-view').filter(shown);
    return {
      rem, vw: innerWidth / rem, vh: innerHeight / rem,
      shell: box(q('.shell')), main: box(q('main')), band: box(q('.band')), bar: box(q('.shell-bar')),
      rail: shown(q('#rail')) ? box(q('#rail')) : null, railState: q('#rail')?.dataset.state,
      views: views.map(box), viewScroll: views.map(scrolls), stage: box(stage), stageScroll: scrolls(stage),
      pane: shown(q('#thr-pane')) ? box(q('#thr-pane')) : null, paneScroll: scrolls(q('#thr-pane .thr-pane-scroll')),
      ctx: shown(q('#thr-context')) ? box(q('#thr-context')) : null, ctxScroll: scrolls(q('#thr-context')), railScroll: scrolls(q('#rail')),
      split: shown(q('[data-split="pane"]')),
      pageScrollY: document.documentElement.scrollHeight - document.documentElement.clientHeight,
      pageScrollX: document.documentElement.scrollWidth - document.documentElement.clientWidth,
      tabs: qa('.thr-tabs a, .idx-nav a').map(a => box(a)),
      font: {band: getComputedStyle(q('.band')).fontSize, tab: getComputedStyle(q('.thr-tabs a, .idx-nav a')).fontSize,
        title: getComputedStyle(q('.thr-ttl, .nm-link, .q-title') || document.body).fontSize}
    };
  });

  const out = {ledger: {}, index: {}};
  for (const [w, h] of WIDTHS) {
    await at(w, h, url);
    out.ledger[w] = await geo();
    await shot(`ledger-${w}`);
    await at(w, h, base + '/');
    out.index[w] = await geo();
    await shot(`index-${w}`);
  }
  const wide = w => w >= 1024;

  // M1
  for (const page of ['ledger', 'index']) for (const [w] of WIDTHS) {
    const g = out[page][w];
    t(`M1 ${page} ${w}: the margins are at most 1rem a side`, g.shell.x <= 1 && g.vw - g.shell.r <= 1 && g.main.x <= 1 && g.vw - g.main.r <= 1, JSON.stringify([g.shell.x, g.vw - g.shell.r]));
  }
  // M2, M3
  const L = out.ledger, I = out.index;
  t('M2 390: one view, no rail, the pane a sheet', L[390].views.length === 1 && !L[390].rail && !!L[390].pane && L[390].pane.y > 10, JSON.stringify([L[390].views.length, L[390].rail]));
  t('M2 1280: rail | one view | pane', L[1280].views.length === 1 && !!L[1280].rail && !!L[1280].pane && !L[1280].ctx, JSON.stringify([L[1280].views.length, !!L[1280].rail, !!L[1280].pane, !!L[1280].ctx]));
  t('M2 1920: rail | two views | pane', L[1920].views.length === 2 && !!L[1920].rail && !!L[1920].pane && !L[1920].ctx, JSON.stringify([L[1920].views.length, !!L[1920].ctx]));
  t('M2 2560: rail | two views | pane | context', L[2560].views.length === 2 && !!L[2560].rail && !!L[2560].pane && !!L[2560].ctx);
  t('M2 index 1280, 1920, 2560: the rail, the views and the pane', [1280, 1920, 2560].every(w => !!I[w].rail && !!I[w].pane && I[w].views.length >= 1), JSON.stringify([1280, 1920, 2560].map(w => I[w].views.length)));
  t('M3 the rail is 3rem collapsed (1280), 16-18rem open (1920, 2560)', Math.abs(L[1280].rail.w - 3) < 0.1 && [1920, 2560].every(w => L[w].rail.w >= 15.9 && L[w].rail.w <= 18.1), JSON.stringify([1280, 1920, 2560].map(w => L[w].rail.w)));
  t('M3 the pane is 22-34rem from 64rem', [1280, 1920, 2560].every(w => L[w].pane.w >= 21.9 && L[w].pane.w <= 34.1), JSON.stringify([1280, 1920, 2560].map(w => L[w].pane.w)));
  t('M3 the context column is 28rem', Math.abs(L[2560].ctx.w - 28) < 0.2, String(L[2560].ctx?.w));
  t('M4 a view is at least 30rem wide at every width from 64rem', [1280, 1920, 2560].every(w => L[w].views.every(v => v.w >= 29.9)) && [1280, 1920, 2560].every(w => I[w].views.every(v => v.w >= 29.9)), JSON.stringify([1280, 1920, 2560].map(w => L[w].views.map(v => v.w))));
  // M5
  t('M5 the text sizes are the same at every width', WIDTHS.every(([w]) => JSON.stringify(L[w].font) === JSON.stringify(L[390].font) && JSON.stringify(I[w].font) === JSON.stringify(I[390].font)), JSON.stringify([L[390].font, L[2560].font, I[390].font, I[2560].font]));
  // M6
  for (const [w] of WIDTHS.filter(([x]) => wide(x))) {
    for (const [name, g] of [['ledger', L[w]], ['index', I[w]]]) {
      const cols = g.stageScroll ? [true] : g.viewScroll;
      t(`M6 ${name} ${w}: the page does not scroll, each column does`, g.pageScrollY <= 1 && g.pageScrollX <= 1 && cols.every(Boolean) && g.paneScroll === true && g.railScroll && (w < 2560 || name === 'index' || g.ctxScroll), JSON.stringify([g.pageScrollY, g.pageScrollX, cols, g.paneScroll, g.railScroll, g.ctxScroll]));
    }
  }
  // M7: a phone, on the ledger page and the index
  for (const [name, g] of [['ledger', L[390]], ['index', I[390]]]) {
    t(`M7 ${name} 390: the band is at most 4.25rem, the tabs one row of at most 2.5rem`, g.band.h <= 4.26 && g.bar.h <= 2.51 && new Set(g.tabs.map(x => Math.round(x.y))).size === 1, JSON.stringify([g.band.h, g.bar.h]));
  }
  // M8
  for (const [w] of WIDTHS) {
    const a = L[w], c = I[w];
    t(`M8 ${w}: the index and the ledger page share the band, the bar and the edges`, a.band.x === c.band.x && a.band.w === c.band.w && (w < 1024 || (a.band.y === c.band.y && a.bar.y === c.bar.y)) && a.bar.h === c.bar.h && a.shell.x === c.shell.x && a.shell.r === c.shell.r && (w < 1024 || (a.rail.w === c.rail.w && a.pane.w === c.pane.w)), JSON.stringify([a.band.h, c.band.h, a.rail?.w, c.rail?.w]));
  }
  // the band is one line from 64rem: every child on one row
  await at(1920, 1080, url);
  const band = await p.evaluate(() => {
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
    const e = document.querySelector('#thr-band'), ys = [...e.querySelectorAll('.band-id, .band-pos, .band-tail')].map(x => { const r = x.getBoundingClientRect(); return Math.round((r.y + r.height / 2) / 6); });
    return {h: e.getBoundingClientRect().height / rem, rows: new Set(ys).size, pos: e.querySelectorAll('.band-pos').length};
  });
  t('the band is one line of at most 3rem', band.h <= 3.01 && band.rows === 1, JSON.stringify(band));

  // M9: rows
  const rows = await p.evaluate(() => {
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
    const h = e => e.getBoundingClientRect().height / rem;
    const first = document.querySelector('.thr-view:not([hidden]) .thr-node');
    return {first: first.getBoundingClientRect().top / rem, live: h(document.querySelector('.thr-tree .thr-node:not(.is-dim)')),
      selected: !!document.querySelector('[data-selbar]') || /(^|\n)\s*Selected:/.test(document.querySelector('.shell-bar').innerText),
      legendHidden: !document.querySelector('#thr-legend').matches(':popover-open') && getComputedStyle(document.querySelector('#thr-legend')).display === 'none',
      legendButton: !!document.querySelector('button[popovertarget="thr-legend"]')};
  });
  t('M9 the first row is within 6.5rem of the top', rows.first <= 6.5, String(rows.first));
  t('M9 a live row is 3.5rem', Math.abs(rows.live - 3.5) < 0.05, String(rows.live));
  t('M9 no "Selected:" line, the legend behind [?]', !rows.selected && rows.legendHidden && rows.legendButton, JSON.stringify(rows));
  await p.locator('.thr-settled summary').first().click();
  await p.locator('.thr-settled summary').first().evaluate(e => e.scrollIntoView({block: 'start'}));
  const settled = await p.evaluate(() => {
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
    const view = document.querySelector('.thr-view:not([hidden]) ').getBoundingClientRect();
    const dim = [...document.querySelectorAll('.thr-settled .thr-node.is-dim')].filter(e => { const r = e.getBoundingClientRect(); return r.top >= view.top && r.bottom <= view.bottom; });
    return {n: dim.length, h: dim.length ? dim[1].getBoundingClientRect().height / rem : 0};
  });
  t('M9 a settled row is 1.75rem and 30 show at 1920x1080', settled.n >= 30 && Math.abs(settled.h - 1.75) < 0.05, JSON.stringify(settled));
  await p.locator('.thr-tabs a[data-view="board"]').click();
  await p.waitForTimeout(200);
  const board = await p.evaluate(() => {
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
    const cols = [...document.querySelectorAll('.thr-bcol')].map(e => e.getBoundingClientRect());
    const card = document.querySelector('.thr-bcol .thr-mini');
    return {n: cols.length, w: Math.min(...cols.map(c => c.width / rem)), rows: new Set(cols.map(c => Math.round(c.top))).size, card: card.getBoundingClientRect().height / rem,
      views: [...document.querySelectorAll('.thr-view:not([hidden])')].length};
  });
  t('M4 the Board alone takes both columns: six columns in one row, none under 11rem', board.n === 6 && board.rows === 1 && board.w >= 10.99 && board.views === 1, JSON.stringify(board));
  t('M9 a Board card is 5rem', Math.abs(board.card - 5) < 0.05, String(board.card));
  await at(2560, 1440, url + '#board');
  const wide2 = await p.evaluate(() => Math.min(...[...document.querySelectorAll('.thr-bcol')].map(c => c.getBoundingClientRect().width / parseFloat(getComputedStyle(document.documentElement).fontSize))));
  t('M4 at 2560 the Board columns are at least 12rem', wide2 >= 11.99, String(wide2));

  // the splitter: a separator, focusable, arrow keys, kept for the width class
  await at(1920, 1080, url);
  const sep = p.locator('[data-split="pane"]');
  const paneW = () => p.evaluate(() => document.querySelector('#thr-pane').getBoundingClientRect().width / parseFloat(getComputedStyle(document.documentElement).fontSize));
  t('the splitter is a vertical separator, focusable, with its bounds', await sep.getAttribute('role') === 'separator' && await sep.getAttribute('aria-orientation') === 'vertical' && await sep.getAttribute('tabindex') === '0' && await sep.getAttribute('aria-valuemin') === '22' && await sep.getAttribute('aria-valuemax') === '34');
  const w0 = await paneW();
  await sep.focus();
  await p.keyboard.press('ArrowLeft'); await p.keyboard.press('ArrowLeft');
  const w1 = await paneW();
  t('ArrowLeft twice widens the pane by 2rem', Math.abs(w1 - w0 - 2) < 0.1, JSON.stringify([w0, w1]));
  await p.keyboard.press('End');
  t('End takes the pane to 34rem, never past it', Math.abs(await paneW() - 34) < 0.1);
  await p.keyboard.press('ArrowLeft');
  t('the pane does not pass 34rem', await paneW() <= 34.05);
  await p.keyboard.press('Home');
  t('Home takes the pane to 22rem', Math.abs(await paneW() - 22) < 0.1);
  await p.reload();
  await p.waitForSelector('#thr-band .band-id');
  t('the width is kept for the class on a reload', Math.abs(await paneW() - 22) < 0.1, String(await paneW()));
  await p.setViewportSize({width: 1280, height: 800});
  await p.waitForTimeout(200);
  t('another width class keeps its own width', Math.abs(await paneW() - 26) < 0.1, String(await paneW()));

  // the band's places and marks
  await at(1920, 1080, url);
  const marks = await p.evaluate(() => ({
    places: [...document.querySelectorAll('#thr-band .band-pos a')].map(a => a.textContent.trim()),
    sent: document.querySelector('#thr-band [data-flag="sent"]')?.textContent.trim(),
    mark: [...document.querySelectorAll('.thr-sentmark')].map(m => m.closest('.thr-node')?.querySelector('.thr-code .n')?.textContent)}));
  t('the band names the session and the selection', marks.places.length >= 2 && marks.places.every(x => /[GPOZU]\s*\d/.test(x) || /P\d+/.test(x)), JSON.stringify(marks.places));
  t('the band counts what is sent and not filed, and warns that no session follows', /1 not filed/.test(marks.sent || '') && /no session follows/.test(marks.sent || ''), String(marks.sent));
  t('the item the entry names carries a sent-not-filed mark', marks.mark.includes('4'), JSON.stringify(marks.mark));
  await p.locator('#thr-band .band-pos a').first().click();
  await p.goBack().catch(() => {});
  t('no page error', errors.length === 0, errors.join(' | '));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });

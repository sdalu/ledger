// index.cjs -- the index page in a real browser: run by test/browser_run.rb
// as `node index.cjs PAGE_URL BROWSER ADDRESS` after test/support/index_world.rb
// made its ledgers (a thesis with a subproject under its first goal, six
// questions asked, and another project). Checks, at 1280, 390 and 320 px: the
// tree (a project, its live goals, the subproject under the goal it serves),
// the queue grouped by ledger with three entries and "+k more", the pane of
// the ledger page mounted by a click (its heading, the open item in the URL,
// previous and next within the queue, Close giving the focus back to the entry
// it was opened from, Escape), the pins, the seen mark, section navigation on
// a phone, no sideways scroll, no script error, every text at 4.5:1 in both
// schemes, and the band as tall as the ledger page's. Saves nothing unless $SHOTS
// names a directory: index-W.png and index-pane-W.png. Sends nothing but a
// seen mark. Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const [url, which] = process.argv.slice(2);
const base = new URL('/', url).href;
const shots = process.env.SHOTS;

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': index: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  const lid = new URL(url).pathname.split('/').pop().split('#')[0];
  const settle = () => p.waitForTimeout(300);
  const flat = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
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
    const ratio = (a, c) => { const [x, y] = [lum(a), lum(c)].sort((m, n) => n - m); return (x + 0.05) / (y + 0.05); };
    const own = el => [...el.childNodes].some(n => n.nodeType === 3 && n.nodeValue.trim());
    const rows = [...document.querySelectorAll('main *')].filter(el => own(el) && el.getClientRects().length && !el.closest('[hidden], details:not([open]) > :not(summary)') && getComputedStyle(el).opacity !== '0' && !el.closest(':disabled'));
    const worst = rows.map(el => { const under = ground(el); return [ratio(over(rgba(getComputedStyle(el).color), under), under), el.className, el.textContent.trim().slice(0, 30)]; }).sort((x, y) => x[0] - y[0])[0];
    return {checked: rows.length, worst: worst ? worst[0] : 21, at: worst ? worst.slice(1).join(' ') : ''};
  });
  const contrastBoth = async where => {
    for (const scheme of ['light', 'dark']) {
      await p.emulateMedia({colorScheme: scheme});
      await settle();
      const r = await contrast();
      t(`every text is at 4.5:1, ${scheme}, ${where} (${r.checked} texts, lowest ${r.worst.toFixed(2)})`, r.checked > 0 && r.worst >= 4.5, r.at);
    }
    await p.emulateMedia({colorScheme: 'light'});
  };
  // the queue and Resume live in the rail, folded to squares at 1280 and a drawer on a phone: its button opens it
  const openRail = async () => {
    if ((await p.locator('#rail').getAttribute('data-state')) === 'open') return;
    await p.locator('[data-rail-toggle]').click();
    await settle();
  };
  // an item is open in the pane, which a wide window shows beside the views even when none is (as a line saying so)
  const paneOpen = () => p.evaluate(() => document.getElementById('threads').dataset.pane === 'open' && document.getElementById('thr-pane').getClientRects().length > 0);
  const openAll = () => p.evaluate(() => document.querySelectorAll('.tree details').forEach(d => { d.open = true; }));

  for (const [w, h] of [[1280, 900], [390, 844], [320, 700]]) {
    const where = 'at ' + w + ' px';
    errors.length = 0;
    await p.setViewportSize({width: w, height: h});
    await p.goto(base);
    await p.evaluate(() => localStorage.clear());
    await p.reload();
    await settle();
    await openRail();
    t('the tree, the queue and the band are drawn ' + where, await p.locator('.tree li.node').count() >= 3 && await p.locator('.q-group').count() >= 2 && await p.locator('#idx-band').isVisible());
    t('no sideways scroll ' + where, await flat());
    const goal = p.locator(`li.node[data-key="n:${lid}"] .ix-goal`).first();
    t('a live goal is a child row with its title ' + where, (await goal.count()) === 1 && /Write the thesis/.test(await goal.innerText().catch(() => '')) || (await p.locator('.ix-goal').count()) >= 2);
    await openAll();
    t('the subproject sits under the goal it serves ' + where, await p.evaluate(() => !!document.querySelector('.ix-goal > ul.nested .rel')));
    t('no sideways scroll with every fold open ' + where, await flat());
    await contrastBoth(where);

    // the queue: three entries per group, the rest behind +k more
    const group = p.locator('.q-group:has([data-more])').first();
    const shown = () => group.locator('.q-item:visible').count();
    t('a group shows three entries and "+k more" ' + where, await shown() === 3 && /\+\d+ more/.test(await group.locator('[data-more]').innerText()));
    await group.locator('[data-more]').click();
    t('"+k more" shows the rest ' + where, await shown() >= 6);
    await group.locator('[data-more]').click();

    // the band is as tall as the ledger page's
    const bandH = await p.locator('#idx-band').evaluate(e => e.getBoundingClientRect().height);
    if (w === 1280) {
      await p.goto(base + 'l/' + lid);
      await p.waitForSelector('#thr-band .band-id');
      const ledgerH = await p.locator('#thr-band').evaluate(e => e.getBoundingClientRect().height);
      t(`the band is as tall as the ledger page's (${bandH.toFixed(0)} px and ${ledgerH.toFixed(0)} px)`, Math.abs(bandH - ledgerH) <= 12);
      await p.goto(base);
      await settle();
    }

    // the pane
    const first = p.locator('.q-item:visible a.q-link').first();
    const entry = await first.getAttribute('data-item');
    await first.click();
    await p.waitForSelector('#thr-pane [data-pane]', {timeout: 8000}).catch(() => {});
    await settle();
    t('a click opens the ledger page\'s pane ' + where, await paneOpen() && (await p.locator('#thr-pane [data-pane]').getAttribute('data-pane')) === entry);
    t('the open item is in the URL ' + where, new URL(p.url()).hash.startsWith('#open/'), p.url());
    t('the pane says project and ledger before the item ' + where, /›/.test(await p.locator('[data-branch]').innerText()));
    t('the pane holds the answer form ' + where, await p.locator('#thr-pane form[action$="/say"]').count() >= 1);
    t('no sideways scroll with the pane open ' + where, await flat());
    await contrastBoth('with the pane open ' + where);
    if (shots && w !== 320) await p.screenshot({path: path.join(shots, `index-pane-${w}.png`)});
    const openedAt = new URL(p.url()).hash;
    await p.locator('[data-pane-next]').click();
    await settle();
    t('next goes to the following entry of the queue ' + where, new URL(p.url()).hash !== openedAt && /2 of/.test(await p.locator('[data-pane-pos]').innerText()));
    await p.locator('[data-pane-prev]').click();
    await settle();
    t('previous goes back ' + where, (await p.locator('#thr-pane [data-pane]').getAttribute('data-pane')) === entry && /1 of/.test(await p.locator('[data-pane-pos]').innerText()));
    await p.locator('[data-pane-close]').click();
    await settle();
    t('Close hides the pane and gives the focus back to the entry (the rail button when a phone drawer is shut) ' + where, !(await paneOpen()) && await p.evaluate(() => document.activeElement?.classList.contains('q-link') || document.activeElement?.hasAttribute('data-rail-toggle')));
    await openRail();
    await first.click();
    await settle();
    await p.keyboard.press('Escape');
    await settle();
    t('Escape closes the pane ' + where, !(await paneOpen()));
    await p.goBack();
    await settle();
    t('Back reopens the item ' + where, await paneOpen());
    await p.goto(base);
    await settle();
    await openRail();

    // pins
    t('the band says where you were ' + where, /You were here/.test(await p.locator('#idx-band').innerText()));
    t('section navigation is on the page ' + where, await p.locator('.idx-nav a[href="#queue"]').isVisible());
    if (shots && w !== 320) { await p.screenshot({path: path.join(shots, `index-${w}.png`), fullPage: true}); }
  }

  // the page takes the width it is given, with the same text size
  for (const w of [1920, 2560]) {
    await p.setViewportSize({width: w, height: 1000});
    await p.goto(base);
    await settle();
    const m = await p.evaluate(() => ({shell: document.querySelector('.idx-shell').getBoundingClientRect().width, view: document.documentElement.clientWidth, font: getComputedStyle(document.querySelector('.tree')).fontSize, flat: document.documentElement.scrollWidth <= document.documentElement.clientWidth}));
    t(`at ${w} px the page uses the width (${m.shell.toFixed(0)} of ${m.view}), the text size is unchanged (${m.font}), no sideways scroll`, m.shell >= m.view - 80 && m.flat && m.font === '16px');
  }
  // the seen mark empties what moved
  await p.setViewportSize({width: 1280, height: 900});
  await p.goto(base);
  await p.locator('#d-unmarked > summary').click();
  await p.locator(`#since [data-seen="${lid}"]`).first().click();
  await p.waitForFunction(l => !document.querySelector(`#since .unmarked [data-seen="${l}"]`), lid, {timeout: 8000}).catch(() => {});
  t('marking a ledger seen takes it out of "never marked"', await p.locator(`#since .unmarked [data-seen="${lid}"]`).count() === 0);
  t('no script error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });

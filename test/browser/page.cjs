// page.cjs -- the ledger's page in a real browser: run by test/browser_run.rb
// as `node page.cjs PAGE_URL BROWSER ADDRESS` against the ledger of
// test/support/page_fixture.rb. Checks, at 1280, 390 and 320 px: the six
// tabs and the keys 1 to 6, the old threads address sending the browser to
// the page with its view kept, the pane for each kind of item (goal, piece
// awaiting a word, question, ask answered and not answered, noticed line,
// piece with a fired trigger) with what comes first, the band (where the
// session is, what waits, the panel and its Escape), the Record tab holding
// the old page's record, a fired trigger's Pick up on its row, the pane and
// the band, the sheet's three heights at 390 px, no sideways scroll, and
// every text of the band and the pane at 4.5:1 in both schemes. Saves the
// Outline with the pane on a piece awaiting a word, and the Answers view with
// the pane on an ask, at 1280 and 390 px, as $SHOTS/page-outline-W.png and
// page-answers-W.png. Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const { execFileSync } = require('child_process');
const [url, which, address] = process.argv.slice(2);
const shots = process.env.SHOTS || path.join(__dirname, '../../tmp');

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': page: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));

  const settle = () => p.waitForTimeout(300);
  const open = async (view, id) => { await p.goto(`${url}#${view}/${id}`); await p.reload(); await p.waitForSelector(`#thr-pane [data-pane="${id}"]`, {timeout: 8000}).catch(() => {}); await settle(); };
  const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
  // what overflows, for the message of a failed check
  const wider = () => p.evaluate(() => [...document.querySelectorAll('body *')].filter(e => e.getBoundingClientRect().right > document.documentElement.clientWidth + 1 && e.getClientRects().length).slice(0, 4).map(e => e.tagName + '.' + (e.className.baseVal ?? e.className) + ' ' + Math.round(e.getBoundingClientRect().right)).join('; '));
  const flat = async (name, where) => t(`no sideways scroll in ${name} ${where}`, await noScroll(), await wider());
  const paneText = () => p.locator('#thr-pane').innerText();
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
    const rows = [...document.querySelectorAll('#thr-band *, #thr-pane *')].filter(el => own(el) && el.getClientRects().length && !el.closest('[hidden]') && getComputedStyle(el).opacity !== '0');
    const live = rows.filter(el => !el.closest('[aria-disabled="true"], :disabled'));
    const worst = Math.min(...live.map(el => { const under = ground(el); return ratio(over(rgba(getComputedStyle(el).color), under), under); }));
    return {checked: live.length, worst};
  });
  const contrastBoth = async where => {
    for (const scheme of ['light', 'dark']) {
      await p.emulateMedia({colorScheme: scheme});
      await settle();
      const r = await contrast();
      t(`the band and the pane are at 4.5:1, ${scheme}, ${where} (${r.checked} texts, lowest ${r.worst.toFixed(2)})`, r.checked > 0 && r.worst >= 4.5, String(r.worst));
    }
    await p.emulateMedia({colorScheme: 'light'});
  };

  // the old address sends the browser to the page, the view kept
  await p.goto(`${url}/threads#map/P4`);
  t('the old threads address leads to the page, the view kept', p.url() === `${url}#map/P4`, p.url());

  for (const [w, h] of [[1280, 900], [390, 844], [320, 700]]) {
    const where = 'at ' + w + ' px';
    await p.setViewportSize({width: w, height: h});
    await open('outline', 'P4');

    // the six tabs and their keys
    const tabs = await p.locator('.thr-tabs a').evaluateAll(a => a.map(x => x.textContent.replace(/\s+/g, ' ').trim()));
    t(`six tabs, the sixth Record ${where}`, tabs.length === 6 && /^Record 6/.test(tabs[5]), tabs.join(' | '));
    const views = ['outline', 'map', 'focus', 'board', 'answers', 'record'];
    let keysOk = true;
    for (let k = 1; k <= 6; k++) {
      await p.keyboard.press(String(k)); await settle();
      const cur = await p.locator('.thr-tabs a[aria-current="page"]').getAttribute('data-view');
      if (cur !== views[k - 1] || !p.url().includes('#' + views[k - 1] + '/')) { keysOk = false; t(`key ${k} opens ${views[k - 1]} ${where}`, false, cur + ' ' + p.url()); }
    }
    t(`keys 1 to 6 open the six views ${where}`, keysOk);
    t(`the Record tab holds the record and the ledger's controls ${where}`, /Done and on record/.test(await p.locator('.thr-view[data-view="record"]').innerText()) && await p.locator('.thr-view[data-view="record"] .thr-ledger-controls').count() === 1);
    await flat('the Record tab', where);
    for (const v of ['outline', 'map', 'focus', 'board', 'answers']) {
      await p.keyboard.press(String(views.indexOf(v) + 1)); await settle();
      await flat(v, where);
    }

    // the pane, by kind: what comes first
    // a noticed line's number is the journal's, so it is read from the page
    const noticed = await p.evaluate(() => window.Threads.nodes().find(n => n.title === 'an old rule may be unused').id);
    const kinds = [['G1', 'goal', /Quote[\s\S]*Where it stands/i], ['P4', 'piece', /Your approval[\s\S]*Plan[\s\S]*Where it stands/i],
      ['O1', 'question', /Your answer[\s\S]*The case[\s\S]*Where it stands/i], ['U1', 'ask', /The answer[\s\S]*Tabs switch views[\s\S]*Your words[\s\S]*Reading/i],
      ['U4', 'ask', /The session has not answered yet/i], [noticed, 'noticed', /The line[\s\S]*an old rule may be unused/i]];
    for (const [id, kind, re] of kinds) {
      await open('outline', id);
      const text = await paneText();
      t(`the pane of ${id} (${kind}) leads with its own parts ${where}`, (await p.locator(`#thr-pane [data-pane="${id}"]`).getAttribute('data-kind')) === kind && re.test(text), text.slice(0, 160));
      t(`the pane of ${id} holds the comment and the tree actions ${where}`, /Tree actions/i.test(text) && (await p.locator('#thr-pane form[data-form="comment"]').count()) === 1);
    }

    // a fired trigger: Pick up on the row, the pane and the band
    await open('outline', 'P17');
    t(`a fired trigger's Pick up is on its row ${where}`, await p.locator('.thr-view[data-view="outline"] [data-pickup="P17"]').count() === 1);
    t(`a fired trigger's Pick up is in the pane, with its command ${where}`, /Trigger fired/i.test(await paneText()) && /ledger piece PATH P17/.test(await paneText()));
    await p.click('#thr-wait'); await settle();
    t(`a fired trigger's Pick up is in the band's panel ${where}`, await p.locator('#thr-wpanel [data-pickup="P17"]').count() === 1);
    await p.keyboard.press('Escape'); await settle();
    t(`Escape closes the band's panel and gives the focus back to its button ${where}`, await p.locator('#thr-wpanel').isHidden() && (await p.evaluate(() => document.activeElement.id)) === 'thr-wait');

    // the band: where the session is and what waits
    const band = await p.locator('#thr-band').innerText();
    t(`the band says what waits and what is in flight ${where}`, /Waiting/.test(band) && /\d/.test(band) && /▸/.test(band), band.replace(/\s+/g, ' '));

    if (w === 390) {
      for (const [h, re] of [['min', 'min'], ['half', 'half'], ['full', 'full']]) {
        await p.click(`[data-sheet-set="${h}"]`); await settle();
        const box = await p.locator('#thr-pane').boundingBox();
        t(`the sheet at ${h} is ${h === 'min' ? 'a bar' : h === 'half' ? 'under half the screen' : 'most of the screen'} ${where}`, h === 'min' ? box.height < 80 : h === 'half' ? box.height > 250 && box.height < 480 : box.height > 600, String(box.height));
      }
      await p.click('[data-sheet-set="half"]');
    }
    await contrastBoth(where);
    t(`no script error ${where}`, errors.length === 0, errors.join('; '));

    if (w === 1280 || w === 390) {
      await open('outline', 'P4');
      await p.screenshot({path: path.join(shots, `page-outline-${w}.png`)});
      await open('answers', 'U1');
      await p.screenshot({path: path.join(shots, `page-answers-${w}.png`)});
    }
  }
  // a long title at 390 px breaks at its words, not letter by letter, and keeps most of the row
  const long = 'Reconcile infrastructure documentation repositories';
  try { execFileSync(path.join(__dirname, '../../bin/ledger'), ['piece', address, 'new', '--route', 'sonnet, effort: low', '--title', long, '--for', 'D1'], {env: process.env, stdio: ['ignore', 'pipe', 'pipe']}); } catch (e) { console.log('FAIL ' + which + ': page: the long piece was not made -- ' + String(e.stderr || e.stdout).slice(0, 300)); fails++; }
  await p.setViewportSize({width: 390, height: 844});
  await p.goto(`${url}#outline/P4`);
  await p.reload();
  await p.waitForSelector('.thr-view[data-view="outline"] .thr-ttl');
  await settle();
  const row = await p.evaluate(t => { const e = [...document.querySelectorAll('.thr-view[data-view="outline"] .thr-ttl')].find(x => x.textContent.startsWith(t)); e.scrollIntoView({block: 'center'}); const r = e.getBoundingClientRect(); const lines = Math.round(r.height / parseFloat(getComputedStyle(e).lineHeight)); return {w: r.width, lines, vw: innerWidth}; }, long.slice(0, 20));
  t('a long title at 390 px has most of the row and breaks at its words', row.w > row.vw * 0.5 && row.lines <= 6, JSON.stringify(row));
  await p.screenshot({path: path.join(shots, 'page-longtitle-390.png')});
  await b.close();
  process.exit(fails ? 1 : 0);
})();

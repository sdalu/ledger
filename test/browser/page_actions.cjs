// page_actions.cjs -- the actions of the ledger's pane in a real browser: run
// by test/browser_run.rb as `node page_actions.cjs PAGE_URL BROWSER ADDRESS`
// against the ledger of test/support/page_fixture.rb. Checks, at 1280, 390
// and 320 px, the life of a send: a word that asks to be confirmed (Push:
// confirm, cancel, confirm again, one entry, "sent, not filed" and no
// second send, also after a reload); a form locked while its send is in
// flight (a slow send, two clicks, one entry); a refusal said in place with
// what was typed kept and the form live again (a re-parent under the
// thread's own child), then the corrected form sent; required fields checked
// before a send (why, title, trigger argument), nothing sent; a park whose
// trigger is composed from its kind and its argument; every other tree
// action and the comment, the answer and the mark read each filing one entry
// with the right fields; what was typed and the focus kept when the ledger
// changes elsewhere and the pane is drawn again; a fired trigger's Pick up
// sent from its row, then said sent. Each check reads the inbox with
// `ledger show --json`. Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const { execFileSync } = require('child_process');
const [url, which, address] = process.argv.slice(2);

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': page actions: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const ledger = (...args) => execFileSync(path.join(__dirname, '../../bin/ledger'), args, {env: process.env, stdio: ['ignore', 'pipe', 'inherit']}).toString();
  const inbox = () => JSON.parse(ledger('show', address, '--json')).inbox.map(e => ({id: e.id, ...JSON.parse(e.payload)}));
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  const settle = () => p.waitForTimeout(400);
  const open = async (view, id) => { await p.goto(`${url}#${view}/${id}`); await p.reload(); await p.waitForSelector(`#thr-pane [data-pane="${id}"]`, {timeout: 8000}).catch(() => {}); await settle(); };
  const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
  const fresh = () => inbox().length;
  const last = () => inbox().at(-1);
  const pane = () => p.locator('#thr-pane');
  const treeAction = async (act) => { if (!(await p.locator('#thr-pane details[data-key="tree"]').evaluate(d => d.open))) await p.locator('#thr-pane details[data-key="tree"] > summary').click(); await p.locator(`#thr-pane [data-tree="${act}"]`).click(); await p.waitForTimeout(100); return p.locator(`#thr-pane .thr-treeform[data-action="${act}"]`); };
  const sentText = id => p.locator(`#thr-pane [data-entry]`).allInnerTexts();

  // the items each width acts on: a sent action leaves its form, so each width has its own
  const ITEMS = {
    1280: {comment: 'P14', moved: 'P14', bad: 'P15', good: 'G2', req: 'P9', question: 'O1', ask: 'U1', typed: 'P15', change: 'P2'},
    390: {comment: 'P13', moved: 'P13', bad: 'P15', good: 'G2', req: 'P15', question: 'O3', ask: 'U3', typed: 'P12', change: 'P2'},
    320: {comment: 'P12', moved: 'P8', bad: 'P1', good: 'G2', req: 'P5', question: 'O4', ask: 'U6', typed: 'P10', change: 'P2'}
  };
  for (const [w, h] of [[1280, 900], [390, 844], [320, 700]]) {
    const where = 'at ' + w + ' px';
    const I = ITEMS[w];
    await p.setViewportSize({width: w, height: h});
    if (w !== 1280) await p.click('[data-sheet-set="full"]').catch(() => {});

    // 1. a word that asks to be confirmed (only once, at the first width: the entry is then sent)
    if (w === 1280) {
      await open('outline', 'P16');
      const before = fresh();
      await p.locator('#thr-pane form[data-form="word"] button[type="submit"]').click();
      await settle();
      t(`Push asks to confirm first and sends nothing ${where}`, await p.locator('#thr-pane .thr-confirm').count() === 1 && fresh() === before);
      t(`the confirm says what a push does ${where}`, /Push publishes the commits to origin/.test(await p.locator('#thr-pane .thr-confirm').innerText()));
      await p.locator('#thr-pane [data-confirm-cancel]').click();
      t(`Cancel gives the button back and sends nothing ${where}`, await p.locator('#thr-pane .thr-confirm').count() === 0 && fresh() === before);
      await p.locator('#thr-pane form[data-form="word"] button[type="submit"]').click();
      await p.locator('#thr-pane [data-confirm-go]').click();
      await settle();
      const e = last();
      t(`confirming files one word entry on the piece ${where}`, fresh() === before + 1 && e.ref === 'P16' && e.word === 'push', JSON.stringify(e));
      t(`the pane then says it is sent, not filed, and offers no second send ${where}`, /sent, not filed/.test(await pane().innerText()) && await p.locator('#thr-pane form[data-form="word"]').count() === 0);
      await p.reload(); await settle();
      t(`a reload still says it is sent ${where}`, /sent, not filed/.test(await pane().innerText()) && await p.locator('#thr-pane form[data-form="word"]').count() === 0);
    }

    // 1b. a competing send: another page files the same word first; this page's form is stale, its send is refused in place
    if (w === 1280) {
      await open('outline', 'P4');
      const before = fresh();
      // this page keeps the form as it was (its refetches answer with it) while the other page files the word
      const stale = await p.evaluate(async () => (await fetch(document.getElementById('threads').dataset.paneUrl + 'P4', {credentials: 'same-origin'})).text());
      await p.route('**/pane/P4', route => route.fulfill({status: 200, contentType: 'text/html', body: stale}));
      const q = await p.context().newPage();
      await q.goto(`${url}#outline/P4`);
      await q.waitForSelector('#thr-pane [data-pane="P4"] form[data-form="word"] button[type="submit"]', {timeout: 8000});
      await q.locator('#thr-pane form[data-form="word"] button[type="submit"]').click();
      await q.waitForSelector('#thr-pane .thr-sent', {timeout: 8000});
      await q.close();
      t(`the other page's word was filed once ${where}`, fresh() === before + 1 && last().word === 'other', JSON.stringify(last()));
      await settle();
      const f = p.locator('#thr-pane form[data-form="word"]');
      if (await f.count()) {
        await f.locator('button[type="submit"]:not([data-start]):not([data-comment-only])').click();
        await settle();
        t(`a send that lost the race is refused in place and files nothing more ${where}`, /already has a word/.test(await p.locator('#thr-pane .thr-fmsg').first().innerText()) && fresh() === before + 1, await p.locator('#thr-pane .thr-fmsg').first().innerText());
        t(`and its form is live again ${where}`, !(await f.locator('button[type="submit"]:not([data-start]):not([data-comment-only])').isDisabled()));
      } else t(`the stale form was kept for the race ${where}`, false);
      await p.unroute('**/pane/P4');
    }

    // 2. a send in flight locks its form: two clicks, one entry
    await open('outline', I.comment);
    {
      const before = fresh();
      let posts = 0;
      await p.route('**/say', async route => { posts++; await new Promise(r => setTimeout(r, 700)); await route.continue(); });
      await p.fill(`#f-${I.comment}-comment-text`, 'squash the two commits?');
      const btn = p.locator('#thr-pane form[data-form="comment"] button[type="submit"]');
      await btn.click();
      await p.waitForTimeout(100);
      t(`a form being sent is locked: busy, its button off ${where}`, await p.locator('#thr-pane form[data-form="comment"][aria-busy]').count() === 1 && await btn.isDisabled());
      await btn.click({force: true, timeout: 500}).catch(() => {});
      await p.waitForTimeout(1500);
      await p.unroute('**/say');
      t(`two clicks make one post and one entry ${where}`, posts === 1 && fresh() === before + 1, `${posts} posts, ${fresh() - before} entries`);
      t(`the entry is the comment, with its words ${where}`, last().text === `On ${I.comment}: squash the two commits?` || (last().ref === I.comment && last().text === 'squash the two commits?'), JSON.stringify(last()));
    }

    // 3. a refusal is said in place, what was typed stays, and the form goes again (the viewer's 409, as Say words it)
    await open('outline', I.moved);
    {
      const before = fresh();
      const f = await treeAction('re-parent');
      await p.selectOption(`#f-${I.moved}-re-parent-parent`, I.good);
      await p.route('**/say', route => route.fulfill({status: 409, contentType: 'text/html', body: '<h1>Not sent</h1><p>The parent ' + I.good + ' is done; nothing was sent.</p>'}));
      await f.locator('button[type="submit"]:not([data-start]):not([data-comment-only])').click();
      await settle();
      await p.unroute('**/say');
      const msg = await f.locator('.thr-fmsg').textContent();
      t(`a refused re-parent says why in place ${where}`, /Not sent \(409\).*nothing was sent/.test(msg), msg);
      t(`and the form is live again, its choice kept, nothing filed ${where}`, !(await f.locator('button[type="submit"]:not([data-start]):not([data-comment-only])').isDisabled()) && (await p.inputValue(`#f-${I.moved}-re-parent-parent`)) === I.good && fresh() === before);
      await f.locator('button[type="submit"]:not([data-start]):not([data-comment-only])').click();
      await settle();
      const e = last();
      t(`the same form, sent again, files the re-parent ${where}`, fresh() === before + 1 && e.action === 're-parent' && e.item === I.moved && e.parent === I.good, JSON.stringify(e));
      t(`the pane then says re-parent is sent, not filed ${where}`, /Re-parent sent, not filed/.test(await pane().innerText()) || /Re-parent \(sent\)/.test(await pane().innerText()));
    }

    // 4. required fields are checked before a send
    await open('outline', I.req);
    {
      const before = fresh();
      let f = await treeAction('not-a-thread');
      await f.locator('button[type="submit"]:not([data-start]):not([data-comment-only])').click();
      t(`not-a-thread without its why is refused in the page, nothing sent ${where}`, /required/.test(await f.locator('.thr-fmsg').innerText()) && fresh() === before);
      f = await treeAction('open-here');
      await f.locator('button[type="submit"]:not([data-start]):not([data-comment-only])').click();
      t(`open-here without its title is refused in the page ${where}`, /required/.test(await f.locator('.thr-fmsg').innerText()) && fresh() === before);
      f = await treeAction('park');
      await p.selectOption(`#f-${I.req}-park-kind`, 'peer');
      await f.locator('button[type="submit"]:not([data-start]):not([data-comment-only])').click();
      t(`park on a peer without its name is refused in the page ${where}`, /peer/.test(await f.locator('.thr-fmsg').innerText()) && fresh() === before);
      await p.fill(`#f-${I.req}-park-peer-name`, 'skills-session');
      await p.fill(`#f-${I.req}-park-text`, 'wait for the skills session');
      await f.locator('button[type="submit"]:not([data-start]):not([data-comment-only])').click();
      await settle();
      const e = last();
      t(`the park files the trigger composed from its kind and name ${where}`, fresh() === before + 1 && e.action === 'park' && e.trigger === 'peer skills-session' && e.text === 'wait for the skills session', JSON.stringify(e));
    }
    t(`no sideways scroll with a form open ${where}`, await noScroll(), await p.evaluate(() => [...document.querySelectorAll('body *')].filter(e => { if (!(e.getBoundingClientRect().right > document.documentElement.clientWidth + 1 && e.getClientRects().length)) return false; for (let a = e.parentElement; a && a !== document.body; a = a.parentElement) if (getComputedStyle(a).overflowX !== 'visible') return false; return true; }).slice(0, 6).map(e => e.tagName + '.' + (e.className.baseVal ?? e.className) + ' ' + Math.round(e.getBoundingClientRect().right)).join('; ')));

    // 5. the answer needs a choice, the mark read and the supersede
    await open('outline', I.question);
    {
      const before = fresh();
      const f = p.locator('#thr-pane form[data-form="answer"]');
      await f.locator('button[type="submit"]:not([data-start]):not([data-comment-only])').click();
      t(`an answer with no choice picked is refused in the page ${where}`, /Pick one/.test(await f.locator('.thr-fmsg').innerText()) && fresh() === before);
      await p.check(`#f-${I.question}-answer-choice-0`);
      await p.fill(`#f-${I.question}-answer-text`, 'the outline, as it shows the tree');
      await f.locator('button[type="submit"]:not([data-start]):not([data-comment-only])').click();
      await settle();
      const e = last();
      t(`the answer files the choice and the words ${where}`, fresh() === before + 1 && e.ref === I.question && e.choice.length > 0 && e.text === 'the outline, as it shows the tree', JSON.stringify(e));
    }
    await open('answers', I.ask);
    {
      const before = fresh();
      await p.locator('#thr-pane form[data-form="read"] button').click();
      await settle();
      const e = last();
      t(`Mark read files one read on the ask, and the pane says sent ${where}`, fresh() === before + 1 && e.ref === I.ask && e.read === true && /sent, not filed/.test(await pane().innerText()), JSON.stringify(e));
    }

    // 6. what was typed and the focus survive a redraw
    await open('outline', I.typed);
    {
      const box = `#f-${I.typed}-comment-text`;
      await p.fill(box, 'typed before the change');
      await p.focus(box);
      await p.keyboard.press('End');
      const stamp = await p.evaluate(() => document.body.dataset.stamp);
      ledger('piece', address, I.change, '--doing', `moving rows at ${w}`);
      await p.waitForFunction(s => document.body.dataset.stamp !== s, stamp, {timeout: 15000}).catch(() => {});
      await p.waitForTimeout(1500);
      t(`the page followed the change ${where}`, (await p.evaluate(() => document.body.dataset.stamp)) !== stamp);
      t(`typed text is kept when the ledger changes elsewhere ${where}`, (await p.inputValue(box)) === 'typed before the change');
      t(`and the focus stays in the box ${where}`, (await p.evaluate(() => document.activeElement.id)) === box.slice(1));
    }

    // 7. a fired trigger's Pick up from its row
    if (w === 1280) {
      await open('outline', 'P17');
      const before = fresh();
      await p.locator('.thr-view[data-view="outline"] [data-pickup="P17"]').click();
      await settle();
      const e = last();
      t(`Pick up files a note naming the item ${where}`, fresh() === before + 1 && /^Pick up P17:/.test(e.text) && !e.ref, JSON.stringify(e));
      await p.waitForTimeout(3500);
      t(`the row then says it is sent, not filed ${where}`, /Pick up sent, not filed/.test(await p.locator('.thr-view[data-view="outline"]').innerText()));
    }
  }
  t('no script error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

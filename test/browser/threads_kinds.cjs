// threads_kinds.cjs -- open and keep on a noticed line, acted on on an ask,
// and Withdraw, in a real browser: run by test/browser_run.rb as `node
// threads_kinds.cjs PAGE_URL BROWSER ADDRESS` against the threads fixture with
// the user's asks. At 1280 and at 390 px: a noticed line's pane leads with Open
// and Keep (and Not a thread, Re-parent) as buttons that open their forms; an
// Open files its note, a Keep refuses an empty reason and files a filled one;
// each sent entry shows Withdraw, which removes it from the inbox and puts
// what was typed back in its form; a Withdraw of an entry a session took
// meanwhile is refused with that session named; an answered ask's Acted on
// files and withdraws the same way; no sideways scroll, no page error. At 1280
// px it saves the page with the noticed pane as $SHOTS/p37-noticed-pane.png and with
// a sent entry and its Withdraw as $SHOTS/p37-withdraw.png (tmp/ by default).
// Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const { execFileSync } = require('child_process');
const [page, which, address] = process.argv.slice(2);
const shots = process.env.SHOTS || path.join(__dirname, '../../tmp');

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': kinds: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const ledger = (...args) => execFileSync(path.join(__dirname, '../../bin/ledger'), args, {env: process.env, stdio: ['ignore', 'pipe', 'inherit']}).toString();
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  const settle = () => p.waitForTimeout(300);
  const inbox = () => ledger('inbox', address);
  const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
  const pane = '#thr-pane';
  const form = action => p.locator(`${pane} form[data-action="${action}"]`);
  const sentLine = text => p.locator(`${pane} .thr-sent`, {hasText: text}).first();
  const withdrawBtn = () => p.locator(`${pane} .thr-sent + form.thr-withdraw button`).first();
  const open = async hash => {
    await p.goto(page + hash);
    await p.reload();
    await p.waitForSelector(`${pane} [data-pane]`, {timeout: 20000});
    await settle();
  };
  // a noticed line's code is its row number in the journal, whatever else the journal holds
  await p.goto(page);
  await settle();
  const noticed = await p.evaluate(() => [...document.querySelectorAll('.thr-view[data-view="outline"] .thr-code')].map(c => c.dataset.id).find(id => id[0] === 'Z'));
  // what the page sent that no session has filed, as [id, line] of `ledger inbox`
  const pending = () => [...inbox().matchAll(/^(N\d+) \([^)]*\):?$/gm)].map(m => m[1]);

  for (const [w, h] of [[1280, 900], [390, 844]]) {
    const where = `at ${w} px`;
    await p.setViewportSize({width: w, height: h});
    await open('#outline/' + noticed);

    // the pane leads with the four buttons
    const tree = await p.evaluate(() => [...document.querySelectorAll('#thr-pane [data-section="noticed"] button')].map(x => [x.dataset.tree || x.dataset.noteAction, x.getAttribute('aria-disabled') === 'true']));
    t(`the noticed line's pane has Open, Keep, Not a thread and Re-parent as live buttons ${where}`, JSON.stringify(tree) === JSON.stringify([['open', false], ['keep', false], ['not-a-thread', false], ['re-parent', false]]), JSON.stringify(tree));
    if (w === 1280) await p.screenshot({path: path.join(shots, 'p37-noticed-pane.png')});

    // Open: the note is filed, and taken back
    await p.locator(`${pane} [data-section="noticed"] [data-tree="open"]`).click();
    t(`Open opens its form ${where}`, await form('open').isVisible());
    await form('open').locator('textarea[name="text"]').fill('a piece, after the release');
    await form('open').locator('button[type="submit"]').click();
    await sentLine('Open sent, not filed').waitFor({timeout: 20000});
    let listed = inbox();
    t(`an Open files its note under the line's code ${where}`, new RegExp(`open ${noticed} as a piece or a question`).test(listed) && listed.includes('a piece, after the release'), listed);
    t(`the sent Open shows its Withdraw and no form ${where}`, await withdrawBtn().isVisible() && await form('open').count() === 0);
    if (w === 1280) {
      await p.waitForTimeout(5500);
      await sentLine('Open sent').scrollIntoViewIfNeeded();
      await p.screenshot({path: path.join(shots, 'p37-withdraw.png')});
    }
    await withdrawBtn().click();
    await p.waitForFunction(sel => document.querySelector(sel) && document.querySelector(sel).value === 'a piece, after the release', `${pane} form[data-action="open"] textarea[name="text"]`, {timeout: 20000});
    t(`Withdraw puts the note back in an open form ${where}`, await form('open').isVisible() && await form('open').locator('textarea[name="text"]').inputValue() === 'a piece, after the release');
    t(`Withdraw removed the entry from the inbox ${where}`, pending().length === 0, inbox());

    // Keep: a reason is required, then filed and taken back
    await p.locator(`${pane} [data-section="noticed"] [data-tree="keep"]`).click();
    await p.waitForSelector(`${pane} form[data-action="keep"]`, {state: 'visible'});
    await form('keep').locator('button[type="submit"]').click();
    await settle();
    t(`a Keep without its reason says so and sends nothing ${where}`, /is required/.test(await form('keep').locator('.thr-fmsg').textContent()) && pending().length === 0);
    await form('keep').locator('textarea[name="text"]').fill('it waits for the release');
    await form('keep').locator('button[type="submit"]').click();
    await sentLine('Keep sent, not filed').waitFor({timeout: 20000});
    listed = inbox();
    t(`a Keep files its reason ${where}`, new RegExp(`keep ${noticed} noticed`).test(listed) && listed.includes('it waits for the release') && listed.includes('--keep'), listed);
    await withdrawBtn().click();
    await p.waitForFunction(sel => document.querySelector(sel) && document.querySelector(sel).value === 'it waits for the release', `${pane} form[data-action="keep"] textarea[name="text"]`, {timeout: 20000});
    t(`Withdraw puts the reason back in the keep form ${where}`, await form('keep').locator('textarea[name="text"]').inputValue() === 'it waits for the release' && pending().length === 0);

    // a session takes the entry first: the withdraw is refused, naming it
    await form('keep').locator('button[type="submit"]').click();
    await sentLine('Keep sent, not filed').waitFor({timeout: 20000});
    const id = pending()[0];
    const stale = await p.locator(`${pane} .thr-sent + form.thr-withdraw`).first().evaluate(f => ({action: f.getAttribute('action'), body: new URLSearchParams(new FormData(f)).toString()}));
    ledger('take', address, id);
    const refused = await p.evaluate(async s => {
      const r = await fetch(s.action, {method: 'POST', credentials: 'same-origin', redirect: 'manual', headers: {'Content-Type': 'application/x-www-form-urlencoded'}, body: s.body});
      return {status: r.status, text: await r.text()};
    }, stale);
    t(`a Withdraw of an entry a session took is refused with 409 naming it ${where}`, refused.status === 409 && refused.text.includes(`${id} is already taken by`), `${refused.status} ${refused.text.slice(0, 200)}`);
    const gone = await p.waitForFunction(i => !document.querySelector(`#thr-pane form.thr-withdraw[data-withdraw="${i}"]`), id, {timeout: 20000}).then(() => true, () => false);
    t(`the pane then draws the entry filed, with no Withdraw ${where}`, gone);

    // an answered ask: Acted on
    await open('#answers/U1');
    if (!(await p.locator(`${pane} details[data-key="tree"]`).evaluate(d => d.open))) await p.locator(`${pane} details[data-key="tree"] > summary`).click();
    await p.locator(`${pane} [data-tree="acted-on"]`).click();
    t(`an answered ask's Acted on opens its form ${where}`, await form('acted-on').isVisible());
    await form('acted-on').locator('button[type="submit"]').click();
    await sentLine('Acted on sent, not filed').waitFor({timeout: 20000});
    t(`an Acted on files the ask ${where}`, inbox().includes('U1 was acted on'), inbox());
    await withdrawBtn().click();
    await p.waitForSelector(`${pane} form[data-action="acted-on"]`, {state: 'visible', timeout: 20000});
    t(`Withdraw gives the Acted on form back and the inbox no entry for it ${where}`, !inbox().includes('U1 was acted on'), inbox());
    t(`no sideways scroll ${where}`, await noScroll());
  }
  t('no page error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.log('FAIL ' + which + ': kinds: ' + e.message); process.exit(1); });

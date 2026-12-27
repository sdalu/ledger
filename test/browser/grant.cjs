// grant.cjs -- the standing grant in the band of the ledger's page, in a real
// browser: run by test/browser_run.rb as `node grant.cjs PAGE_URL BROWSER
// ADDRESS` against the ledger of test/support/grant_fixture.rb (the threads
// fixture holding `allow commit,push,merge --until 2999-12-31`). Checks, at
// 1280 and at 390 px: the band names the grant (the whole phrase at 1280, the
// word `auto` at 390, the phrase in its title) with a Revoke button inside the
// window; the band does not scroll sideways; the Revoke posts a `revoke`
// entry (the toast says so, the band then says it is sent, not filed, and
// offers no second one); `ledger inbox` lists it with the command that files
// it, which takes the grant away (no `auto` in the band after a reload). Prints
// one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const path = require('path');
const { execFileSync } = require('child_process');
const [url, which, address] = process.argv.slice(2);
const page = url;

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': grant: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  // no session id: a command here is checked against no transcript, only warned of
  const env = {...process.env, CLAUDE_CODE_SESSION_ID: ''};
  const ledger = (...args) => execFileSync(path.join(__dirname, '../../bin/ledger'), args, {env, stdio: ['ignore', 'pipe', 'ignore']}).toString();
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  const settle = () => p.waitForTimeout(250);
  const open = async () => { await p.goto(page); await p.reload(); await settle(); };
  const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
  const chip = () => p.locator('#thr-band .band-grant');
  const inside = sel => p.evaluate(s => { const e = document.querySelector(s); if (!e) return false; const r = e.getBoundingClientRect(); return r.width > 0 && r.left >= 0 && r.right <= document.documentElement.clientWidth; }, sel);

  for (const [w, h] of [[1280, 900], [390, 844]]) {
    const where = 'at ' + w + ' px';
    await p.setViewportSize({width: w, height: h});
    ledger('allow', address, 'commit,push,merge', '--until', '2999-12-31');
    await open();

    t(`the band names the grant ${where}`, await chip().isVisible(), 'no .band-grant');
    const said = await chip().getAttribute('title');
    t(`its title says what it lets through ${where}`, said === 'auto: commit, push, merge until 2999-12-31', String(said));
    const text = (await chip().innerText()).replace(/\s+/g, ' ');
    t(`the band shows ${w >= 700 ? 'the whole phrase' : 'the word auto'} ${where}`, w >= 700 ? text.startsWith('auto: commit, push, merge until 2999-12-31') : text.startsWith('auto'), text);
    t(`the Revoke button is inside the window ${where}`, await inside('#thr-band [data-revoke]'));
    t(`the band does not scroll sideways ${where}`, await noScroll());
    t(`the band keeps its height under 4.5rem ${where}`, await p.evaluate(() => document.getElementById('thr-band').getBoundingClientRect().height <= 4.5 * parseFloat(getComputedStyle(document.documentElement).fontSize) + 1));

    await p.locator('#thr-band [data-revoke]').click();
    await p.waitForSelector('#thr-toast:not([hidden])');
    const toast = await p.locator('#thr-toast').innerText();
    t(`the toast says the Revoke is sent ${where}`, /Revoke sent/.test(toast), toast);
    let sent = true;
    try { await p.waitForSelector('#thr-band .band-grant .thr-sent-tag', {timeout: 8000}); } catch (e) { sent = false; }
    if (!sent) { await p.reload(); await settle(); sent = await p.locator('#thr-band .band-grant .thr-sent-tag').count() > 0; }
    t(`the band then says the Revoke is sent, not filed ${where}`, sent);
    t(`and offers no second Revoke ${where}`, await p.locator('#thr-band [data-revoke]').count() === 0);

    const listed = ledger('inbox', address);
    const number = /N(\d+)[^\n]*revoke the standing grant/.exec(listed)?.[1] || /revoke the standing grant[\s\S]*?--take N(\d+)/.exec(listed)?.[1];
    t(`the inbox lists the Revoke with the command that files it ${where}`, !!number && /allow PATH --revoke --take N\d+/.test(listed), listed);
    ledger('allow', address, '--revoke', '--take', 'N' + number);
    await open();
    t(`the grant is gone from the band once filed ${where}`, await chip().count() === 0);
  }

  t('no script error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

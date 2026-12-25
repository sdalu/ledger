// send_all.cjs -- the group form's send in a real browser: run by
// test/browser_run.rb as `node send_all.cjs PAGE_URL BROWSER ADDRESS`
// against the six pieces of test/support/groups_fixture.rb, at the width
// in $WIDTH (1280 by default). A refused send (P5, of the second group,
// already has a word sent from another page and not yet filed) says why by
// the form with a Retry, the page and its path kept and nothing navigated;
// a send that lands is drawn from the answer without a reload, its buttons
// held while it is out, and the pieces it covers show as sent. Prints one
// ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [url, which] = process.argv.slice(2);
const width = Number(process.env.WIDTH || 1280);

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ' ' + width + ': ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width, height: 900}});
  // the page is kept as it is drawn: no change pushed to it, so that a
  // word sent from the other page below is not drawn in before the click
  await p.route(/\/(events|stamp)\b/, r => r.abort());
  await p.goto(url);
  await p.evaluate(() => { window.noReload = true; });
  const waiting = () => p.evaluate(() => [...document.querySelectorAll('section.waiting .entries > li[id]')].map(l => l.id.replace(/^p-/, '')));
  const state = () => p.evaluate(() => ({
    noReload: window.noReload === true,
    path: location.pathname,
    overflow: document.documentElement.scrollWidth > innerWidth,
    refused: document.querySelector('.give-all-refused')?.textContent.trim() || null,
  }));
  const first = p.locator('section.waiting form.give-all').first();
  const second = p.locator('section.waiting form.give-all').nth(1);

  // the user's own word for P5, sent from another page of the session
  const other = await p.context().newPage();
  await other.goto(url);
  await other.locator('#p-P5 button[name="word"][value="start"]').click();
  await other.waitForSelector('#p-P5.is-collapsed');
  await other.close();

  // a draft typed on a card of the refused group must survive the refusal
  const box = p.locator('#p-P6 textarea[name="text"]').first();
  const draft = await box.count() ? 'a draft kept' : null;
  // the box sits in a closed fold: set as the page's own script reads it
  if (draft) await box.evaluate((el, v) => { el.value = v; el.dispatchEvent(new Event('input', {bubbles: true})); }, draft);

  await second.locator('summary').click();
  await second.locator('.a-send').click();
  await p.waitForSelector('.give-all-refused');
  let s = await state();
  t('a refused send says why by the form, with a Retry', /P5/.test(s.refused || '') && /already have a word/.test(s.refused)
    && await second.locator('.give-all-refused button.a-retry').count() === 1, JSON.stringify(s));
  t('a refused send leaves the page where it was', s.noReload && !/say-all$/.test(s.path) && !s.overflow, JSON.stringify(s));
  t('a refused send keeps the pieces waiting and the form usable', (await waiting()).includes('P4')
    && await second.locator('.a-send').isEnabled() && /^Send all 3 words$/.test((await second.locator('.a-send').textContent()).trim()));
  if (draft) t('a refused send keeps a draft typed on the page', await box.inputValue() === draft);
  await second.locator('button.a-retry').click();
  await p.waitForSelector('.give-all-refused');
  s = await state();
  t('Retry sends again and the refusal shows again in place', /P5/.test(s.refused || '') && s.noReload && !/say-all$/.test(s.path), JSON.stringify(s));

  // the first group lands: held while out, drawn from the answer
  await p.route(/\/say-all$/, async r => { await new Promise(done => setTimeout(done, 700)); await r.continue(); });
  await first.locator('summary').click();
  await first.locator('.a-send').click();
  const held = await p.evaluate(() => {
    const send = document.querySelector('form.give-all .a-send[aria-busy="true"]');
    return !!send && send.disabled && /Sending/.test(send.textContent) && [...send.closest('form').querySelectorAll('button')].every(x => x.disabled);
  });
  t('while a send is out its buttons are held and the pressed one says Sending', held);
  await p.waitForFunction(() => !document.querySelector('section.waiting #p-P1'), null, {timeout: 8000}).catch(() => {});
  s = await state();
  const left = await waiting();
  const marked = await p.evaluate(() => ['P1', 'P2', 'P3'].map(id => !!document.querySelector('#p-' + id + ' .sent, #p-' + id + ' .sent-line')));
  t('a send that lands is drawn without navigation', s.noReload && !/say-all$/.test(s.path) && !s.overflow, JSON.stringify(s));
  t('it marks the pieces it covers sent, and only those leave the waiting', marked.every(Boolean)
    && ['P1', 'P2', 'P3'].every(id => !left.includes(id)) && ['P4', 'P6'].every(id => left.includes(id)), JSON.stringify({marked, left}));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });

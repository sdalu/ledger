// groups.cjs -- the group buttons in a real browser: run by
// test/browser_run.rb as `node groups.cjs PAGE_URL BROWSER` against the
// six pieces of test/support/groups_fixture.rb (P1 to P3 await commit and
// merge, P4 to P6 their start). Both groups show a form, and the click on
// one asks first (a confirmation in the page, nothing sent by the first click), and the confirm sends its word to each piece of that group only. Prints one ok/FAIL
// line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const { execFileSync } = require('child_process');
const path = require('path');
const [url, which, address] = process.argv.slice(2);

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  await p.goto(url);
  const forms = () => p.evaluate(() => [...document.querySelectorAll('section.waiting form.give-all')].map(f => ({
    visible: f.checkVisibility() && f.getBoundingClientRect().height > 0,
    button: f.querySelector('summary').textContent.trim(), sum: f.querySelector('.give-all-sum').textContent.trim(), line: [...f.querySelectorAll('.give-all-refs a.id-link')].map(a => a.textContent.trim()).join(' '),
    refs: f.querySelector('[name=refs]').value })));
  const before = await forms();
  t('each says its counts, highest step and work risk, and no irreversible piece',
    before.length === 2 && before[0].sum === '3 pieces, 6 words highest step risk 2/10 highest work risk 7/10'
    && before[1].sum === '3 pieces, 3 words highest step risk 0/10 highest work risk 2/10', JSON.stringify(before.map(f => f.sum)));
  t('two group forms are visible', before.length === 2 && before.every(f => f.visible), JSON.stringify(before));
  t('each names its words and its pieces', before.length === 2 && /^Commit \+ Merge all 3$/.test(before[0].button)
    && before[0].line === 'P1 P2 P3' && /^Start all 3$/.test(before[1].button) && before[1].line === 'P4 P5 P6',
    JSON.stringify(before));
  const waiting = () => p.evaluate(() => [...document.querySelectorAll('section.waiting .entries > li[id]')].map(l => l.id.replace(/^p-/, '')));
  t('six pieces wait', (await waiting()).length === 6);
  // a word sent on P1's card: group A's form is drawn again without a reload, group B's is the same element
  await p.evaluate(() => { document.querySelectorAll('form.give-all')[1].mark = 'b'; window.noReload = true; });
  await p.locator('#p-P1 button[name="word"][value="commit"]').click();
  await p.waitForSelector('#p-P1.is-collapsed');
  await p.waitForFunction(() => document.querySelectorAll('form.give-all')[0]?.querySelector('[name=refs]').value === 'P2 P3', null, {timeout: 5000})
    .catch(() => {});
  const after = await p.evaluate(() => ({ noReload: window.noReload === true,
    refs: [...document.querySelectorAll('form.give-all')].map(f => f.querySelector('[name=refs]').value),
    first: [...document.querySelectorAll('form.give-all:first-of-type .give-all-refs a.id-link')].map(a => a.textContent.trim()).join(' '),
    button: document.querySelector('form.give-all summary')?.textContent.trim(),
    marked: document.querySelectorAll('form.give-all')[1]?.mark }));
  t('a word on one card redraws its group form, not the other, without a reload',
    after.noReload && after.refs.join('|') === 'P2 P3|P4 P5 P6' && /^Commit \+ Merge all 2$/.test(after.button) && after.marked === 'b',
    JSON.stringify(after));
  // a group's chip: its tooltip on hover tells the piece, a click goes to its card
  const chip = p.locator('form.give-all').nth(1).locator('.give-all-refs a.id-link').first();
  // the tip shows on hover after the engine's own delay, longer in Firefox at times: wait for it, bounded;
  // the word sent above redraws the group forms, and a redraw landing after the hover replaces the
  // hovered chip with one the pointer never entered, so the hover is made again, three times at most
  for (let i = 0; i < 3; i++) {
    if (i) await p.mouse.move(0, 0);
    await chip.hover();
    const shown = await p.waitForFunction(() => document.querySelectorAll('form.give-all')[1]
      .querySelector('.give-all-refs a.id-link')?.nextElementSibling?.checkVisibility(), null, {timeout: 3000})
      .then(() => true, () => false);
    if (shown) break;
  }
  const tipShown = await p.evaluate(() => {
    const a = document.querySelectorAll('form.give-all')[1].querySelector('.give-all-refs a.id-link');
    const tip = a.nextElementSibling;
    return !!tip && tip.matches('.tip') && tip.checkVisibility() && /^fix the /.test(tip.textContent) && /plan: /.test(tip.textContent);
  });
  t('hovering a group chip shows the piece\'s title and plan', tipShown);
  await chip.click();
  await p.waitForTimeout(800);
  t('a click on a group chip lands on its card', await p.evaluate(() => {
    const li = document.getElementById('p-P4'), r = li.getBoundingClientRect();
    return location.hash === '#p-P4' && !li.hidden && r.top < innerHeight && r.bottom > 0;
  }));
  // the first click only asks: the confirmation opens with the focus on its send button, and nothing is sent
  const inbox = () => execFileSync(path.join(__dirname, '../../bin/ledger'), ['inbox', address], {env: process.env, encoding: 'utf8'}).trim();
  const group = p.locator('form.give-all').nth(1);
  const entries = inbox();
  await group.locator('summary').click();
  const asked = await p.evaluate(() => {
    const f = document.querySelectorAll('form.give-all')[1], d = f.querySelector('details');
    const send = f.querySelector('.a-send'), r = send.getBoundingClientRect();
    return { open: d.open, focus: document.activeElement === send, shown: send.checkVisibility() && r.height > 0,
      label: send.textContent.trim(), cancel: !f.querySelector('.a-cancel').hidden };
  });
  t('the first click opens a confirmation with the focus on its send button',
    asked.open && asked.focus && asked.shown && asked.label === 'Send all 3 words' && asked.cancel, JSON.stringify(asked));
  t('the first click sent nothing', inbox() === entries && (await waiting()).includes('P4'), inbox());
  await p.keyboard.press('Escape');
  const closed = await p.evaluate(() => { const d = document.querySelectorAll('form.give-all')[1].querySelector('details'); return d.open === false && document.activeElement === d.querySelector('summary'); });
  t('Escape closes the confirmation and returns the focus to its button', closed);
  await group.locator('summary').click();
  await group.locator('.a-cancel').click();
  const cancelled = await p.evaluate(() => { const d = document.querySelectorAll('form.give-all')[1].querySelector('details'); return d.open === false && document.activeElement === d.querySelector('summary'); });
  t('Cancel closes it too, and nothing was sent', cancelled && inbox() === entries);
  await group.locator('summary').click();
  await p.evaluate(() => { window.noReload = true; });
  await group.locator('.a-send').click();
  await p.waitForFunction(() => !document.querySelector('section.waiting #p-P4'), null, {timeout: 8000}).catch(() => {});
  const left = await waiting();
  t('the click sent a word to each piece of its group only, without a reload', ['P2', 'P3'].every(id => left.includes(id))
    && ['P1', 'P4', 'P5', 'P6'].every(id => !left.includes(id)) && await p.evaluate(() => window.noReload === true), JSON.stringify(left));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });

// moved.cjs -- what the cards page handed to the pane, the band and the
// Record tab, in a real browser: run by test/browser_run.rb as `node
// moved.cjs PAGE_URL BROWSER` against the ledger of test/support/
// moved_fixture.rb. At 1280 px each feature is used and sent: the order and
// the risk filter of Waiting on you, what a piece builds (Record tab, a line
// of its evidence), the delegate in Where it stands, the request for a
// picture in the Pictures fold, the comment under an option, and the tray
// (Stage on two forms, "N staged" in the band, Send all behind a confirm). At
// 390 px, on a page of its own, each is drawn and used as far as the browser
// goes without writing, and nothing scrolls sideways. $MOVED_SHOT names a
// directory to save PNGs in. Prints one ok/FAIL line per check; exit 1 on
// any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [url, which] = process.argv.slice(2);

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': moved: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const errors = [];
  const open = async width => {
    const p = await b.newPage({viewport: {width, height: width > 600 ? 900 : 844}});
    p.on('pageerror', e => errors.push(String(e)));
    return p;
  };
  const RISK = {O1: 3, O2: 9, P1: 2, P2: 6};

  const run = async (p, width) => {
    const w = ' at ' + width + ' px';
    const settle = () => p.waitForTimeout(300);
    const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
    const shot = async name => { if (process.env.MOVED_SHOT) await p.screenshot({path: `${process.env.MOVED_SHOT}/moved-${name}-${width}-${which}.png`}); };
    const select = async (id, view = 'outline') => {
      await p.goto(url + '#' + view + '/' + id);
      await p.locator(`[data-pane-body] [data-pane="${id}"]`).waitFor();
      await settle();
    };
    const toast = async re => { await p.waitForFunction(r => new RegExp(r).test(document.getElementById('thr-toast')?.textContent || '') && !document.getElementById('thr-toast').hidden, re.source); };
    const inside = async (sel, within) => p.locator(sel).first().evaluate((e, within) => { const r = e.getBoundingClientRect(), c = document.querySelector(within).getBoundingClientRect(); return r.left >= c.left - 1 && r.right <= c.right + 1; }, within);
    const panel = () => p.locator('#thr-wpanel');
    const owed = () => p.$$eval('#thr-wpanel ul:first-of-type > li:not([hidden]) a[data-pick]', as => as.map(a => a.dataset.pick));
    const sorted = ids => ids.map(i => RISK[i]).every((r, k, l) => k === 0 || l[k - 1] >= r);
    const wide = width > 600;

    // the order and the risk filter of Waiting on you, in the band's panel
    await select('O1');
    await p.locator('#thr-wait').click();
    await panel().waitFor();
    const oldest = await owed();
    t('the panel lists what waits, the oldest wait first' + w, oldest.includes('O1') && oldest.includes('O2') && oldest.indexOf('O1') < oldest.indexOf('O2'), oldest.join(' '));
    t('the order and the filter are there' + w, await panel().locator('input[name="waits-order"]').count() === 2 && await panel().locator('input[name="waits-show"]').count() === 3);
    await panel().locator('input[name="waits-order"][value="risk"]').check();
    const risky = (await owed()).filter(i => i in RISK);
    t('highest risk first' + w, risky.length >= 3 && sorted(risky), risky.join(' '));
    await panel().locator('input[name="waits-show"][value="7"]').check();
    t('risk 7+ keeps O2 and says what it hid' + w, (await owed()).join(' ') === 'O2' && /\d+ hidden by the risk filter/.test(await panel().locator('p[data-waits-x]').textContent()), (await owed()).join(' '));
    await shot('waits');
    await panel().getByRole('button', {name: 'Show all'}).click();
    t('Show all brings them back' + w, (await owed()).length >= 3 && await panel().locator('p[data-waits-x]').count() === 0);
    await p.locator('input[name="waits-order"][value="oldest"]').check();
    t('no sideways scroll with the panel open' + w, await noScroll());
    await p.keyboard.press('Escape');

    // what a piece builds: a line of its evidence, a fold of the Record tab
    await select('P3');
    const evidence = p.locator('[data-pane-body] section[data-section="evidence"]');
    t('a piece says what it builds in its evidence' + w, /Builds\s+O1 open/.test((await evidence.textContent()).replace(/\s+/g, ' ')) && await evidence.locator('a.code[data-code="O1"]').count() === 1);
    await p.goto(url + '#record');
    await p.locator('.thr-view[data-view="record"] details[id$="builds"]').waitFor();
    const builds = p.locator('.thr-view[data-view="record"] details[id$="builds"]');
    t('the Record tab has a Builds fold naming the piece and its question' + w, /Builds \(1\)/.test(await builds.locator('summary').textContent()) && /write the lexer/.test(await builds.textContent()) && /builds O1 open/.test(await builds.textContent()));
    t('no sideways scroll on the Record tab' + w, await noScroll());

    // the delegate under Where it stands, beside the route
    await select('P4');
    const facts = p.locator('[data-pane-body] section[data-section="stands"] dl.thr-facts');
    const names = await facts.locator('dt').allTextContents();
    t('the delegate is a line of Where it stands, after the route' + w, names.includes('Delegate') && names.indexOf('Route') < names.indexOf('Delegate'), names.join(' '));
    t('it says its last call' + w, /at work: last call Edit/.test(await facts.locator('dt:text("Delegate") + dd').textContent()));

    // the request for a picture, in the Pictures fold
    const target = wide ? 'P5' : 'O2';
    await select(target);
    const pics = p.locator('[data-pane-body] details[data-key="pics"]');
    t('an item with no picture has the request in its Pictures fold' + w, await pics.count() === 1 && /Pictures \(0\)/.test(await pics.locator('summary').textContent()) && !(await pics.evaluate(e => e.open)));
    await pics.locator('summary').click();
    t('it offers the five kinds' + w, await pics.locator('input[name="picture"]').count() === 5);
    t('its form stays inside the pane' + w, await inside('[data-pane-body] details[data-key="pics"] textarea', '#thr-pane') && await noScroll());
    await shot('picture');
    if (wide) {
      await pics.locator('textarea[name="text"]').fill('the token table');
      await pics.locator('button[type="submit"]').click();
      await toast(/Sent to the ledger's inbox: picture/);
      await p.waitForFunction(() => /picture asked: N\d+/.test(document.querySelector('[data-pane-body] details[data-key="pics"]')?.textContent || ''));
      t('the fold then says it was asked and offers no second' + w, await pics.locator('form[data-form="picture"]').count() === 0 && /not read by the session yet/.test(await pics.textContent()));
    }

    // a comment under each option, the one an option asks for, and the comments sent alone
    await select('O1');
    const answer = p.locator('[data-pane-body] form[data-form="answer"]');
    t('each option has a comment box under it' + w, await answer.locator('details.thr-note').count() === 2);
    await answer.locator('details.thr-note summary').first().click();
    t('a click on the summary opens the box' + w, await answer.locator('details.thr-note').first().evaluate(d => d.open) && await answer.locator('textarea[name^="note:A"]').isVisible());
    // the box just opened: Firefox may still be laying the details out, so wait for the layout, then judge it
    const boxIn = () => { const e = document.querySelector('[data-pane-body] form[data-form="answer"] textarea[name^="note:A"]'), c = document.querySelector('#thr-pane'); if (!e || !c) return false; const r = e.getBoundingClientRect(), k = c.getBoundingClientRect(); return r.left >= k.left - 1 && r.right <= k.right + 1 && document.documentElement.scrollWidth <= document.documentElement.clientWidth; };
    await p.waitForFunction(boxIn, null, {timeout: 2000}).catch(() => null);
    t('the box stays inside the pane' + w, await inside('[data-pane-body] form[data-form="answer"] textarea[name^="note:A"]', '#thr-pane') && await noScroll());
    await shot('options');
    await answer.locator('input[name="choice"][value^="B ="]').check();
    await answer.locator('button.is-primary').click();
    t('a pick that asks for its comment is not sent without it' + w, /needs its comment/.test(await answer.locator('.thr-fmsg').textContent()) && await answer.locator('.thr-fmsg').isVisible());
    if (wide) {
      await answer.locator('textarea[name^="note:A"]').fill('cheaper?');
      await answer.locator('button[data-comment-only]').click();
      await toast(/Sent to the ledger's inbox: answer/);
      await p.waitForFunction(() => /not filed/.test(document.getElementById('thr-band').textContent), null, {timeout: 10000}).catch(() => null);
      t('the comments go alone, as a comment on the question' + w, await p.locator('#thr-band').textContent().then(x => /not filed/.test(x)));
    }

    // the tray: Stage beside Send, "N staged" in the band, Send all behind a confirm
    const stageOn = wide ? ['P1', 'P5'] : ['O2'];
    for (const id of stageOn) {
      await select(id);
      const form = p.locator(`[data-pane-body] form[data-form="${id === 'P1' ? 'word' : 'comment'}"]`).first();
      const stage = form.locator('button[data-stage]');
      t(id + ' has a second button, Stage' + w, await stage.isVisible());
      if (id !== 'P1') await form.locator('textarea').fill('squash them with the lexer');
      await stage.click();
      await toast(/staged/);
      t(id + ' is staged: its form is replaced by a line with a Remove' + w, await p.locator('[data-pane-body] .thr-staged-line').count() === 1 && await form.isHidden());
    }
    const flag = p.locator('#thr-band .thr-flag.is-staged');
    t('the band says how many are staged' + w, (await flag.textContent()).trim() === stageOn.length + ' staged');
    await flag.click();
    const staged = p.locator('#thr-wpanel .thr-staged');
    t('its panel lists them with Send all (n)' + w, await staged.locator('li').count() === stageOn.length && await staged.getByRole('button', {name: `Send all (${stageOn.length})`}).isVisible());
    t('the panel stays inside the window' + w, await noScroll() && await inside('#thr-wpanel .thr-staged', 'body'));
    await shot('staged');
    await staged.getByRole('button', {name: /Send all/}).click();
    t('Send all asks for a confirm first' + w, /Send \d+ staged items?\?/.test(await staged.textContent()) && await staged.getByRole('button', {name: 'Confirm'}).isVisible());
    await staged.getByRole('button', {name: 'Cancel'}).click();
    t('Cancel keeps the tray' + w, await staged.locator('li').count() === stageOn.length);
    if (wide) {
      await staged.getByRole('button', {name: /Send all/}).click();
      await staged.getByRole('button', {name: 'Confirm'}).click();
      await toast(/staged items? sent to the ledger's inbox/);
      await p.waitForFunction(() => !document.querySelector('#thr-band .thr-flag.is-staged'));
      t('Send all files them and empties the tray' + w, await p.locator('#thr-band .thr-flag.is-staged').count() === 0);
      await select('P1');
      t('the word shows as sent, not filed' + w, /sent, not filed/.test(await p.locator('[data-pane-body] [data-section="approval"]').textContent()));
    } else {
      await staged.locator('li button').first().click();
      t('Remove takes one out' + w, await p.locator('#thr-band .thr-flag.is-staged').count() === 0);
    }
    // one word for several pieces: a block at the head of the panel, Send all behind a confirm
    await select('O1');
    if (!(await p.locator('#thr-wpanel').isVisible())) await p.locator('#thr-wait').click();
    const group = p.locator('#thr-wpanel .thr-group').filter({hasText: /deploy/i});
    t('a set of pieces awaiting the same word has its block in the panel' + w, await group.count() === 1 && /2 await the same words/.test(await group.textContent()));
    t('it says what sending does' + w, /2 pieces, 2 words/.test(await group.textContent()));
    await group.getByRole('button', {name: /Send all 2 words/}).click();
    t('Send all asks for a confirm' + w, /Send 2 words to 2 pieces\?/.test(await group.textContent()));
    await group.getByRole('button', {name: 'Cancel'}).click();
    t('Cancel sends nothing' + w, await group.getByRole('button', {name: /Send all 2 words/}).isVisible());
    t('the panel stays inside the window' + w, await noScroll() && await inside('#thr-wpanel .thr-group', 'body'));
    await shot('group');
    if (wide) {
      await group.getByRole('button', {name: /Send all 2 words/}).click();
      await group.getByRole('button', {name: 'Confirm'}).click();
      await toast(/2 words sent to 2 pieces/);
      await p.waitForFunction(() => !/deploy/i.test(document.querySelector('#thr-wpanel')?.textContent.match(/await the same words[^.]*/)?.[0] || ''));
      t('the words are filed as sent and the group is gone' + w, await p.locator('#thr-wpanel .thr-group').filter({hasText: /deploy/i}).count() === 0);
    }
    await p.keyboard.press('Escape');

    // Answer and start: a second button on the answer form of the question a piece builds
    await select('O1');
    const both = p.locator('[data-pane-body] form[data-form="answer"] button[data-start="P3"]');
    t('the answer form offers Answer and start' + w, await both.isVisible() && /Answer and start P3/.test(await both.textContent()));
    if (wide) {
      await p.locator('[data-pane-body] form[data-form="answer"] input[name="choice"][value^="A ="]').check();
      await both.click();
      await toast(/Start of P3 sent/);
      await select('P3');
      t('the answer and the start are both sent' + w, /sent, not filed/.test(await p.locator('[data-pane-body] [data-section="approval"]').textContent()));
    }
    t('no sideways scroll at the end' + w, await noScroll());
  };

  // the narrow page first: it writes nothing, so the wide one finds the ledger as made
  const q = await open(390);
  await run(q, 390);
  const p = await open(1280);
  await run(p, 1280);
  t('no page error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

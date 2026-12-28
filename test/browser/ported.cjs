// ported.cjs -- what the old ledger page's own browser checks looked at, on
// the merged page: run by test/browser_run.rb as `node ported.cjs PAGE_URL
// BROWSER LEDGER` against the ledger of test/support/ported_fixture.rb. At
// 390 px and at 1280 px, in this order (the wide page writes, the narrow
// one does not): long texts (a long title and an unbroken word wrap in the
// pane and on the row, nothing scrolls sideways), the choices of a question
// (each option drawn with its meaning, the recommended one marked), the
// gates, the ties, the risk meter and the moved recommendation in the pane.
// At 1280 px more: an answer sent (the row and the band carry the sent
// mark), a comment sent, filed by a session and shown back, and a change
// made elsewhere that redraws in place while a draft and the focus stay.
// Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const {execFileSync} = require('child_process');
const path = require('path');
const [url, which, address] = process.argv.slice(2);

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': ported: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const run = (word, ...args) => execFileSync(path.join(__dirname, '../../bin/ledger'), [word, address, ...args], {env: process.env, encoding: 'utf8'});
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const errors = [];

  const pass = async width => {
    const wide = width > 600, w = ' at ' + width + ' px';
    const p = await b.newPage({viewport: {width, height: wide ? 900 : 844}});
    p.on('pageerror', e => errors.push(String(e)));
    const settle = () => p.waitForTimeout(300);
    const noScroll = () => p.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
    const select = async id => {
      await p.goto(url + '#outline/' + id);
      await p.locator(`[data-pane-body] [data-pane="${id}"]`).waitFor();
      await settle();
    };
    const toast = async re => { await p.waitForFunction(r => new RegExp(r).test(document.getElementById('thr-toast')?.textContent || '') && !document.getElementById('thr-toast').hidden, re.source); };
    const pane = id => p.locator(`[data-pane-body] [data-pane="${id}"]`);
    const facts = async name => (await p.locator(`[data-pane-body] section[data-section="stands"] dt:text-is("${name}") + dd`).first().innerHTML().catch(() => ''));

    // long texts: wrapped, not cut, and the page does not scroll sideways
    await select('O1');
    const head = pane('O1').locator('h2');
    t('a long title wraps in the pane, none of it cut' + w, await head.evaluate(h => h.scrollWidth <= h.clientWidth) && /wrapping$/.test((await head.textContent()).trim()));
    const prose = pane('O1').locator('.thr-prose', {hasText: 'xxxxxxxxxx'}).first();
    t('an unbroken word wraps inside its paragraph' + w, await prose.evaluate(e => e.scrollWidth <= e.clientWidth));
    t('and does not push the pane wider' + w, await p.locator('#thr-pane').evaluate(e => e.scrollWidth <= e.clientWidth) && await noScroll());
    await select('P3');
    const rowTitle = p.locator('.thr-view:visible .thr-node .thr-ttl', {hasText: 'a title that runs on'}).first();
    t('a long title stays inside its row' + w, await rowTitle.evaluate(e => { const n = e.closest('.thr-node'); return n.scrollWidth <= n.clientWidth + 1; }));
    t('no sideways scroll with long texts' + w, await noScroll());

    // the choices of a question: each option and what it does, the recommended one marked, the moved recommendation said
    await select('O1');
    const choices = pane('O1').locator('form[data-form="answer"] label.thr-choice');
    t('the options are drawn, one radio each' + w, await choices.count() === 3 && await pane('O1').locator('input[name="choice"]').count() === 3);
    t('each option says what it does' + w, /fast and cheap/.test(await choices.nth(0).textContent()) && /all week/.test(await choices.nth(1).textContent()));
    t('only the recommended option is marked' + w, await pane('O1').locator('.thr-mtag:text-is("recommended")').count() === 1 && /recommended/.test(await choices.nth(1).textContent()));
    const moved = pane('O1').locator('.rec-moved');
    t('the moved recommendation says its pick and reason' + w, /moved from\s*A/.test(await moved.textContent()) && /gone/.test(await moved.textContent()));

    // gates, ties, the risk meter
    await select('P1');
    const gates = pane('P1').locator('section[data-section="change"] .gate');
    t('the gates are chips coloured by state' + w, await gates.filter({has: p.locator('xpath=self::*')}).count() >= 0 && await pane('P1').locator('.gate.is-passed').count() === 1 && await pane('P1').locator('.gate.is-failed').count() === 1);
    t('the last failure says its detail' + w, /2 failures/.test(await pane('P1').locator('.gate-failure').textContent()));
    t('the risk is a meter and a number' + w, await pane('P1').locator('.raid .meter').count() === 1 && /work 7\/10/.test(await pane('P1').locator('.raid').textContent()));
    t('what waits on it is a tie' + w, /needed by/.test(await pane('P1').locator('.ties').textContent()));
    await select('P2');
    t('what it waits for is a tie that selects that piece' + w, await pane('P2').locator('.ties a.code[data-code="P1"]').count() === 1);
    t('no sideways scroll in the pane' + w, await noScroll() && await p.locator('#thr-pane').evaluate(e => e.scrollWidth <= e.clientWidth));
    if (process.env.PORTED_SHOT) await p.screenshot({path: `${process.env.PORTED_SHOT}/ported-${width}-${which}.png`});

    if (wide) {
      // an answer sent: the sent mark on the row and in the band
      await select('O1');
      await pane('O1').locator('input[name="choice"][value^="C ="]').check();
      await pane('O1').locator('form[data-form="answer"] button.is-primary').click();
      await toast(/Sent to the ledger's inbox: answer/);
      await p.waitForFunction(() => /not filed/.test(document.getElementById('thr-band').textContent));
      t('the band counts what was sent and not filed' + w, /▲ 1/.test(await p.locator('#thr-band').textContent()));
      t('the row of the question carries the sent mark' + w, await p.locator('.thr-view:visible .thr-sentmark').count() >= 1);
      t('its pane says the answer was sent, not filed' + w, /Answer sent, not filed/.test(await pane('O1').textContent()));

      // a comment sent, filed by a session, shown back
      await select('P2');
      await pane('P2').locator('form[data-form="comment"] textarea').fill('start with the tokens');
      await pane('P2').locator('form[data-form="comment"] button[type="submit"]').click();
      await toast(/Sent to the ledger's inbox: comment/);
      await p.waitForFunction(() => /Comment sent, not filed \(N\d+\)/.test(document.querySelector('[data-pane-body]')?.textContent || ''), null, {timeout: 10000}).catch(() => null);
      t('the comment is sent, not filed' + w, /Comment sent, not filed \(N2\)/.test(await pane('P2').textContent()), (await pane('P2').textContent()).replace(/\s+/g, ' ').slice(0, 300));
      run('answer', 'O1', '--decision', '"C = neither" — it is enough', '--take', 'N1,N2');
      await p.waitForFunction(() => !/Comment sent, not filed/.test(document.querySelector('[data-pane-body]')?.textContent || ''), null, {timeout: 15000});
      t('once filed, the pane no longer says sent and the entry is shown back' + w, !/sent, not filed \(N2\)/.test(await pane('P2').textContent()));

      // a change made elsewhere redraws in place; a draft and the focus stay
      await select('P3');
      const draft = pane('P3').locator('form[data-form="comment"] textarea');
      await draft.fill('half a thought');
      await draft.focus();
      run('piece', 'P1', '--title', 'write the lexer, renamed');
      await p.waitForFunction(() => /renamed/.test(document.querySelector('.thr-stage')?.textContent || ''), null, {timeout: 15000});
      t('a change made elsewhere is drawn in place' + w, true);
      t('the draft is still there' + w, await draft.inputValue() === 'half a thought');
      // the pane is redrawn after the tree, its draft a new node focused in the same task: wait for that, not the old node
      const kept = () => { const a = document.activeElement; return a?.matches('form[data-form="comment"] textarea') && a.value === 'half a thought'; };
      t('and the focus is still in it' + w, await p.waitForFunction(kept, null, {timeout: 2000}).then(() => true, () => false));
    }
    await p.close();
  };

  await pass(390);
  await pass(1280);
  t('no page error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})();

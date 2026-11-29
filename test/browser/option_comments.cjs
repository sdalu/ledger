// option_comments.cjs -- picking, unpicking and commenting on the options
// of a question, in a real browser: run by test/browser_run.rb as
// `node option_comments.cjs PAGE_URL BROWSER` against the ledger of
// test/support/choices_fixture.rb (O1 with options A, B, C). Native
// radios; a click on the picked one (the radio or its label) clears it,
// Space on it does not; Clear choice shows while a pick is made, clears
// it, puts the focus on the first radio and says "Choice cleared"; with
// nothing picked and a comment written Send answer reads Send comments
// and files the comments, option comments with them, as a comment on the
// question; with nothing written it is disabled; a comment on an option
// that is not the pick is flagged, nothing is when nothing is picked.
// Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [url, which] = process.argv.slice(2);

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  await p.goto(url);
  const radio = i => p.locator('#q-O1 input[name="choice"]').nth(i);
  const label = i => p.locator('#q-O1 .choice label').nth(i);
  const submit = p.locator('#q-O1 > form.say > .actions > button[type="submit"]:not(.a-comment-only)');
  const clear = p.locator('#q-O1 button.a-clear-choice');
  const status = p.locator('#q-O1 .say-status');
  const note = i => p.locator('#q-O1 .choice').nth(i).locator('textarea');
  const warn = i => p.locator('#q-O1 .choice').nth(i).locator('.comment-unchosen');
  const text = async l => ((await l.textContent()) || '').trim();
  const picked = () => p.evaluate(() => [...document.querySelectorAll('#q-O1 input[name="choice"]')].findIndex(r => r.checked));

  t('nothing picked, nothing written: Send answer is disabled and Clear choice is hidden',
    await submit.isDisabled() && await clear.isHidden());
  // U14: the disabled Send says, under it, what enables it
  const hint = p.locator('#q-O1 > form.say > .send-hint');
  const hintId = async () => hint.getAttribute('id');
  const sendBox = () => submit.evaluate(s => s.getBoundingClientRect().bottom);
  t('while Send is disabled a hint under it says what enables it',
    await hint.isVisible() && /^Pick an option or write a comment to send\.$/.test(await text(hint))
    && (await hint.evaluate(h => h.getBoundingClientRect().top)) >= (await sendBox()), await text(hint));
  t('the button is described by the hint', await submit.getAttribute('aria-describedby') === await hintId());
  t('a standing polite status exists for the form', await status.count() === 1 && await status.getAttribute('role') === 'status');
  await p.locator('#q-O1 .choice').nth(0).locator('summary').click();
  await note(0).fill('why not wider?');
  t('with nothing picked and a comment written the button reads Send comments and is enabled',
    await text(submit) === 'Send comments' && await submit.isEnabled());
  t('writing a comment enables Send and the hint goes away, the description with it',
    await hint.isHidden() && await submit.getAttribute('aria-describedby') === null);
  t('with nothing picked no comment is flagged as not the choice', await text(warn(0)) === '');
  await radio(1).check();
  t('a pick gives the button its usual label', /^Send answer to O1$/.test(await text(submit)), await text(submit));
  t('the comment on A is now flagged, tied to its box',
    await text(warn(0)) === 'This option is not your choice'
    && ((await note(0).getAttribute('aria-describedby')) || '').split(' ').includes(await warn(0).getAttribute('id'))
    && await warn(0).getAttribute('role') === 'status');
  t('Clear choice shows while a pick is made', await clear.isVisible());
  t('a pick keeps the hint away', await hint.isHidden());

  await radio(1).focus();
  await p.keyboard.press('Space');
  t('Space on the picked radio keeps it', await picked() === 1);
  await radio(1).click();
  t('a click on the picked radio clears it', await picked() === -1);
  t('Send answer is back to Send comments, Clear choice hidden', await text(submit) === 'Send comments' && await clear.isHidden());
  await label(2).click();
  t('a click on another option picks it', await picked() === 2);
  await label(2).click();
  t('a click on the picked option\'s label clears it', await picked() === -1);
  await radio(0).check();
  await radio(0).click({force: true});
  t('a click on the first picked radio clears it too', await picked() === -1);

  await radio(2).check();
  await clear.focus();
  await p.keyboard.press('Enter');
  t('Clear choice, from the keyboard, clears the pick', await picked() === -1);
  t('the focus goes to the first radio', await p.evaluate(() => document.activeElement === document.querySelector('#q-O1 input[name="choice"]')));
  await p.waitForFunction(() => document.querySelector('#q-O1 .say-status').textContent === 'Choice cleared');
  t('"Choice cleared" is said in the status', await text(status) === 'Choice cleared');
  t('Clear choice hides again', await clear.isHidden());

  // the comments go as a comment on the question, option comments with them
  await note(1).locator('xpath=ancestor::details').evaluate(d => { d.open = true; });
  await note(1).fill('and B?');
  await submit.click();
  await p.waitForSelector('#q-O1 .asked-line');
  const after = await p.evaluate(() => {
    const c = document.querySelector('#q-O1');
    return {
      asked: c.querySelectorAll('.asked-line').length,
      sent: c.querySelectorAll('.sent, .sent-line').length,
      notes: [...c.querySelectorAll('.choice textarea')].map(x => x.value).join(''),
      label: c.querySelector(':scope > form.say > .actions > button[type="submit"]:not(.a-comment-only)').textContent.trim(),
      off: c.querySelector(':scope > form.say > .actions > button[type="submit"]:not(.a-comment-only)').disabled };
  });
  t('Send comments files a comment on the question, not an answer', after.asked === 1 && after.sent === 0, JSON.stringify(after));
  t('the option comments are emptied with it and the button is disabled again', after.notes === '' && after.off && /^Send answer/.test(after.label), JSON.stringify(after));
  t('the hint is back with the disabled button', await hint.isVisible() && await submit.getAttribute('aria-describedby') === await hintId());
  const filed = await p.evaluate(async () => (await (await fetch(location.pathname + location.search)).text()));
  t('the question is still open after a reload and the comment is on the page',
    (await p.reload().then(() => p.locator('#q-O1 input[name="choice"]').count())) === 3 && /and B\?/.test(filed), '');

  // a comment sent with a pick keeps the pick, clears every comment
  await radio(1).check();
  await note(2).locator('xpath=ancestor::details').evaluate(d => { d.open = true; });
  await note(2).fill('about C');
  await p.locator('#q-O1 button.a-comment-only').click();
  await p.waitForFunction(() => document.querySelectorAll('#q-O1 .asked-line').length === 2);
  t('Send comment only keeps the pick and empties the option comments',
    await picked() === 1 && await note(2).inputValue() === '' && await p.locator('#q-O1 button.a-comment-only').isHidden());

  // a pick cleared on an answer the server drew picked stays cleared
  await p.evaluate(() => {
    const r = document.querySelectorAll('#q-O1 input[name="choice"]')[0];
    r.defaultChecked = true;
    r.checked = true;
    r.dispatchEvent(new Event('change', {bubbles: true}));
  });
  await radio(0).click();
  t('a pick the form opened with can be cleared', await picked() === -1);
  const kept = await p.evaluate(() => {
    dispatchEvent(new Event('pagehide'));
    const lid = location.pathname.split('/')[2];
    return JSON.parse(sessionStorage.getItem('draft:' + lid + ':O1') || 'null');
  });
  t('the cleared pick is kept as a draft', kept && kept.radios && kept.radios.choice === '', JSON.stringify(kept));
  // an answer reopened holds its pick; clearing it survives a reload
  await radio(0).click();
  await radio(0).check();
  await submit.click();
  await p.waitForSelector('#q-O1 .sent, #q-O1 .sent-line');
  await p.reload();
  const open = () => p.evaluate(() => {
    const r = document.querySelector('#q-O1 input[name="choice"]');
    for (let d = r.closest('details'); d; d = d.parentElement.closest('details')) d.open = true;
    document.querySelector('#q-O1').classList.remove('is-collapsed');
  });
  const reopened = await p.evaluate(() => [...document.querySelectorAll('#q-O1 input[name="choice"]')].map(r => r.checked && r.defaultChecked));
  t('an answered question reopens with its pick drawn checked', reopened.join() === 'true,false,false', JSON.stringify(reopened));
  await open();
  await radio(0).click();
  await p.reload();
  await open();
  t('a pick cleared on a reopened answer stays cleared after a reload', await picked() === -1
    && /Kept from before the reload: your cleared choice/.test(await p.locator('#q-O1 .draft-note').textContent()));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });

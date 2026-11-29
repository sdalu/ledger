// sent_echo.cjs -- what a send leaves on the page, in a real browser: run
// by test/browser_run.rb as `node sent_echo.cjs PAGE_URL BROWSER` against
// the ledger of test/support/choices_fixture.rb (O1 with options A, B, C),
// whose inbox starts empty. An answer with a comment on two options: the
// receipt echoes each option's comment beside the choice, "Your messages"
// counts and lists the send with no reload (the first one replaces
// "Nothing sent yet"), and an answer changed after that is counted and
// listed the same way. $SHOT_DIR, when set, is where a picture of the
// receipt and of the list is saved. Prints one ok/FAIL line per check;
// exit 1 on any FAIL.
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
  const text = async l => ((await l.textContent()) || '').trim().replace(/\s+/g, ' ');
  const count = p.locator('#inbox .count');
  const rows = p.locator('ul.entries[data-key="inbox"] > li');
  const note = i => p.locator('#q-O1 .choice').nth(i).locator('textarea');
  const open = i => p.locator('#q-O1 .choice').nth(i).locator('summary').click();
  const submit = p.locator('#q-O1 > form.say > .actions > button[type="submit"]:not(.a-comment-only)');
  const shot = async name => {
    if (process.env.SHOT_DIR) await p.screenshot({path: process.env.SHOT_DIR + '/' + name + '-' + which + '.png'});
  };

  t('before any send "Your messages" counts 0 and says nothing sent yet',
    await text(count) === '0' && /Nothing sent yet/.test(await text(p.locator('main'))));

  await p.locator('#q-O1 .choice label').nth(1).click();
  await open(0);
  await note(0).fill('too wide for a phone');
  await open(1);
  await note(1).fill('fits both screens');
  await submit.click();
  await p.waitForSelector('#q-O1 .sent');
  await p.waitForTimeout(1500);

  // the receipt is collapsed to a line; Change opens it, the comments show
  await p.locator('#q-O1 .comment-fold > summary').click();
  const receipt = await text(p.locator('#q-O1 .sent'));
  t('the receipt echoes the comment on the chosen option',
    /on B = narrow(; [^:]+)?: fits both screens/.test(receipt), receipt);
  t('the receipt echoes the comment on an option not chosen',
    /on A = wide(; [^:]+)?: too wide for a phone/.test(receipt), receipt);
  await p.locator('#q-O1').scrollIntoViewIfNeeded();
  await shot('receipt');

  t('the count of "Your messages" is 1 with no reload', await text(count) === '1', await text(count));
  t('the send is listed with its option comments with no reload',
    await rows.count() === 1 && /answer to O1/.test(await text(rows.first())) && /fits both screens/.test(await text(rows.first())),
    await rows.count() + ' rows');
  t('"Nothing sent yet" is gone', !/Nothing sent yet/.test(await text(p.locator('main'))));
  await p.locator('#inbox').scrollIntoViewIfNeeded();
  await shot('messages');

  // an answer changed: a second send, counted and listed as well
  await p.locator('#q-O1 .comment-fold .choice label').nth(2).click();
  await p.locator('#q-O1 .comment-fold form.say > .actions > button[type="submit"]:not(.a-comment-only):not(.a-drop)').first().click();
  await p.waitForFunction(() => document.querySelector('#inbox .count').textContent.trim() === '2', null, {timeout: 8000}).catch(() => {});
  t('a second send makes the count 2 and lists two rows with no reload',
    await text(count) === '2' && await rows.count() === 2, await text(count) + ', ' + await rows.count() + ' rows');

  await b.close();
  process.exit(fails ? 1 : 0);
})();

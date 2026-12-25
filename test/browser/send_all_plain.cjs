// send_all_plain.cjs -- the group form with script off, in a real
// browser: run by test/browser_run.rb as `node send_all_plain.cjs PAGE_URL
// BROWSER ADDRESS` against the six pieces of test/support/groups_fixture.rb.
// The fold opens on its summary alone, the form posts, and the server's
// answer brings the page back with the group's pieces given their word.
// Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [url, which] = process.argv.slice(2);

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ' plain: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const ctx = await b.newContext({javaScriptEnabled: false, viewport: {width: 1280, height: 900}});
  const p = await ctx.newPage();
  await p.goto(url);
  const group = p.locator('section.waiting form.give-all').first();
  await group.locator('summary').click();
  // the answer is a redirect to the piece's anchor on the same page: the
  // post is over once the address carries it
  await group.locator('.a-send').click();
  await p.waitForURL(/#p-P/, {timeout: 15000, waitUntil: 'load'}).catch(() => {});
  const left = [];
  for (const id of ['P1', 'P2', 'P3', 'P4', 'P5', 'P6']) if (await p.locator('section.waiting #p-' + id).count()) left.push(id);
  t('the form posts and the page comes back', new URL(p.url()).pathname === new URL(url).pathname, p.url());
  t('the group\'s pieces are given their word, the others still wait', ['P1', 'P2', 'P3'].every(id => !left.includes(id))
    && ['P4', 'P5', 'P6'].every(id => left.includes(id)), JSON.stringify(left));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });

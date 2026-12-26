// threads_requests.cjs -- the threads page loads and works without one
// failed request: run by test/browser_run.rb as `node threads_requests.cjs
// PAGE_URL BROWSER ADDRESS`. At 1280 and at 390 px the page is opened, every
// view is shown and an item of each kind is selected (which fetches the
// pane); any response of 400 or more, any request that failed and any page
// error fails the check, the address named. Prints one ok/FAIL line per
// check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [page, which] = process.argv.slice(2);

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': requests: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME, args: ['--headless=new']})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  for (const width of [1280, 390]) {
    const p = await b.newPage({viewport: {width, height: 900}});
    const bad = [], all = [];
    p.on('pageerror', e => bad.push('error ' + e));
    // the browser's own words about a resource that did not load (the icon it asks for among them) reach only the console
    p.on('console', m => { if (m.type() === 'error') bad.push('console ' + m.text() + ' ' + (m.location().url || '')); });
    p.on('response',r => { all.push(r.status() + ' ' + r.url()); if (r.status() >= 400) bad.push(r.status() + ' ' + r.url()); });
    // a keepalive note the page posts is cut short by the next navigation after the viewer answered it: not a failure
    p.on('requestfailed', async r => { if (!(await r.response())) bad.push('failed ' + r.url() + ' ' + (r.failure()?.errorText || '')); });
    await p.goto(page);
    await p.waitForTimeout(1500);
    const ids = await p.evaluate(() => [...new Set([...document.querySelectorAll('.thr-view [data-id]')].map(e => e.dataset.id).filter(id => /^[A-Z]\d+$/.test(id)))]);
    const kinds = new Map();
    for (const id of ids) if (!kinds.has(id[0])) kinds.set(id[0], id);
    for (const view of ['outline', 'map', 'focus', 'board', 'answers', 'record']) {
      await p.evaluate(v => { location.hash = '#' + v; }, view);
      await p.waitForTimeout(200);
    }
    for (const id of kinds.values()) {
      await p.evaluate(h => { location.hash = h; }, '#outline/' + id);
      await p.waitForTimeout(300);
    }
    await p.waitForTimeout(1000);
    t(`${width}px: ${all.length} requests, none failed or refused`, bad.length === 0, bad.join('; '));
    if (process.env.REQUESTS_LIST) console.log(all.join('\n'));
    await p.close();
  }
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.log('FAIL ' + which + ': requests: ' + e.message); process.exit(1); });

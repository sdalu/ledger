// threads_vocabulary.cjs -- one vocabulary on every surface of the ledger's
// page: run by test/browser_run.rb as `node threads_vocabulary.cjs PAGE_URL
// BROWSER ADDRESS`, against the threads fixture with the user's asks. At 1280
// and at 390 px: one legend, with the six state words in order, above every
// view (Record included); each view lists only those words, and the kinds of
// item it is for (the outline, the map once unfolded and the board once its
// columns are open hold goals, pieces, questions, asks and noticed lines; the
// focus the thread, its asks and what waits; the answers asks alone; the record
// pieces and noticed lines in the same words, kept with its reason); an ask
// waiting on an answer unread has its Mark read in the band's waiting entries,
// sent from there; a noticed line's pane offers what the tool takes today.
// Prints one ok/FAIL line per check; exit 1 on any FAIL.
const pw = require(process.env.PLAYWRIGHT_CORE);
const [page, which] = process.argv.slice(2);

const STATES = ['unopened', 'live', 'waiting', 'parked', 'done', 'dropped'];
const KINDS = ['G', 'O', 'P', 'U', 'Z'];

(async () => {
  let fails = 0;
  const t = (n, ok, why) => { console.log((ok ? 'ok   ' : 'FAIL ') + which + ': vocabulary: ' + n + (ok || !why ? '' : ' -- ' + why)); if (!ok) fails++; };
  const b = which === 'chrome'
    ? await pw.chromium.launch({executablePath: process.env.CHROME})
    : await pw.firefox.launch({channel: 'moz-firefox', executablePath: process.env.FIREFOX});
  const p = await b.newPage({viewport: {width: 1280, height: 900}});
  const errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  const settle = () => p.waitForTimeout(300);
  const show = async view => { await p.evaluate(v => { location.hash = '#' + v; }, view); await settle(); };
  const uniq = list => [...new Set(list)].sort();
  const odd = words => words.filter(w => !STATES.includes(w));

  // what the shown view draws: the state words on its chips and the letters of its codes
  const drawn = view => p.evaluate(v => {
    const box = document.querySelector(`.thr-view[data-view="${v}"]`);
    const words = [...box.querySelectorAll('.thr-chip')].map(e => e.textContent.trim());
    const hd = [...box.querySelectorAll('.thr-gnode:not(.is-group) .hd')].map(e => e.textContent.trim().split(/\s+/)[0]);
    const kinds = [...box.querySelectorAll('.thr-code .l')].map(e => e.textContent.trim());
    const skinds = [...box.querySelectorAll('.thr-scode text')].map(e => e.textContent.trim()[0]);
    return {words: [...words, ...hd], kinds: [...kinds, ...skinds]};
  }, view);

  for (const [width, height] of [[1280, 900], [390, 844]]) {
    const where = `at ${width} px`;
    await p.setViewportSize({width, height});
    await p.goto(page);
    await settle();

    // one legend, above the views
    const legends = await p.locator('.thr-legend').count();
    const chips = await p.locator('.thr-legend .thr-chip').allTextContents();
    t(`one legend with the six state words in order ${where}`, legends === 1 && chips.join() === STATES.join(), chips.join());
    const defs = await p.locator('.thr-defs').textContent();
    t(`the legend says what kept is ${where}`, /kept is a reason, not a state/.test(defs));
    for (const view of ['outline', 'map', 'focus', 'board', 'answers', 'record']) {
      await show(view);
      t(`the legend is on the ${view} view ${where}`, await p.locator('.thr-legend').isVisible() && await p.locator(`.thr-view[data-view="${view}"]`).isVisible());
    }

    // the outline, every fold opened
    await show('outline');
    await p.evaluate(() => document.querySelectorAll('.thr-view[data-view="outline"] details').forEach(d => { d.open = true; }));
    let seen = await drawn('outline');
    t(`the outline lists the six words and every kind of item ${where}`, odd(seen.words).length === 0 && uniq(seen.words).join() === uniq(STATES).join() && uniq(seen.kinds).join() === KINDS.join(), `${uniq(seen.words)} / ${uniq(seen.kinds)}`);

    // the map, unfolded as far as it goes
    await show('map');
    for (let i = 0; i < 12; i++) {
      const plus = p.locator('.thr-view[data-view="map"] .thr-fold:has(text:text-is("+"))').first();
      if (!(await plus.count())) break;
      await plus.dispatchEvent('click');
      await settle();
    }
    seen = await drawn('map');
    t(`the map's boxes say the six words' own words and hold every kind ${where}`, odd(seen.words).length === 0 && seen.words.length > 5 && uniq(seen.kinds).join() === KINDS.join(), `${uniq(seen.words)} / ${uniq(seen.kinds)}`);

    // the focus: the thread, its asks, what waits
    await p.goto(page + '#focus/P2');
    await settle();
    seen = await drawn('focus');
    t(`the focus says only the six words and shows the thread's asks ${where}`, odd(seen.words).length === 0 && seen.kinds.includes('U') && seen.kinds.includes('P') && seen.kinds.includes('G'), `${uniq(seen.words)} / ${uniq(seen.kinds)}`);

    // the board: a column for each word, the long ones opened
    await show('board');
    for (const more of await p.locator('.thr-view[data-view="board"] .thr-more').all()) await more.click().catch(() => {});
    await settle();
    const heads = await p.locator('.thr-view[data-view="board"] .thr-bcol h3 .thr-chip').allTextContents();
    seen = await drawn('board');
    t(`the board has a column for each of the six words and holds every kind ${where}`, heads.join() === STATES.join() && uniq(seen.kinds).join() === KINDS.join(), `${heads} / ${uniq(seen.kinds)}`);

    // the answers: asks alone, in the same words
    await show('answers');
    seen = await drawn('answers');
    // the groups' headings name the thread an ask sits under; the cards are the asks
    const cards = uniq(await p.locator('.thr-view[data-view="answers"] .thr-acard .thr-code .l').allTextContents());
    t(`the answers hold asks alone, in the words of a thread ${where}`, odd(seen.words).length === 0 && cards.join() === 'U' && uniq(seen.words).join() === ['done', 'dropped', 'live', 'waiting'].join(), `${uniq(seen.words)} / ${cards}`);
    const turn = await p.locator('.thr-acard:has([data-id="U4"])').textContent();
    t(`an ask not answered is live, the session's turn ${where}`, /live/.test(turn) && /session's turn/.test(turn));
    const unreadAsk = await p.locator('.thr-acard:has([data-id="U1"])').textContent();
    t(`an answer unread is waiting, "answer unread" ${where}`, /waiting/.test(unreadAsk) && /answer unread/.test(unreadAsk));

    // the record, in the same words
    await show('record');
    await p.waitForSelector('.thr-view[data-view="record"] details.done-fold', {timeout: 20000});
    await p.evaluate(() => document.querySelectorAll('.thr-view[data-view="record"] details').forEach(d => { d.open = true; }));
    const rec = await p.evaluate(() => {
      const box = document.querySelector('.thr-view[data-view="record"]');
      const rows = [...box.querySelectorAll('details.done-fold li')].map(li => ({words: [...li.querySelectorAll('.tag.status')].map(e => e.textContent.trim()), code: li.querySelector('.tag.is-split')?.textContent.trim() || '', text: li.textContent.replace(/\s+/g, ' ')}));
      return rows.filter(r => r.words.length);
    });
    const recWords = rec.flatMap(r => r.words);
    t(`the record's lists say the six words only ${where}`, rec.length > 3 && odd(recWords).length === 0, uniq(recWords).join());
    t(`a noticed line is listed with its code and unopened ${where}`, rec.some(r => /^Z\d+$/.test(r.code) && r.words.join() === 'unopened'), JSON.stringify(rec.filter(r => /^Z/.test(r.code))));
    t(`a kept piece with evidence is done, with its reason ${where}`, rec.some(r => r.words.join() === 'done' && /kept: the user holds it too/.test(r.text)));
    t(`a kept piece without evidence is live, with its reason ${where}`, rec.some(r => r.words.join() === 'live' && /kept: runs by itself/.test(r.text)));
    t(`the record has no word of its own for a state ${where}`, !/\bsettled\b/.test(await p.locator('.thr-view[data-view="record"]').textContent()));
  }

  // the band's waiting entries: an ask has its Mark read, and sending it takes the ask off what you owe
  await p.setViewportSize({width: 1280, height: 900});
  await p.goto(page + '#outline/P2');
  await settle();
  await p.locator('#thr-wait').click();
  const owed = () => p.locator('#thr-wpanel li:has([data-pick^="U"])');
  const marks = () => p.locator('#thr-wpanel li:has([data-pick^="U"]) .thr-mark');
  const asks = await owed().count();
  t('the band lists the asks waiting on an answer unread, each with Mark read', asks === 3 && await marks().count() === 3, `${asks} asks, ${await marks().count()} buttons`);
  await marks().first().click();
  await settle();
  t('a Mark read sent from the band takes that ask off what you owe', await owed().count() === 2 && /Waiting\s*(on you)?\s*\d/.test(await p.locator('#thr-wait').textContent()), String(await owed().count()));
  await p.keyboard.press('Escape');

  // a noticed line's pane: what the tool takes today, and what it will
  // a noticed line's code is its row number in the journal, whatever else the journal holds
  const noticed = await p.evaluate(() => [...document.querySelectorAll('.thr-view[data-view="outline"] .thr-code')].map(c => c.dataset.id).find(id => id[0] === 'Z'));
  await p.goto(page + '#outline/' + noticed);
  await settle();
  await p.waitForSelector('#thr-pane [data-section="noticed"]', {timeout: 20000});
  const triage = await p.evaluate(() => [...document.querySelectorAll('#thr-pane [data-section="noticed"] button')].map(x => [x.textContent.trim(), x.getAttribute('aria-disabled') === 'true', x.title]));
  const by = Object.fromEntries(triage.map(([label, off, why]) => [label, [off, why]]));
  t('a noticed line offers Not a thread and Re-parent, which the tool takes', by['Not a thread']?.[0] === false && by['Re-parent']?.[0] === false, JSON.stringify(triage));
  t('Open and Keep are disabled, with their reason', by.Open?.[0] === true && by.Keep?.[0] === true && /P37/.test(by.Open[1] + by.Keep[1]), JSON.stringify(triage));
  await p.locator('#thr-pane [data-section="noticed"] [data-tree="not-a-thread"]').click();
  t('Not a thread opens its form', await p.locator('#thr-pane form[data-action="not-a-thread"]').isVisible());

  t('no page error', errors.length === 0, errors.join('; '));
  await b.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.log('FAIL ' + which + ': vocabulary: ' + e.message); process.exit(1); });

"use strict";

// The band of the ledger's page (views/ledger/threads.erb, public/shell.css
// .band): one line under the window's top, drawn from the tree's data on
// each thr:drawn. It says where you are: the ledger, three places (what the
// session wrote last, what is selected, where you last left this ledger),
// and what waits (flags, a trigger fired, entries sent and not filed, the
// waiting dropdown). A place is a link: it moves the selection by the
// fragment, so the browser's Back returns to the one before. The index has
// its own band, drawn by the server.
(() => {
  const root = document.getElementById('threads');
  const band = document.getElementById('thr-band');
  if (!root || !band || !root.dataset.lid) return;

  const esc = s => String(s ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const short = (t, n) => t.length > n ? t.slice(0, n - 1) + '…' : t;
  const T = () => window.Threads;
  const S = {panel: false};
  const PLACE = `ledger-place:${root.dataset.lid}`;
  const store = (k, v) => {
    try { if (v === undefined) return JSON.parse(localStorage.getItem(k) || 'null'); localStorage.setItem(k, JSON.stringify(v)); } catch (e) { /* storage may be refused */ }
    return null;
  };
  // where the user was when this page was last left, read once when it loads
  const yours = store(PLACE);

  // the code of an item as the band draws it: inert, for every one sits in a link of its own; the staged tray's, beside a button, is a link
  const code = (n, inert = true) => ItemCode.html(n.id, {state: n.state, title: n.title, view: T().view() === 'record' ? 'outline' : T().view(), inert});
  // a place: its destination first (the code and the title), what kind of place after it in a mark the narrow band drops
  const place = (glyph, label, n, pre = '') => n ? `<span class="band-pos is-${label.split(' ')[0]}">${pre}<a href="#${T().view()}/${n.id}" data-pick="${n.id}" title="${label}: ${esc(n.title)}" aria-label="${label}: ${esc(n.title)}">${glyph} ${code(n)} ${esc(n.title)}</a><span class="band-mark">${label}</span></span>` : '';
  const pickedUp = n => (T().model().band.pickups || []).includes(n.id);
  const isFired = n => n.state === 'parked' && n.trigger && n.trigger.state === 'fired';
  // what you owe: a waiting thread (an ask only while its answer is unread and no mark read of it is sent), a fired trigger not picked up
  const owed = () => T().nodes().filter(n => (n.state === 'waiting' && !(n.kind === 'ask' && (!n.unread || T().askSent(n.id)))) || (isFired(n) && !pickedUp(n)));
  const flight = () => T().model().band.flight || [];
  const owes = n => isFired(n) ? `trigger fired: ${n.trigger.spec}` : (n.reason || n.state);
  const pickBtn = n => `<button type="button" class="thr-btn is-small is-primary" data-pickup="${n.id}">Pick up</button>`;
  const owedRow = n => `<li><span class="thr-what"><a href="#${n.kind === 'ask' ? 'answers' : T().view()}/${n.id}" data-pick="${n.id}" data-in="${n.kind === 'ask' ? 'answers' : ''}">${code(n)} ${esc(short(n.title, 60))}</a><br><span class="thr-owes">${esc(owes(n))}</span></span>${isFired(n) ? pickBtn(n) : ''}${T().markSmall(n)}${T().att(n)}</li>`;
  const flaggedRow = n => T().flagsOf(n).map(f => `<li><span class="thr-what"><a href="#${T().view()}/${n.id}" data-pick="${n.id}">${code(n)} ${esc(short(n.title, 60))}</a><br><span class="thr-owes">${esc(T().flagWord(f))}: ${esc(f.text)}</span></span></li>`).join('');
  const counts = b => {
    const f = b.figures || {}, unread = (T().model().asks || []).filter(a => a.unread).length;
    return `<p class="thr-tiles"><span>${f.verified} of ${f.pieces} pieces verified</span><span>${f.kept} kept</span><span>${f.crit_met} of ${f.crit} criteria met</span><span>${unread} answers unread</span></p>`;
  };
  // entries sent and not filed, and when no session follows the inbox: the waker off wakes nobody for them
  const sentButton = b => {
    if (!b.sent) return '';
    const lonely = !b.waker;
    return `<button type="button" class="thr-flag${lonely ? ' is-warn' : ''}" data-flag="sent" data-band-open title="${lonely ? 'No session follows this inbox: the waker is off, so nothing wakes one for these.' : 'A session files each one.'}">▲ ${b.sent}<span class="thr-full"> not filed${lonely ? ' · no session follows' : ''}</span></button>`;
  };
  const sentPanel = b => !b.sent ? '' : `<h3>Sent from this page, not filed (${b.sent})</h3><p class="thr-hint">A session files each one; the pane of the item names it.${b.waker ? '' : ` <b>No session follows this inbox:</b> the waker is off. Switch it on in <a href="#record">the Record tab</a>.`}</p>`;

  // the standing grant while it holds: what it lets through, and its Revoke (or that one is sent, not filed)
  const grantChip = b => {
    const g = b.grant;
    if (!g) return '';
    const what = `${g.actions.join(', ')}${g.until ? ' until ' + g.until : ''}`;
    const ask = b.revoking ? '<span class="thr-sent-tag">Revoke sent<span class="thr-full">, not filed</span></span>' : '<button type="button" class="thr-flag" data-revoke title="Ends the standing grant: a session files it">Revoke</button>';
    return `<span class="band-grant" title="auto: ${esc(what)}"><span class="band-auto">auto<span class="thr-full">: ${esc(what)}</span></span>${ask}</span>`;
  };

  const draw = () => {
    const t = T(), m = t.model(), b = m.band || {}, here = t.byId(m.here), sel = t.byId(t.sel());
    const goal = here && t.path(here.id)[0];
    const list = owed(), fl = flight(), flagged = t.flagged();
    const firedN = t.nodes().filter(n => isFired(n) && !pickedUp(n)).length;
    const mine = yours && yours.id !== t.sel() && t.byId(yours.id);
    const hadFocus = band.contains(document.activeElement) ? document.activeElement.id || document.activeElement.dataset.flag : null;
    band.innerHTML = `<span class="band-id"><a href="/">All ledgers</a> <span aria-hidden="true">/</span> <b class="band-name">${esc(root.dataset.name)}</b></span>
      ${place('◉', 'session', here, goal && goal.id !== here.id ? `<a href="#${t.view()}/${goal.id}" data-pick="${goal.id}" title="${esc(goal.title)}">${code(goal)}</a> › ` : '')}${place('▸', 'selected', sel)}${place('⌂', 'your last place', mine)}
      <span class="band-tail">
        ${grantChip(b)}
        ${flagged.length ? `<button type="button" class="thr-flag" data-flag="flagged" data-band-open>⚑ ${flagged.length}<span class="thr-full"> flagged</span></button>` : ''}
        ${firedN ? `<button type="button" class="thr-flag is-fired" data-flag="fired" data-band-open>⚑ ${firedN}<span class="thr-full"> trigger${firedN > 1 ? 's' : ''} fired</span></button>` : ''}
        ${sentButton(b)}
        <button type="button" class="thr-wait" id="thr-wait" aria-expanded="${S.panel}" aria-controls="thr-wpanel">Waiting<span class="thr-full"> on you</span> <span class="thr-wcount">${list.length}</span><span class="thr-full"> · ${fl.length} in flight</span> ▾</button></span>
      <div class="thr-band-panel" id="thr-wpanel" ${S.panel ? '' : 'hidden'}>
        <h3>Waiting on you (${list.length}): only what you owe</h3><ul>${list.map(owedRow).join('') || '<li>nothing</li>'}</ul>
        ${flagged.length ? `<h3>Flagged (${flagged.length})</h3><ul data-flagged>${flagged.map(flaggedRow).join('')}</ul>` : ''}
        ${sentPanel(b)}
        <h3>In flight (${fl.length})</h3><ul>${fl.map(p => `<li><span class="thr-what"><a href="#${t.view()}/${p.id}" data-pick="${p.id}">${code(p)} ${esc(short(p.title, 60))}</a><br><span class="thr-owes">${esc(p.status)}${p.next ? ': ' + esc(short(p.next, 120)) : ''}</span></span></li>`).join('') || '<li>nothing in flight</li>'}</ul>
        ${(b.fails || []).length ? `<h3>Shape checks failing</h3><ul>${b.fails.map(([name, d]) => `<li>${esc(name)} ${esc(d || '')}</li>`).join('')}</ul>` : ''}
        <h3>Counts</h3>${counts(b)}</div>`;
    document.documentElement.style.setProperty('--band-h', band.offsetHeight + 'px');
    if (hadFocus) (hadFocus === 'thr-wait' ? band.querySelector('#thr-wait') : band.querySelector(`[data-flag="${hadFocus}"]`) || band.querySelector('#thr-wait'))?.focus({preventScroll: true});
  };
  const close = () => { if (S.panel) { S.panel = false; draw(); } };

  document.addEventListener('click', e => {
    const t = e.target;
    if (!t.closest) return;
    const wb = t.closest('#thr-wait, [data-band-open]');
    if (wb) { S.panel = wb.id === 'thr-wait' ? !S.panel : true; draw(); return; }
    if (S.panel && !t.closest('#thr-wpanel') && !t.closest('#thr-band')) close();
  }, true);
  document.addEventListener('keydown', e => {
    if (e.key === 'Escape' && S.panel) { S.panel = false; draw(); document.getElementById('thr-wait')?.focus(); }
  });
  // the user's last place: the selection as the page is left
  const leave = () => { const id = T()?.sel(); if (id) store(PLACE, {id}); };
  addEventListener('pagehide', leave);
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') leave(); });
  new ResizeObserver(() => document.documentElement.style.setProperty('--band-h', band.offsetHeight + 'px')).observe(band);
  root.addEventListener('thr:drawn', draw);
  window.ThreadsBand = {draw, close, state: S};
  if (window.Threads) draw();
})();

"use strict";

// The index page (lib/ledger_viewer/render/index.rb, public/index.css):
// what the page remembers (the folds and the queue's "more" opened), the
// ledger page's pane mounted in the queue's place (public/threads_pane.js
// draws it; this file gives it the window.Threads that script reads, one
// item of one ledger at a time, answering the codes of items), the queue's previous and next, the open
// item in the URL, and the seen mark of a ledger. Nothing is written but the
// seen marks and what the pane's forms send to a ledger's inbox.
(() => {
  const root = document.getElementById('threads');
  const pane = document.getElementById('thr-pane');
  if (!root || !pane) return;
  const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const store = (k, v) => {
    try { if (v === undefined) return JSON.parse(localStorage.getItem(k) || 'null'); localStorage.setItem(k, JSON.stringify(v)); } catch (e) { /* storage may be refused */ }
    return null;
  };

  /* what is remembered: each fold by its id, each queue group's "more" by its key */
  const folds = store('ledger-index-open') || {}, more = store('ledger-index-more') || {};
  const queueItems = g => $$('.q-item', g);
  const showMore = (g, on) => {
    queueItems(g).forEach((li, i) => { if (i >= 3) li.hidden = !on; });
    const b = $('[data-more]', g);
    if (b) { b.setAttribute('aria-expanded', String(on)); b.textContent = on ? 'Show three' : `+${b.dataset.extra} more`; }
  };
  const apply = () => {
    $$('details[id^="d-"], details[id^="q-"]').forEach(d => { if (d.id in folds && d.open !== folds[d.id]) d.open = folds[d.id]; });
    $$('.q-group').forEach(g => { const b = $('[data-more]', g); if (b && (b.getAttribute('aria-expanded') === 'true') !== !!more[g.dataset.key]) showMore(g, !!more[g.dataset.key]); });
  };
  document.addEventListener('toggle', e => {
    if (e.target.matches?.('details[id^="d-"], details[id^="q-"]')) { folds[e.target.id] = e.target.open; store('ledger-index-open', folds); }
  }, true);
  let applying = 0;
  new MutationObserver(() => { clearTimeout(applying); applying = setTimeout(apply, 0); }).observe($('main'), {childList: true, subtree: true});
  apply();

  /* the pane: window.Threads as the pane's script reads it, one item at a time */
  const S = {lid: null, id: null, title: '', opener: null, side: 0};
  const names = () => Object.fromEntries($$('.nm-link').map(a => [a.getAttribute('href').split('/').pop(), a.textContent]));
  window.Threads = {
    model: () => ({rev: document.body.dataset.stamp || '', band: {pickups: []}, asks: [], here: null}),
    nodes: () => [], path: () => [], view: () => 'outline', sel: () => S.id,
    byId: id => id === S.id ? {id, title: S.title, ret: null} : null,
    go: (view, id) => openItem(S.lid, id, null),
    // a code of an item in the pane (public/item_code.js) opens that item in the pane, of its ledger; a record's code is on its ledger's page
    open: (id, lid) => { openItem(lid || S.lid, id, null); return true; },
    reveal: id => { location.assign(`/l/${S.lid}#record/${id}`); }
  };
  const queue = () => $$('.q-item');
  const linkOf = li => $('a.q-link', li);
  const at = () => queue().findIndex(li => linkOf(li).dataset.lid === S.lid && linkOf(li).dataset.item === S.id);
  const say = () => {
    const i = at(), n = queue().length;
    $('[data-pane-pos]', pane).textContent = i < 0 ? 'not in the queue' : `${i + 1} of ${n} in the queue`;
    $('[data-pane-prev]', pane).disabled = i <= 0;
    $('[data-pane-next]', pane).disabled = i < 0 || i >= n - 1;
    queue().forEach(li => li.classList.toggle('is-here', i >= 0 && li === queue()[i]));
  };
  const titled = () => {
    const h = $('#thr-pane-h', pane);
    S.title = h ? h.textContent : S.title;
    $('[data-pane-title]', pane).textContent = `${S.id} ${S.title}`;
  };
  // the pane's own script draws the fragment; the focus goes to its heading once it is there
  new MutationObserver(() => { titled(); if (S.focus && $('#thr-pane-h', pane)) { S.focus = false; $('#thr-pane-h', pane).focus({preventScroll: true}); } }).observe($('[data-pane-body]', pane), {childList: true});
  const draw = () => {
    if (window.ThreadsPane) { window.ThreadsPane.state.paneId = null; window.ThreadsPane.draw(true); }
    else root.dispatchEvent(new Event('thr:drawn'));
  };
  const openItem = (lid, id, opener, push = true) => {
    const first = root.dataset.pane !== 'open';
    if (first) S.side = $('#rail').scrollTop;
    Object.assign(S, {lid, id, opener: opener || S.opener, focus: true, title: opener ? opener.textContent.replace(/^\s*\S+\s/, '').trim() : S.title});
    root.dataset.paneUrl = `/l/${lid}/pane/`;
    root.dataset.say = `/l/${lid}/say`;
    root.dataset.recordUrl = `/l/${lid}/record`;
    root.dataset.pane = 'open';
    $('[data-branch]', pane).textContent = `${names()[lid] || lid} › `;
    $('[data-pane-page]', pane).href = `/l/${lid}#outline/${id}`;
    $('[data-pane-title]', pane).textContent = `${id} ${S.title}`;
    if (push) history.pushState(null, '', `#open/${lid}/${id}`);
    draw(); say();
  };
  const closePane = (push = true) => {
    if (root.dataset.pane !== 'open') return;
    root.dataset.pane = 'closed';
    if (push) history.pushState(null, '', location.pathname + location.search);
    const back = S.opener?.isConnected ? S.opener : (queue().map(linkOf).find(a => a.dataset.lid === S.lid && a.dataset.item === S.id));
    queue().forEach(li => li.classList.remove('is-here'));
    $('#rail').scrollTop = S.side;
    if (back) { back.closest('.q-item')?.hidden && showMore(back.closest('.q-group'), true); back.focus({preventScroll: true}); back.scrollIntoView({block: 'nearest'}); if (document.activeElement !== back) $('[data-rail-toggle]')?.focus({preventScroll: true}); }
  };
  const step = by => {
    const i = at(), li = queue()[i + by];
    if (i < 0 || !li) return;
    const g = li.closest('.q-group');
    if (li.hidden) showMore(g, true);
    g.querySelector('details').open = true;
    const a = linkOf(li);
    openItem(a.dataset.lid, a.dataset.item, a);
  };
  const fromHash = () => {
    const m = /^#open\/([0-9a-f]{10})\/([GPOUZ][1-9]\d*)$/.exec(location.hash);
    if (!m) { closePane(false); return; }
    const a = $$('a.pk').find(x => x.dataset.lid === m[1] && x.dataset.item === m[2]);
    openItem(m[1], m[2], a || null, false);
  };
  addEventListener('popstate', fromHash);

  /* the queue's more, the folds, the item links */
  document.addEventListener('click', e => {
    const t = e.target;
    if (!t.closest) return;
    const b = t.closest('[data-more]');
    if (b) { const g = b.closest('.q-group'), on = b.getAttribute('aria-expanded') !== 'true'; showMore(g, on); more[g.dataset.key] = on; store('ledger-index-more', more); return; }
    const all = t.closest('[data-expand-all]');
    if (all) {
      const on = all.getAttribute('aria-pressed') !== 'true';
      all.setAttribute('aria-pressed', String(on));
      all.textContent = on ? 'Show three each' : 'Show every entry';
      $$('.q-group').forEach(g => { showMore(g, on); $('details', g).open = true; more[g.dataset.key] = on; });
      store('ledger-index-more', more);
      return;
    }
    const att = t.closest('[data-att]');
    if (att && att.dataset.attLid) {
      e.preventDefault();
      const opener = $('a.pk, a.rq-link', att.closest('li'));
      window.ThreadsPane.state.fold = (t.closest('[data-att-fold]') || att).dataset.attFold;
      openItem(att.dataset.attLid, att.dataset.att, opener);
      return;
    }
    const a = t.closest('a.pk');
    if (a && a.dataset.item && !(e.ctrlKey || e.metaKey || e.shiftKey || e.altKey || e.button)) { e.preventDefault(); openItem(a.dataset.lid, a.dataset.item, a); return; }
    if (t.closest('[data-pane-close]')) { closePane(); return; }
    if (t.closest('[data-pane-prev]')) { step(-1); return; }
    if (t.closest('[data-pane-next]')) step(1);
  });
  // a link inside a summary opens its page, never the fold
  $$('summary a').forEach(a => a.addEventListener('click', e => e.stopPropagation()));
  document.addEventListener('keydown', e => {
    if (e.key === 'Escape' && root.dataset.pane === 'open' && !$('.thr-confirm') && !(e.target.closest?.('textarea, input, select'))) closePane();
  });
  // the pane follows the page when a ledger changes: the stamp is its revision
  new MutationObserver(() => { if (root.dataset.pane === 'open') root.dispatchEvent(new Event('thr:drawn')); }).observe(document.body, {attributes: true, attributeFilter: ['data-stamp']});
  new ResizeObserver(() => document.documentElement.style.setProperty('--band-h', $('#idx-band').offsetHeight + 'px')).observe($('#idx-band'));

  /* the seen mark: one ledger, or every one; the parts that say what moved are fetched again */
  const refresh = async () => {
    try {
      const r = await fetch(location.pathname, {credentials: 'same-origin', cache: 'no-store'});
      if (!r.ok) return;
      const doc = new DOMParser().parseFromString(await r.text(), 'text/html');
      for (const sel of ['#idx-band', '#since']) { const fresh = $(sel, doc), mine = $(sel); if (fresh && mine) mine.replaceChildren(...fresh.childNodes); }
    } catch (e) { /* the next change draws it */ }
  };
  const note = text => {
    let n = $('#idx-note');
    if (!n) { n = document.createElement('p'); n.id = 'idx-note'; n.setAttribute('role', 'status'); $('.queue-summary').after(n); }
    n.textContent = text;
  };
  const mark = async lid => {
    try {
      const r = await fetch(`/l/${lid}/seen`, {method: 'POST', credentials: 'same-origin', redirect: 'manual',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'}, body: new URLSearchParams({token: root.dataset.token})});
      return r.ok || r.type === 'opaqueredirect';
    } catch (e) { return false; }
  };
  document.addEventListener('click', async e => {
    const one = e.target.closest?.('[data-seen]'), all = e.target.closest?.('[data-seen-all]');
    if (!one && !all) return;
    const buttons = one ? [one] : $$('[data-seen]');
    buttons.forEach(b => { b.disabled = true; });
    const lids = [...new Set(buttons.map(b => b.dataset.seen))];
    const said = [];
    for (const lid of lids) if (!(await mark(lid))) said.push(lid);
    await refresh();
    if (said.length) note(`Not marked seen: ${said.join(', ')}. The viewer did not take the mark.`);
  });
  if (location.hash.startsWith('#open/')) fromHash();
})();

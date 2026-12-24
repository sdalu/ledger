"use strict";

// The threads page (views/ledger/threads.erb): the ledger as a tree, drawn
// in five views from the data the server embeds (script[data-threads-data]),
// one selection shared by all of them and kept in the URL's fragment,
// #VIEW/ID. The viewer's own script swaps that data element when the ledger
// changes elsewhere; the views are drawn again from it, focus put back on
// the element that had it (by data-id). The page writes nothing but a note
// of which view or card was opened, to POST data-record.
(() => {
  const root = document.getElementById('threads');
  if (!root) return;

  const VIEWS = ['outline', 'focus'];
  const KEYS = {1: 'outline', 3: 'focus'};
  const LABEL = {outline: 'Outline', map: 'Map', focus: 'Focus', board: 'Board', answers: 'Answers'};
  const SHOWN_IN = ['outline', 'focus'];
  const SETTLED = ['done', 'dropped'];
  const CAP = 4;
  const tip = document.getElementById('thr-tip'), card = document.getElementById('thr-card');

  let model = {nodes: [], here: null, first: null};
  let byId = {};
  let view = 'outline', sel = null, shown = null, lastSel = null;
  // the folds the user opened or closed: id => open
  const folds = new Map();

  const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const load = () => {
    const el = root.querySelector('script[data-threads-data]');
    try { model = JSON.parse(el.textContent); } catch (e) { return false; }
    byId = Object.fromEntries(model.nodes.map(n => [n.id, n]));
    return true;
  };
  const kids = id => (byId[id]?.children || []).map(c => byId[c]).filter(Boolean);
  const path = id => { const p = []; for (let n = byId[id]; n; n = byId[n.parent]) p.unshift(n); return p; };
  const here = () => byId[model.here] || null;
  const start = () => byId[model.here] || byId[model.first] || model.nodes[0] || null;

  const pad = n => String(n).padStart(2, '0');
  const fmt = ms => { const d = new Date(ms); return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`; };
  const age = ms => {
    const m = Math.max(0, Math.round((Date.now() - ms) / 60000));
    if (m < 1) return 'just now';
    if (m < 60) return `${m} min ago`;
    if (m < 2880) return `${Math.round(m / 60)} h ago`;
    return `${Math.round(m / 1440)} d ago`;
  };
  const when = ms => ms ? `${fmt(ms)} (${age(ms)})` : 'not recorded';

  /* what the views are made of */
  const chip = n => `<span class="thr-chip is-${n.state}">${n.state}</span>`;
  const pin = n => n.id === model.here ? '<span class="thr-pin">◉ you are here</span>' : '';
  const code = n => `<span class="thr-code" data-id="${n.id}" tabindex="0" role="button" aria-haspopup="dialog" aria-label="${esc(n.id + ', ' + n.title)}"><span class="l">${n.id[0]}</span><span class="n">${n.id.slice(1)}</span></span>`;
  const plainId = n => `<span class="thr-id">${n.id}</span>`;
  const link = (n, inner) => `<a href="#focus/${n.id}" data-go="focus" data-id="${n.id}">${inner}</a>`;
  const nextText = n => n.next ? `${n.state === 'done' ? 'done' : 'next'}: ${n.next}` : (n.reason || 'no next step recorded');
  const jump = n => `<span class="thr-jump" role="group" aria-label="Open ${esc(n.title)} in">${SHOWN_IN.map(v => `<button type="button" data-go="${v}" data-id="${n.id}">${LABEL[v]}</button>`).join('')}</span>`;

  /* A. outline: the tree; a fold is open while anything under it is not settled, or the path to the selection runs through it */
  const defaultOpen = (n, onPath) => onPath.has(n.id) || (!SETTLED.includes(n.state) && kids(n.id).some(c => !SETTLED.includes(c.state)));
  const outlineNode = (n, onPath) => {
    const ch = kids(n.id);
    const cls = ['thr-node', n.id === sel ? 'is-sel' : '', onPath.has(n.id) && n.id !== sel ? 'is-onpath' : '',
      SETTLED.includes(n.state) && n.id !== sel ? 'is-dim' : '', n.state === 'parked' ? 'is-parked' : '', n.state === 'dropped' ? 'is-dropped' : ''].filter(Boolean).join(' ');
    const cur = n.id === sel ? ' aria-current="true"' : '';
    const body = `<span class="thr-tw" aria-hidden="true"></span><span class="thr-t">${code(n)} ${pin(n)} ${link(n, `<span class="thr-ttl">${esc(n.title)}</span>`)}<span class="thr-nx">${esc(nextText(n))}</span></span><span class="thr-meta">${chip(n)}</span>`;
    if (!ch.length) return `<li class="leaf"><div class="${cls}"${cur}>${body}</div></li>`;
    const open = folds.has(n.id) ? folds.get(n.id) : defaultOpen(n, onPath);
    return `<li><details data-id="${n.id}"${open ? ' open' : ''}><summary class="${cls}"${cur}>${body}</summary><ul>${ch.map(c => outlineNode(c, onPath)).join('')}</ul></details></li>`;
  };
  const renderOutline = () => {
    const onPath = new Set(path(sel).map(n => n.id));
    const roots = model.nodes.filter(n => !n.parent);
    return `<ul class="thr-tree">${roots.map(n => outlineNode(n, onPath)).join('')}</ul>`;
  };

  /* B. focus: the path from the root, the thread large, what is inside it, what waits */
  const miniCard = (n, extra) => `<div class="thr-mini"><span class="thr-mhead">${chip(n)} ${code(n)} ${pin(n)}</span>${link(n, esc(n.title))}<span class="thr-nx">${esc(extra ?? nextText(n))}</span></div>`;
  const renderFocus = () => {
    const cur = byId[sel], p = path(sel), parent = byId[cur.parent];
    const mates = (parent ? kids(parent.id) : model.nodes.filter(n => !n.parent)).filter(x => x.id !== cur.id && !SETTLED.includes(x.state));
    const more = mates.length - CAP, upTo = (parent || cur).id;
    const inside = kids(cur.id);
    const waiting = model.nodes.filter(x => x.state === 'waiting');
    return `<div class="thr-focus">
      <div class="thr-crumbs">${p.map((n, i) => `${i ? '<span aria-hidden="true">›</span>' : ''}<span class="c${n.id === sel ? ' cur' : ''}">${code(n)} ${n.id === sel ? esc(n.title) : link(n, esc(n.title))}</span>`).join('')}</div>
      <div class="thr-focus-main">
        <div class="thr-col"><h3>${parent ? 'Also under ' + esc(parent.title) : 'Other goals'}</h3>${mates.slice(0, CAP).map(n => miniCard(n)).join('') || '<p class="thr-nx">none open</p>'}${more > 0 ? `<p class="thr-nx"><a href="#outline/${upTo}" data-go="outline" data-id="${upTo}">+${more} more</a></p>` : ''}</div>
        <div class="thr-col"><h3>Selected thread</h3>
          <div class="thr-big">${chip(cur)}${pin(cur)}<span class="thr-bigttl">${esc(cur.title)}</span>
            <div class="thr-nx">${esc(nextText(cur))}</div>
            ${cur.next && cur.reason ? `<div class="thr-nx">${esc(cur.reason)}</div>` : ''}
            ${cur.id !== model.here && here() ? `<div class="thr-btns"><button type="button" data-go="focus" data-id="${model.here}">Back to where you are</button></div>` : ''}
            <div class="thr-also">Show it in ${jump(cur)}</div>
          </div>
          <h3>Inside it</h3>${inside.map(n => miniCard(n)).join('') || '<p class="thr-nx">nothing inside</p>'}</div>
        <div class="thr-col"><h3>Waiting</h3>${waiting.map(n => miniCard(n, n.reason || nextText(n))).join('') || '<p class="thr-nx">nothing waits</p>'}</div>
      </div></div>`;
  };

  const RENDER = {outline: renderOutline, focus: renderFocus};

  /* focus: put it back on the same element (by data-id and kind) after a redraw, or on the view's heading */
  const kindOf = el => ['thr-code', 'thr-ttl'].find(c => el.classList.contains(c)) || '';
  const keyOf = el => {
    const id = el.dataset?.id || el.closest?.('[data-id]')?.dataset.id;
    return id ? [el.tagName, id, el.dataset.go || '', kindOf(el)].join('|') : null;
  };
  const findByKey = (box, key) => key && [...box.querySelectorAll('*')].find(e => keyOf(e) === key);
  const keepFocus = fn => {
    const a = document.activeElement, inRoot = !!(a && a.closest && a.closest('.thr-view'));
    const key = inRoot ? keyOf(a) : null;
    fn();
    const cur = root.querySelector('.thr-view:not([hidden])');
    const same = cur && findByKey(cur, key);
    if (same) same.focus({preventScroll: true});
    else if (inRoot && cur) cur.querySelector('h2').focus({preventScroll: true});
  };

  /* what the page notes of its use: the view shown, the card opened */
  const note = fields => {
    const token = root.dataset.token, url = root.dataset.record;
    if (!token || !url) return;
    fetch(url, {method: 'POST', credentials: 'same-origin', keepalive: true,
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: new URLSearchParams({token, ...fields})}).catch(() => {});
  };

  /* the fragment: #VIEW/ID; a view without an id keeps the selection */
  const parseHash = () => {
    let text = '';
    try { text = decodeURIComponent(location.hash.slice(1)); } catch (e) { text = ''; }
    const [v, id] = text.split('/');
    if (VIEWS.includes(v)) view = v;
    if (id && byId[id]) sel = id;
    if (!byId[sel]) sel = start()?.id ?? null;
  };
  const go = (v, id) => {
    if (id && byId[id]) sel = id;
    const want = `#${v}/${sel}`;
    if (location.hash === want) render(); else location.hash = want;
  };

  function draw() {
    parseHash();
    if (!sel) return;
    if (sel !== lastSel) {
      for (const n of path(sel).slice(0, -1)) folds.set(n.id, true);
      lastSel = sel;
    }
    const want = `#${view}/${sel}`;
    if (location.hash !== want) history.replaceState(null, '', want);
    for (const s of root.querySelectorAll('.thr-view')) s.hidden = s.dataset.view !== view;
    for (const a of root.querySelectorAll('.thr-tabs a')) {
      if (a.dataset.view === view) a.setAttribute('aria-current', 'page'); else a.removeAttribute('aria-current');
    }
    const n = byId[sel], h = here();
    root.querySelector('[data-selbar]').innerHTML = `Selected: ${code(n)} <b>${esc(n.title)}</b>${n.id !== model.here && h ? ` · <a href="#${view}/${h.id}" data-go="${view}" data-id="${h.id}">back to where you are (h)</a>` : (h ? ` ${pin(n)}` : '')}`;
    const body = root.querySelector(`.thr-view[data-view="${view}"] [data-body]`);
    if (RENDER[view]) {
      body.innerHTML = RENDER[view]();
      body.querySelector('.is-sel')?.scrollIntoView({block: 'nearest'});
    }
    if (shown !== view) { shown = view; note({event: 'view-opened', detail: view}); }
  }
  const render = () => keepFocus(draw);

  /* popovers: a hint on hover or focus of a code, a card on click; both in the top layer, anchored to the code */
  let anchored = null, opener = null, openerKey = null, tipFor = null, cardFor = null;
  const anchorTo = (pop, el) => {
    if (anchored) anchored.style.anchorName = '';
    el.style.anchorName = '--thr-pop';
    anchored = el;
  };
  const hintHTML = n => `<b>${n.id} · ${esc(n.title)}</b>${n.state}${n.reason ? ' — ' + esc(n.reason) : ''}<br>${esc(n.next ? 'next: ' + n.next : 'no next step recorded')}<br>${n.touched ? 'touched ' + age(n.touched) : 'no time recorded'}<br><i>click for more · 1 and 3 switch view · Esc dismisses</i>`;
  const cardHTML = n => {
    const ch = kids(n.id), p = path(n.id);
    return `<header>${chip(n)} ${pin(n)} ${plainId(n)} <b>${esc(n.title)}</b><button type="button" class="x" popovertarget="thr-card" popovertargetaction="hide" aria-label="Close">×</button></header>
      <dl>
        <dt>Path</dt><dd>${p.map(x => x.id === n.id ? esc(x.title) : link(x, esc(x.title))).join(' › ')}</dd>
        <dt>State</dt><dd>${n.state}${n.reason ? ' — ' + esc(n.reason) : ''}</dd>
        <dt>Next</dt><dd>${esc(n.next || 'none recorded')}</dd>
        <dt>Opened</dt><dd>${when(n.opened)}</dd>
        <dt>Last touched</dt><dd>${when(n.touched)}</dd>
        ${ch.length ? `<dt>Inside</dt><dd>${ch.map(c => `${plainId(c)} ${link(c, esc(c.title))} ${chip(c)}`).join('<br>')}</dd>` : ''}
      </dl>
      <div class="thr-also">Open in ${jump(n)}</div>`;
  };
  const showTip = el => {
    const n = byId[el.dataset.id];
    if (!n || card.matches(':popover-open')) return;
    tipFor = el;
    tip.innerHTML = hintHTML(n);
    anchorTo(tip, el);
    el.setAttribute('aria-describedby', 'thr-tip');
    try { tip.showPopover(); } catch (e) {}
  };
  const hideTip = () => {
    if (tipFor) { tipFor.removeAttribute('aria-describedby'); tipFor = null; }
    try { tip.hidePopover(); } catch (e) {}
  };
  const openCard = el => {
    const n = byId[el.dataset.id];
    if (!n) return;
    hideTip();
    card.innerHTML = cardHTML(n);
    anchorTo(card, el);
    try { card.hidePopover(); } catch (e) {}
    try { card.showPopover(); } catch (e) {}
    opener = el; openerKey = keyOf(el); cardFor = n.id;
    card.querySelector('.x')?.focus();
    note({event: 'card-opened', ref: n.id, detail: n.kind});
  };
  const closeCardQuietly = () => { opener = null; openerKey = null; try { card.hidePopover(); } catch (e) {} };
  card.addEventListener('toggle', e => {
    if (e.newState !== 'closed') return;
    cardFor = null;
    if (!openerKey) return;
    const el = opener?.isConnected ? opener : findByKey(root.querySelector('.thr-view:not([hidden])'), openerKey);
    opener = null; openerKey = null;
    el?.focus({preventScroll: true});
  });

  /* one delegated handler: titles, jump buttons and links navigate, codes open their card */
  document.addEventListener('click', e => {
    if (!e.target.closest) return;
    const g = e.target.closest('[data-go]');
    if (g && (root.contains(g) || card.contains(g))) { e.preventDefault(); hideTip(); closeCardQuietly(); go(g.dataset.go, g.dataset.id); return; }
    const c = e.target.closest('.thr-code');
    if (c && root.contains(c)) { e.preventDefault(); openCard(c); return; }
    const t = e.target.closest('.thr-tabs a');
    if (t) { e.preventDefault(); if (t.getAttribute('aria-disabled') === 'true') return; hideTip(); closeCardQuietly(); go(t.dataset.view); }
  });
  root.addEventListener('mouseover', e => { const c = e.target.closest('.thr-code'); if (c) showTip(c); });
  root.addEventListener('mouseout', e => { if (e.target.closest('.thr-code')) hideTip(); });
  root.addEventListener('focusin', e => { const c = e.target.closest('.thr-code'); if (c) showTip(c); });
  root.addEventListener('focusout', e => { if (e.target.closest('.thr-code')) hideTip(); });
  document.addEventListener('keydown', e => {
    if (e.key === 'Escape' && tipFor) hideTip();
    const c = e.target.closest?.('.thr-code');
    if (c && root.contains(c) && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); openCard(c); return; }
    if (e.target.closest?.('input, textarea, select, [contenteditable]') || e.altKey || e.ctrlKey || e.metaKey) return;
    if (KEYS[e.key]) { hideTip(); closeCardQuietly(); go(KEYS[e.key]); return; }
    if (e.key === 'h' && start()) { hideTip(); closeCardQuietly(); go(view, model.here || start().id); }
  });
  root.addEventListener('toggle', e => {
    const d = e.target;
    if (!d.matches?.('details[data-id]') || !d.isConnected) return;
    const n = byId[d.dataset.id], onPath = new Set(path(sel).map(x => x.id));
    if (n && d.open === defaultOpen(n, onPath)) folds.delete(n.id); else folds.set(d.dataset.id, d.open);
  }, true);

  /* the data swapped by the viewer's script: the views are drawn again from it */
  const refreshCard = () => {
    if (!cardFor || !card.matches(':popover-open')) return;
    const n = byId[cardFor];
    if (!n) { closeCardQuietly(); return; }
    const hadFocus = card.contains(document.activeElement);
    card.innerHTML = cardHTML(n);
    if (hadFocus) card.querySelector('.x')?.focus();
  };
  let queued = false;
  new MutationObserver(() => {
    if (queued) return;
    queued = true;
    queueMicrotask(() => { queued = false; if (load()) { render(); refreshCard(); } });
  }).observe(root, {childList: true});

  addEventListener('hashchange', render);
  if (load()) render();
})();

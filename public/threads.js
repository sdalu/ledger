"use strict";

// The ledger's page (views/ledger/threads.erb): the ledger as a tree, drawn
// in five views from the data the server embeds (script[data-threads-data]),
// the sixth, Record, filled by threads_pane.js, one selection shared by all
// of them and kept in the URL's fragment, #VIEW/ID. The viewer's own script
// swaps that data element when the ledger changes elsewhere; the views are
// drawn again from it, focus put back on the element that had it (by
// data-id). It tells threads_pane.js (the band, the pane, the sends) through
// window.Threads and the event thr:drawn on the page's root. The page
// writes a note of which view or card was opened, to POST data-record, and
// one thing to the session: "Mark read" on an answer, a read entry posted
// to data-say as any form of the viewer is (the session files it).
(() => {
  const root = document.getElementById('threads');
  if (!root) return;

  const VIEWS = ['outline', 'map', 'focus', 'board', 'answers', 'record'];
  const KEYS = {1: 'outline', 2: 'map', 3: 'focus', 4: 'board', 5: 'answers', 6: 'record'};
  const STATES = ['unopened', 'live', 'waiting', 'parked', 'done', 'dropped'];
  const CODE = '.thr-code, .thr-scode';
  const LABEL = {outline: 'Outline', map: 'Map', focus: 'Focus', board: 'Board', answers: 'Answers', record: 'Record'};
  // every thread opens in these; the Answers view too when it holds asks
  const SHOWN_IN = ['outline', 'map', 'focus', 'board'];
  const SETTLED = ['done', 'dropped'];
  const CAP = 4;
  const tip = document.getElementById('thr-tip'), card = document.getElementById('thr-card');

  let model = {nodes: [], here: null, first: null, asks: [], rev: null, band: {}};
  let byId = {}, askById = {};
  let view = 'outline', sel = null, shown = null, lastSel = null;
  // the answers whose mark read this page sent (the session files it later), and why a send failed
  const sentHere = new Set();
  let markError = null;
  // the folds the user opened or closed: id => open (the outline's, the map's apart); the board's columns opened past the cap
  const folds = new Map(), mapOpen = new Map(), boardOpen = new Set();

  const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const load = () => {
    const el = root.querySelector('script[data-threads-data]');
    try { model = JSON.parse(el.textContent); } catch (e) { return false; }
    byId = Object.fromEntries(model.nodes.map(n => [n.id, n]));
    askById = Object.fromEntries((model.asks || []).map(a => [a.id, a]));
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

  // answers filed and not read, in a thread and everything under it
  const unreadIn = n => (n.unread ? 1 : 0) + kids(n.id).reduce((sum, c) => sum + unreadIn(c), 0);
  const unreadTotal = () => (model.asks || []).filter(a => a.unread).length;
  // entries sent from this page that name the thread and that no session has filed yet
  const sentMark = n => { const k = (model.band.refs || {})[n.id]; return k ? `<span class="thr-sentmark" title="${k} sent from this page, not filed: a session files it">▲ sent</span>` : ''; };
  // how long a question or a word has waited on the user, from the band's waits
  const waitAge = n => { const w = (model.band.waits || []).find(x => x.id === n.id); return w && w.since ? `<span class="thr-wage" title="waiting since ${fmt(w.since)}">waiting ${age(w.since).replace(' ago', '')}</span>` : ''; };
  const badge = n => { const u = unreadIn(n); return u ? `<span class="thr-badge">${u} unread</span>` : ''; };

  // a parked thread's trigger, in words: armed while it waits for its event, fired once the event has happened and nobody has taken the thread up; a picked or folded one says nothing here
  const trigShown = n => n.trigger && (n.trigger.state === 'fired' || (n.trigger.state === 'armed' && n.state === 'parked'));
  const fired = n => n.state === 'parked' && n.trigger && n.trigger.state === 'fired';
  const pickup = n => !fired(n) ? '' : (pickedUp(n) ? `<span class="thr-sent-tag">Pick up sent, not filed</span>` : `<button type="button" class="thr-pickup-btn" data-pickup="${n.id}" data-id="${n.id}" title="A note to the session: it takes ${n.id} up${n.ret ? ' and goes back to ' + n.ret : ''}">Pick up</button>`);
  const pickedUp = n => (model.band.pickups || []).includes(n.id);
  const trig = n => trigShown(n) ? `<span class="thr-trig is-${n.trigger.state}">trigger ${n.trigger.state}: ${esc(n.trigger.spec)}</span>${pickup(n)}` : '';

  // the flags the ledger raises on a thread (its thread rules): a badge in words beside the state, the full words in the card and in the list above the views
  const FLAG_WORD = {"unopened-untouched": "untouched, drop?", "side-goals": "many side goals", "thread-untouched": "idle, live inside", "duplicate-goal": "duplicate goal", "kept-no-evidence": "kept, no evidence"};
  const flagsOf = n => n.flags || [];
  const flagWord = f => FLAG_WORD[f.rule] || f.rule;
  const flag = n => flagsOf(n).length ? `<span class="thr-flag">flagged: ${esc(flagsOf(n).map(flagWord).join("; "))}</span>` : "";
  /* attachments: a glyph and a count for each kind an item carries, under one name; the same glyphs and words as lib/ledger_viewer/render/attachments.rb (test/attachments_test.rb keeps them alike). The marker carries data-id so a redraw puts the focus back on it. */
  const ATT = {
    picture: {one: 'a picture', many: 'pictures', fold: 'pics', path: 'M1.5 2.5h9v7h-9z M1.5 9l3-3 2 2 1.5-1.5 2.5 2.5 M8 4.5h.01'},
    page: {one: 'a page', many: 'pages', fold: 'pics', path: 'M1.5 2h9v8h-9z M1.5 4.5h9 M3 3.25h.01 M4.5 3.25h.01'},
    figure: {one: 'a figure', many: 'figures', fold: 'pics', path: 'M1.5 1.5h9v9h-9z M3.5 4h5 M3.5 6h3.5 M3.5 8h4.5'},
    diff: {one: 'a diff', many: 'diffs', fold: 'diff', path: 'M2.5 3.5h4 M4.5 1.5v4 M5.5 8.5h4 M2 10.5l8-9'}
  };
  const attKinds = n => Object.keys(ATT).filter(k => (n.attach || {})[k] > 0);
  const attName = n => attKinds(n).map(k => n.attach[k] === 1 ? ATT[k].one : `${n.attach[k]} ${ATT[k].many}`).join(', ');
  const att = n => {
    const ks = attKinds(n);
    if (!ks.length) return '';
    const words = esc(attName(n));
    const glyphs = ks.map(k => `<span class="k" data-att-fold="${ATT[k].fold}" aria-hidden="true"><svg class="thr-att-g" viewBox="0 0 12 12" width="14" height="14" aria-hidden="true" focusable="false"><path d="${ATT[k].path}"/></svg>${n.attach[k]}</span>`);
    return `<button type="button" class="thr-att" data-att="${n.id}" data-id="${n.id}" data-att-fold="${ATT[ks[0]].fold}" aria-label="${words}" title="${words}">${glyphs.join('')}</button>`;
  };
  // the map's: the same glyphs in the box's SVG, hung on its bottom edge, where the box has no room of its own
  const attSvg = (n, x, y) => {
    const ks = attKinds(n);
    if (!ks.length) return '';
    const words = esc(attName(n)), cell = 28;
    const glyphs = ks.map((k, i) => `<g data-att-fold="${ATT[k].fold}" transform="translate(${x + 8 + i * cell} ${y + 2})"><path transform="scale(1.1667)" d="${ATT[k].path}"/><text x="16" y="11.5">${n.attach[k]}</text></g>`);
    return `<g class="thr-att" data-att="${n.id}" data-id="${n.id}" data-att-fold="${ATT[ks[0]].fold}" tabindex="0" role="button" aria-label="${words}"><title>${words}</title><rect class="bg" x="${x}" y="${y}" width="${ks.length * cell + 10}" height="18" rx="9"/>${glyphs.join('')}</g>`;
  };
  /* what the views are made of */
  const chip = n => `<span class="thr-chip is-${n.state}">${n.state}</span>`;
  const pin = n => n.id === model.here ? '<span class="thr-pin">◉ you are here</span>' : '';
  const code = n => `<span class="thr-code" data-id="${n.id}" tabindex="0" role="button" aria-haspopup="dialog" aria-label="${esc(n.id + ', ' + n.title)}"><span class="l">${n.id[0]}</span><span class="n">${n.id.slice(1)}</span></span>`;
  const plainId = n => `<span class="thr-id">${n.id}</span>`;
  const link = (n, inner) => `<a href="#${view}/${n.id}" data-go="${view}" data-id="${n.id}">${inner}</a>`;
  // what the user owes, in the item's own words (a waiting thread's reason), on the row, the card and the box
  const owing = n => n.state === 'waiting' && n.reason ? `<span class="thr-owes">${esc(n.reason)}</span>` : '';
  const nextText = n => n.next ? `${n.state === 'done' ? 'done' : 'next'}: ${n.next}` : (n.reason || 'no next step recorded');
  const hasAsks = n => n.kind === 'ask' || kids(n.id).some(c => c.kind === 'ask');
  const jump = n => `<span class="thr-jump" role="group" aria-label="Open ${esc(n.title)} in">${(hasAsks(n) ? [...SHOWN_IN, 'answers'] : SHOWN_IN).map(v => `<button type="button" data-go="${v}" data-id="${n.id}">${LABEL[v]}</button>`).join('')}</span>`;

  /* A. outline: the tree; a fold is open while anything under it is not settled, or the path to the selection runs through it */
  const defaultOpen = (n, onPath) => onPath.has(n.id) || (!SETTLED.includes(n.state) && kids(n.id).some(c => !SETTLED.includes(c.state)));
  // the children of a list, the settled ones folded in one line when there are two or more and none is on the path to the selection; the fold's own state is kept by its key
  const outlineList = (list, key, onPath) => {
    const dead = list.filter(c => SETTLED.includes(c.state) && !onPath.has(c.id) && c.id !== sel);
    if (dead.length < 2) return list.map(c => outlineNode(c, onPath)).join('');
    const open = folds.get(key) ?? false;
    const fold = `<li class="thr-settled"><details data-id="${key}"${open ? ' open' : ''}><summary class="thr-node is-dim"><span class="thr-tw" aria-hidden="true"></span><span class="thr-t"><span class="thr-l1"><span class="thr-ttl">${dead.length} settled</span></span></span></summary><ul>${dead.map(c => outlineNode(c, onPath)).join('')}</ul></details></li>`;
    return list.filter(c => !dead.includes(c)).map(c => outlineNode(c, onPath)).join('') + fold;
  };
  const outlineNode = (n, onPath) => {
    const ch = kids(n.id);
    const cls = ['thr-node', n.id === sel ? 'is-sel' : '', onPath.has(n.id) && n.id !== sel ? 'is-onpath' : '',
      SETTLED.includes(n.state) && n.id !== sel ? 'is-dim' : '', n.state === 'parked' ? 'is-parked' : '', n.state === 'dropped' ? 'is-dropped' : ''].filter(Boolean).join(' ');
    const cur = n.id === sel ? ' aria-current="true"' : '';
    const body = `<span class="thr-tw" aria-hidden="true"></span><span class="thr-t"><span class="thr-l1">${code(n)} ${pin(n)} ${link(n, `<span class="thr-ttl">${esc(n.title)}</span>`)}</span><span class="thr-l2"><span class="thr-nx">${esc(nextText(n))}</span>${owing(n)}${waitAge(n)}${trig(n)}${flag(n)}</span></span><span class="thr-meta">${att(n)}${badge(n)}${sentMark(n)}${markSmall(n)}${chip(n)}${insideNote(n)}</span>`;
    if (!ch.length) return `<li class="leaf"><div class="${cls}"${cur}>${body}</div></li>`;
    const open = folds.has(n.id) ? folds.get(n.id) : defaultOpen(n, onPath);
    return `<li><details data-id="${n.id}"${open ? ' open' : ''}><summary class="${cls}"${cur}>${body}</summary><ul>${outlineList(ch, `settled:${n.id}`, onPath)}</ul></details></li>`;
  };
  const renderOutline = () => {
    const onPath = new Set(path(sel).map(n => n.id));
    const roots = model.nodes.filter(n => !n.parent);
    return `<ul class="thr-tree">${outlineList(roots, 'settled:', onPath)}</ul>`;
  };

  /* B. focus: the path from the root, the thread large, what is inside it, what waits */
  const miniCard = (n, extra) => `<div class="thr-mini"><span class="thr-mhead">${chip(n)} ${code(n)} ${pin(n)} ${insideNote(n)} ${badge(n)} ${trig(n)} ${flag(n)} ${att(n)}</span>${link(n, esc(n.title))}<span class="thr-nx">${esc(extra ?? nextText(n))}</span>${extra === undefined ? owing(n) : ''}</div>`;
  const renderFocus = () => {
    const cur = byId[sel], p = path(sel), parent = byId[cur.parent];
    const mates = (parent ? kids(parent.id) : model.nodes.filter(n => !n.parent)).filter(x => x.id !== cur.id && !SETTLED.includes(x.state));
    const more = mates.length - CAP, upTo = (parent || cur).id;
    const inside = kids(cur.id).filter(x => x.kind !== 'ask'), asked = kids(cur.id).filter(x => x.kind === 'ask');
    const waiting = model.nodes.filter(x => x.state === 'waiting');
    return `<div class="thr-focus">
      <div class="thr-crumbs">${p.map((n, i) => `${i ? '<span aria-hidden="true">›</span>' : ''}<span class="c${n.id === sel ? ' cur' : ''}">${code(n)} ${n.id === sel ? esc(n.title) : link(n, esc(n.title))}</span>`).join('')}</div>
      <div class="thr-focus-main">
        <div class="thr-col"><h3>${parent ? 'Also under ' + esc(parent.title) : 'Other goals'}</h3>${mates.slice(0, CAP).map(n => miniCard(n)).join('') || '<p class="thr-nx">none open</p>'}${more > 0 ? `<p class="thr-nx"><a href="#outline/${upTo}" data-go="outline" data-id="${upTo}">+${more} more</a></p>` : ''}</div>
        <div class="thr-col"><h3>Selected thread</h3>
          <div class="thr-big">${chip(cur)}${trig(cur)}${flag(cur)}${insideNote(cur)}${pin(cur)}${att(cur)}<span class="thr-bigttl">${esc(cur.title)}</span>
            <div class="thr-nx">${esc(nextText(cur))}</div>
            ${cur.ret ? `<div class="thr-nx thr-ret">come back to: ${esc(cur.ret)}</div>` : ''}
            ${cur.next && cur.reason ? `<div class="thr-nx">${esc(cur.reason)}</div>` : ''}
            ${cur.id !== model.here && here() ? `<div class="thr-btns"><button type="button" data-go="focus" data-id="${model.here}">Back to where you are</button></div>` : ''}
            ${cur.kind === 'ask' ? `<div class="thr-btns"><button type="button" data-go="answers" data-id="${cur.id}">Read the answer</button></div>` : ''}
            <div class="thr-also">Show it in ${jump(cur)}</div>
          </div>
          ${asked.length ? `<h3>Your asks</h3>${asked.map(a => `<div class="thr-ask${a.unread ? ' is-unread' : ''}"><span class="thr-mhead">${chip(a)} ${code(a)} ${badge(a)}</span>${esc(a.title)}<span class="thr-nx">${esc(a.reason || '')}</span><a href="#answers/${a.id}" data-go="answers" data-id="${a.id}">Read the answer</a>${markSmall(a)}</div>`).join('')}` : ''}
          <h3>Inside it</h3>${inside.map(n => miniCard(n)).join('') || '<p class="thr-nx">nothing inside</p>'}</div>
        <div class="thr-col"><h3>Waiting</h3>${waiting.map(n => miniCard(n, n.reason || nextText(n))).join('') || '<p class="thr-nx">nothing waits</p>'}</div>
      </div></div>`;
  };

  /* C. map: boxes in an SVG, placed by ThreadsLayout; a code is its popovers' anchor, a title opens Focus, a fold button closes or opens what is under a thread */
  // STOPGAP for the items the ledger gives no parent: they hang directly under a goal (the first, for a noticed line or an ask that sits under no item), which no screen holds, so the map folds a goal's unparented children under one group node by kind. An item with a parent of its own stands under it, at its real depth; the outline and the board do not group.
  const GROUP = {piece: 'pieces', question: 'questions', noticed: 'noticed', ask: 'asks'};
  let mapById = {};
  const stateWord = n => n.state + (trigShown(n) ? ` · trigger ${n.trigger.state}` : '') + (n.inside ? ` · ${n.inside} live inside` : '') + (flagsOf(n).length ? ' · flagged' : '');
  const insideNote = n => n.inside ? `<span class="thr-inside">· ${n.inside} live inside</span>` : '';
  const mapModel = () => {
    const roots = new Set(model.nodes.filter(n => !n.parent).map(n => n.id));
    const groups = new Map(), out = [];
    for (const n of model.nodes) {
      if (!n.parent || !roots.has(n.parent) || n.parented) { out.push({...n, word: stateWord(n)}); continue; }
      const gid = `${n.parent}/${n.kind}`;
      if (!groups.has(gid)) groups.set(gid, {id: gid, group: true, kind: n.kind, title: '', state: 'group', parent: n.parent, children: []});
      groups.get(gid).children.push(n.id);
      out.push({...n, parent: gid, word: stateWord(n)});
    }
    const under = new Map();
    for (const g of groups.values()) under.set(g.parent, [...(under.get(g.parent) || []), g.id]);
    for (const g of groups.values()) g.word = `${g.children.length} ${GROUP[g.kind]}`;
    return [...out.map(n => under.has(n.id) ? {...n, children: under.get(n.id)} : n), ...groups.values()];
  };
  // the ids the path to the selection runs through, a goal's group among them
  const mapPath = () => {
    const ids = new Set();
    for (const n of path(sel)) { ids.add(n.id); if (n.parent && !n.parented && !byId[n.parent].parent) ids.add(`${n.parent}/${n.kind}`); }
    return ids;
  };
  const mapIsOpen = (n, onPath) => mapOpen.has(n.id) ? mapOpen.get(n.id) : n.group ? onPath.has(n.id) : defaultOpen(n, onPath);
  const scode = (n, x, y, w) => `<g class="thr-scode" data-id="${n.id}" tabindex="0" role="button" aria-haspopup="dialog" aria-label="${esc(n.id + ', ' + n.title)}"><rect class="bg" x="${x}" y="${y}" width="${w}" height="18" rx="4"/><text x="${x + w / 2}" y="${y + 13}" text-anchor="middle">${n.id}</text></g>`;
  const foldButton = (n, b, x, y) => b.hasKids ? `<g class="thr-fold" data-fold="${n.id}" data-id="${n.id}" tabindex="0" role="button" aria-expanded="${!b.hidden}" aria-label="${b.hidden ? 'Unfold' : 'Fold'} ${esc(n.group ? n.word : n.title)}"><rect x="${x + b.w + 4}" y="${y + b.h / 2 - 10}" width="20" height="20" rx="10"/><text x="${x + b.w + 14}" y="${y + b.h / 2 + 4.5}" text-anchor="middle">${b.hidden ? '+' : '−'}</text></g>` : '';
  const mapNode = (b, onPath) => {
    const n = mapById[b.id], x = b.x, y = b.y;
    if (n.group) return `<g class="thr-gnode is-group"><rect class="box" x="${x}" y="${y}" width="${b.w}" height="${b.h}" rx="7"/><text class="hd" x="${x + 12}" y="${y + b.h / 2 + 4}">${esc(n.word)}</text>${foldButton(n, b, x, y)}</g>`;
    const cls = ['thr-gnode', `is-${n.state}`, n.id === sel ? 'is-sel' : '', onPath.has(n.id) && n.id !== sel ? 'is-onpath' : ''].filter(Boolean).join(' ');
    const word = n.word + (b.hidden ? ` ▸ +${b.hidden}` : '');
    const lines = b.lines.map((l, i) => `<text class="ttl" x="${x + 10}" y="${y + 38 + i * 15}">${esc(l)}</text>`).join('');
    const spin = n.id === model.here ? `<g class="thr-spin"><rect x="${x + b.w - 98}" y="${y - 9}" width="92" height="17" rx="8.5"/><text x="${x + b.w - 52}" y="${y + 3.5}" text-anchor="middle">◉ you are here</text></g>` : '';
    const u = unreadIn(n);
    const ub = u ? `<g class="thr-ubadge"><circle cx="${x + b.w - 14}" cy="${y + b.h - 13}" r="9"/><text x="${x + b.w - 14}" y="${y + b.h - 9}" text-anchor="middle"><title>${u} unread</title>${u}</text></g>` : '';
    return `<g class="${cls}"${n.id === sel ? ' aria-current="true"' : ''}><rect class="box" x="${x}" y="${y}" width="${b.w}" height="${b.h}" rx="7"/>${scode(n, x + 8, y + 6, b.codeW)}<text class="hd" x="${x + 16 + b.codeW}" y="${y + 19}">${esc(word)}</text><a href="#map/${n.id}" data-go="map" data-id="${n.id}">${lines}</a>${ub}${spin}${attSvg(n, x + 8, y + b.h - 4)}${foldButton(n, b, x, y)}</g>`;
  };
  const renderMap = () => {
    const onPath = mapPath(), pathEdge = new Set(path(sel).map(n => n.id));
    const nodes = mapModel();
    mapById = Object.fromEntries(nodes.map(n => [n.id, n]));
    const lay = ThreadsLayout.map(nodes, id => mapIsOpen(mapById[id], onPath), onPath);
    const edges = lay.edges.map(e => `<path class="thr-edge${pathEdge.has(e.to) ? ' is-path' : ''}" d="M${e.x1} ${e.y1} C ${e.x1 + 22} ${e.y1}, ${e.x2 - 22} ${e.y2}, ${e.x2} ${e.y2}"/>`).join('');
    const rt = path(sel)[0], rb = lay.boxes.find(x => x.id === rt.id) || {y: 0};
    const short = rt.title.length > 16 ? rt.title.slice(0, 15) + '…' : rt.title;
    // the root's chip in a gutter beside the scrolling box, not over it, so it covers no box; mapScroll shows the gutter only when the path does not fit the box
    const chip = `<div class="thr-rootgut" hidden><button type="button" class="thr-rootchip" data-root="${rt.id}" data-y="${rb.y + 18}" style="margin-block-start:${rb.y + 18}px" aria-label="Back to the root of the path, ${esc(rt.id + ', ' + rt.title)}"><b>${rt.id}</b> ${esc(short)}</button></div>`;
    return `<div class="thr-mapwrap">${chip}<div class="thr-mapbox"><svg class="thr-map" role="group" aria-label="Thread map" viewBox="0 0 ${lay.width} ${lay.height}" width="${lay.width}" height="${lay.height}">${edges}${lay.boxes.map(b => mapNode(b, onPath)).join('')}</svg></div></div>`;
  };

  /* D. board: a column per state, each card its code, title and next step; a long column shows CAP and "+k more" */
  const boardCard = n => `<div class="thr-mini${n.id === sel ? ' is-sel' : ''}"${n.id === sel ? ' aria-current="true"' : ''}><span class="thr-mhead">${code(n)} ${pin(n)} ${insideNote(n)} ${badge(n)} ${sentMark(n)} ${trig(n)} ${flag(n)} ${markSmall(n)} ${att(n)}</span>${link(n, esc(n.title))}<span class="thr-l2"><span class="thr-nx">${esc(nextText(n))}</span>${owing(n)}</span></div>`;
  const renderBoard = () => `<div class="thr-board">${ThreadsLayout.board(model.nodes, STATES, CAP, boardOpen).map(c => `<section class="thr-bcol" aria-label="${c.state}, ${c.items.length}">
      <h3>${chip({state: c.state})} <span class="thr-count">${c.items.length}</span></h3>
      ${c.shown.map(boardCard).join('') || '<p class="thr-nx">none</p>'}
      ${c.more > 0 ? `<button type="button" class="thr-more" data-more="${c.state}" data-id="more-${c.state}">+${c.more} more</button>` : c.open && c.items.length > CAP ? `<button type="button" class="thr-more" data-more="${c.state}" data-id="more-${c.state}">show fewer</button>` : ''}
    </section>`).join('')}</div>`;

  /* E. answers: every ask, settled first then oldest first (the server's order), the chosen one read in full; opening never marks it read */
  // an ask says what every thread says: its state word, and why it stands there ("the session's turn", "answer unread", "read", "acted on")
  const askChip = a => `${chip(byId[a.id])}${a.unread ? ' <span class="thr-badge">unread</span>' : ''} <span class="thr-nx">${esc(byId[a.id].reason || '')}</span>`;
  const chosenAsk = () => askById[sel] || (model.asks || []).find(a => a.thread === sel) || null;
  const expanded = new Set();
  // whether a Mark read of this ask is sent, a session not yet having filed it
  const askSent = id => { const a = askById[id]; return !!(a && (a.sent || sentHere.has(id))); };
  // the small Mark read of a row, a card or a band entry: only an ask whose answer is unread has one; sent, it says so
  const markSmall = n => {
    if (n.kind !== 'ask' || !n.unread) return '';
    return askSent(n.id) ? '<span class="thr-sent-tag">Marked read: the session files it</span>'
      : `<button type="button" class="thr-mark thr-btn is-small" data-mark="${n.id}" data-id="${n.id}" title="Mark the answer ${n.id} read; opening it never does">Mark read</button>`;
  };
  const markButton = a => {
    if (!a.unread) return '';
    const sent = a.sent || sentHere.has(a.id);
    return `<div class="thr-btns"><button type="button" class="thr-mark" data-mark="${a.id}" data-id="${a.id}"${sent ? ' aria-disabled="true"' : ''}>${sent ? 'Marked read: the session files it' : 'Mark read'}</button></div>`;
  };
  // an ask: its words, its answer clamped to three lines (Show all opens it), one Mark read; the selected one reads in the pane
  const answerCard = a => {
    const cur = a.id === sel, long = (a.answer || '').length > 220, open = expanded.has(a.id);
    return `<article class="thr-acard${cur ? ' is-sel' : ''}${a.unread ? ' is-unread' : ''}"${cur ? ' aria-current="true"' : ''}>
      <div class="thr-mhead">${code(a)} ${askChip(a)} <span class="thr-nx">asked ${fmt(a.asked)}</span></div>
      <p class="thr-atitle"><a href="#answers/${a.id}" data-go="answers" data-id="${a.id}">${esc(a.title)}</a></p>
      <p class="thr-yours"><q>${esc(a.quote)}</q></p>
      ${a.answer ? `<p class="${open ? 'thr-full' : 'thr-clamp'}">${esc(a.answer)}</p>${long ? `<button type="button" class="thr-expand" data-expand="${a.id}" data-id="${a.id}" aria-expanded="${open}">${open ? 'Show less' : 'Show all'}</button>` : ''}` : `<p class="thr-nx">${esc(a.state === 'asked' ? "the session's turn: it owes you an answer" : byId[a.id].reason)}</p>`}
      ${a.unread && !cur ? markButton(a) : (a.unread ? '<p class="thr-nx">Read it in the pane, where Mark read is.</p>' : '')}
    </article>`;
  };
  const renderAnswers = () => {
    const asks = model.asks || [];
    if (!asks.length) return '<p class="thr-nx">You have asked nothing yet.</p>';
    const unread = asks.filter(a => a.unread), todo = unread.filter(a => !(a.sent || sentHere.has(a.id)));
    const threads = [...new Set(asks.map(a => a.thread))].sort((x, y) => unread.filter(a => a.thread === y).length - unread.filter(a => a.thread === x).length);
    return `<div class="thr-answers"><p class="thr-asum"><b>You asked ${asks.length} thing${asks.length > 1 ? 's' : ''}.</b> ${unread.length} answer${unread.length === 1 ? '' : 's'} unread. ${todo.length > 1 ? `<button type="button" class="thr-btn is-small" data-markall="1">Mark all ${todo.length} read</button>` : ''}</p>
      ${markError ? `<p class="thr-error" role="alert">${esc(markError)}</p>` : ''}
      <p class="thr-order">Grouped by the thread each ask sits under, the threads with unread answers first. Opening an answer never marks it read; only a button does.</p>
      ${threads.map(t => { const of = byId[t]; return `<section class="thr-agroup"><h3>${of ? `Under <a href="#answers/${of.id}" data-go="answers" data-id="${of.id}">${code(of)} ${esc(of.title)}</a> ${att(of)}` : 'Under no thread'}</h3>${asks.filter(a => a.thread === t).map(answerCard).join('')}</section>`; }).join('')}</div>`;
  };

  const RENDER = {outline: renderOutline, map: renderMap, focus: renderFocus, board: renderBoard, answers: renderAnswers};

  /* focus: put it back on the same element (by data-id and kind) after a redraw, or on the view's heading */
  const kindOf = el => ['thr-code', 'thr-ttl', 'thr-scode', 'thr-fold', 'thr-more', 'thr-pick', 'thr-mark', 'thr-att'].find(c => el.classList.contains(c)) || '';
  const keyOf = el => {
    const id = el.dataset?.id || el.closest?.('[data-id]')?.dataset.id;
    return id ? [el.tagName, id, el.dataset.go || '', kindOf(el)].join('|') : null;
  };
  const findByKey = (box, key) => key && [...box.querySelectorAll('*')].find(e => keyOf(e) === key);
  const keepFocus = fn => {
    const a = document.activeElement, inRoot = !!(a && a.closest && a.closest('.thr-view'));
    const key = inRoot ? keyOf(a) : null;
    fn();
    const cur = [...root.querySelectorAll('.thr-view:not([hidden])')];
    const same = cur.map(c => findByKey(c, key)).find(Boolean);
    if (same) same.focus({preventScroll: true});
    else if (inRoot && cur[0]) cur[0].querySelector('h2').focus({preventScroll: true});
  };

  /* what the page notes of its use: the view shown, the card opened */
  const note = fields => {
    const token = root.dataset.token, url = root.dataset.record;
    if (!token || !url) return;
    fetch(url, {method: 'POST', credentials: 'same-origin', keepalive: true,
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: new URLSearchParams({token, ...fields})}).catch(() => {});
  };

  /* "Mark read": the viewer's own form post, a read entry on the ask; the session files it, so the ask stays unread until then */
  const markOne = async id => {
    try {
      const r = await fetch(root.dataset.say, {method: 'POST', credentials: 'same-origin', redirect: 'manual',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: new URLSearchParams({token: root.dataset.token, ref: id})});
      if (r.type === 'opaqueredirect' || r.ok) { sentHere.add(id); return true; }
      markError = `Not sent (${r.status}): ${(await r.text()).replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 160)}`;
    } catch (e) { markError = 'Not sent: the viewer did not answer.'; }
    return false;
  };
  const markRead = async el => {
    if (el.getAttribute('aria-disabled') === 'true') return;
    markError = null;
    await markOne(el.dataset.mark);
    render();
  };
  // every answer still to mark, one entry each, in the order shown
  const markAll = async () => {
    markError = null;
    for (const a of (model.asks || [])) if (a.unread && !(a.sent || sentHere.has(a.id)) && !(await markOne(a.id))) break;
    render();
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

  // the threads the ledger flags, for the band's panel (threads_band.js)
  const flagged = () => model.nodes.filter(n => flagsOf(n).length);
  // the second view beside the first where the window has room for two (100rem): the Board takes both columns alone
  const PARTNER = {outline: 'map', map: 'outline', focus: 'outline', answers: 'outline', record: 'outline'};
  const twoViews = matchMedia('(min-width: 100rem)');
  const shownViews = () => [view, ...(twoViews.matches && PARTNER[view] ? [PARTNER[view]] : [])];
  const drawBody = v => {
    const body = root.querySelector(`.thr-view[data-view="${v}"] [data-body]`);
    if (!RENDER[v]) return;
    const was = body.querySelector('.thr-mapbox');
    const kept = was && sel === mapSel ? [was.scrollLeft, was.scrollTop] : null;
    body.innerHTML = RENDER[v]();
    body.querySelector('.is-sel')?.scrollIntoView({block: 'nearest', inline: 'nearest'});
    if (v === 'map') { mapScroll(body.querySelector('.thr-mapbox'), kept); mapSel = sel; }
  };
  function draw() {
    parseHash();
    if (!sel) return;
    if (sel !== lastSel) {
      for (const n of path(sel).slice(0, -1)) folds.set(n.id, true);
      for (const id of mapPath()) if (id !== sel) mapOpen.set(id, true);
      const column = model.nodes.filter(x => x.state === byId[sel].state);
      if (column.findIndex(x => x.id === sel) >= CAP) boardOpen.add(byId[sel].state);
      lastSel = sel;
    }
    const want = `#${view}/${sel}`;
    if (location.hash !== want) history.replaceState(null, '', want);
    const showing = shownViews();
    for (const s of root.querySelectorAll('.thr-view')) s.hidden = !showing.includes(s.dataset.view);
    for (const a of root.querySelectorAll('.thr-tabs a')) {
      if (a.dataset.view === view) a.setAttribute('aria-current', 'page'); else a.removeAttribute('aria-current');
    }
    const unread = unreadTotal();
    root.querySelector('[data-unread-count]').textContent = unread ? `${unread} unread` : '';
    for (const v of showing) drawBody(v);
    if (shown !== view) { shown = view; note({event: 'view-opened', detail: view}); }
    root.dispatchEvent(new CustomEvent('thr:drawn', {bubbles: false}));
  }
  // the map's own box: where the user had scrolled it, else the selection and the path's root brought in (scrollIntoView does not reach an SVG element inside a scrolling box in every browser). The path fits the box: it starts at the root. It does not: a gutter beside the box (as wide as the root's chip plus its padding, so no box lies under the chip) holds the chip, and the selection comes fully into the narrowed box (its right edge plus MAP_PAD); the chip scrolls back to the root
  let mapSel = null;
  const MAP_PAD = 16;
  const mapScroll = (box, kept) => {
    if (!box) return;
    const gut = box.parentElement.querySelector('.thr-rootgut'), chip = gut?.querySelector('.thr-rootchip');
    const at = box.querySelector('.is-sel .box'), top = chip && box.querySelector(`.thr-scode[data-id="${chip.dataset.root}"]`)?.closest('.thr-gnode').querySelector('.box');
    if (!at || !top) { if (kept) [box.scrollLeft, box.scrollTop] = kept; return; }
    const a = box.getBoundingClientRect(), x = e => e.getBoundingClientRect().left - a.left + box.scrollLeft;
    const rootL = x(top), selR = x(at) + at.getBoundingClientRect().width;
    // the gutter is hidden as drawn, so clientWidth is the whole width here
    gut.hidden = selR + MAP_PAD - (rootL - MAP_PAD) <= box.clientWidth;
    if (kept) [box.scrollLeft, box.scrollTop] = kept;
    else box.scrollLeft = gut.hidden ? rootL - MAP_PAD : selR + MAP_PAD - box.clientWidth;
    box.addEventListener('scroll', () => { chip.style.marginBlockStart = `${Number(chip.dataset.y) - box.scrollTop}px`; }, {passive: true});
    chip.style.marginBlockStart = `${Number(chip.dataset.y) - box.scrollTop}px`;
    chip.addEventListener('click', () => {
      box.scrollLeft = rootL - MAP_PAD;
      box.querySelector(`.thr-scode[data-id="${chip.dataset.root}"]`)?.focus({preventScroll: true});
    });
  };
  const render = () => keepFocus(draw);

  /* popovers: a hint on hover or focus of a code, a card on click; both in the top layer, anchored to the code */
  let anchored = null, opener = null, openerKey = null, tipFor = null, cardFor = null;
  // an SVG element is no CSS box, so a popover anchors to a box laid over it in the map's own box
  const anchorBox = el => {
    if (!(el instanceof SVGElement)) return el;
    const box = el.closest('.thr-mapbox'), at = el.getBBox();
    let proxy = box.querySelector('.thr-anchor');
    if (!proxy) { proxy = document.createElement('span'); proxy.className = 'thr-anchor'; proxy.setAttribute('aria-hidden', 'true'); box.append(proxy); }
    proxy.style.cssText = `left:${at.x}px;top:${at.y}px;width:${at.width}px;height:${at.height}px`;
    return proxy;
  };
  const anchorTo = (pop, el) => {
    if (anchored) anchored.style.anchorName = '';
    anchored = anchorBox(el);
    anchored.style.anchorName = '--thr-pop';
  };
  const hintHTML = n => `<b>${n.id} · ${esc(n.title)}</b>${n.state}${n.reason ? ' — ' + esc(n.reason) : ''}<br>${esc(n.next ? 'next: ' + n.next : 'no next step recorded')}<br>${n.touched ? 'touched ' + age(n.touched) : 'no time recorded'}<br><i>click for more · keys 1 to 6 switch view · Esc dismisses</i>`;
  const cardHTML = n => {
    const ch = kids(n.id), p = path(n.id);
    return `<header>${chip(n)} ${pin(n)} ${plainId(n)} <b>${esc(n.title)}</b><button type="button" class="x" popovertarget="thr-card" popovertargetaction="hide" aria-label="Close">×</button></header>
      <dl>
        <dt>Path</dt><dd>${p.map(x => x.id === n.id ? esc(x.title) : link(x, esc(x.title))).join(' › ')}</dd>
        <dt>State</dt><dd>${n.state}${n.reason ? ' — ' + esc(n.reason) : ''}</dd>
        ${n.trigger ? `<dt>Trigger</dt><dd>${n.trigger.state}: ${esc(n.trigger.spec)}${n.trigger.at ? ', ' + when(n.trigger.at) : ''} ${pickup(n)}</dd>` : ''}
        ${flagsOf(n).length ? `<dt>Flagged</dt><dd>${flagsOf(n).map(f => esc(f.text)).join('<br>')}</dd>` : ''}
        <dt>Next</dt><dd>${esc(n.next || 'none recorded')}</dd>
        <dt>Return point</dt><dd>${esc(n.ret || 'none recorded')}</dd>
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
    if (n.ret) note({event: 'return-point-shown', ref: n.id, detail: n.kind});
  };
  const closeCardQuietly = () => { opener = null; openerKey = null; try { card.hidePopover(); } catch (e) {} };
  card.addEventListener('toggle', e => {
    if (e.newState !== 'closed') return;
    cardFor = null;
    if (!openerKey) return;
    const el = opener?.isConnected ? opener : [...root.querySelectorAll('.thr-view:not([hidden])')].map(c => findByKey(c, openerKey)).find(Boolean);
    opener = null; openerKey = null;
    el?.focus({preventScroll: true});
  });

  const toggleFold = el => {
    const n = mapById[el.dataset.fold];
    if (!n) return;
    mapOpen.set(n.id, !mapIsOpen(n, mapPath()));
    render();
  };

  /* one delegated handler: titles, jump buttons and links navigate, codes open their card */
  document.addEventListener('click', e => {
    if (!e.target.closest) return;
    const g = e.target.closest('[data-go]');
    if (g && (root.contains(g) || card.contains(g))) { e.preventDefault(); hideTip(); closeCardQuietly(); go(g.dataset.go === '@' ? view : g.dataset.go, g.dataset.id); return; }
    const c = e.target.closest(CODE);
    if (c && root.contains(c)) { e.preventDefault(); openCard(c); return; }
    const f = e.target.closest('[data-fold]');
    if (f && root.contains(f)) { e.preventDefault(); toggleFold(f); return; }
    const ma = e.target.closest('[data-markall]');
    if (ma && root.contains(ma)) { e.preventDefault(); markAll(); return; }
    const ex = e.target.closest('[data-expand]');
    if (ex && root.contains(ex)) { e.preventDefault(); const id = ex.dataset.expand; if (expanded.has(id)) expanded.delete(id); else expanded.add(id); render(); return; }
    const mk = e.target.closest('[data-mark]');
    if (mk && root.contains(mk)) { e.preventDefault(); markRead(mk); return; }
    const m = e.target.closest('[data-more]');
    if (m && root.contains(m)) { e.preventDefault(); const st = m.dataset.more; if (boardOpen.has(st)) boardOpen.delete(st); else boardOpen.add(st); render(); return; }
    const t = e.target.closest('.thr-tabs a');
    if (t) { e.preventDefault(); if (t.getAttribute('aria-disabled') === 'true') return; hideTip(); closeCardQuietly(); go(t.dataset.view); }
  });
  root.addEventListener('mouseover', e => { const c = e.target.closest(CODE); if (c) showTip(c); });
  root.addEventListener('mouseout', e => { if (e.target.closest(CODE)) hideTip(); });
  root.addEventListener('focusin', e => { const c = e.target.closest(CODE); if (c) showTip(c); });
  root.addEventListener('focusout', e => { if (e.target.closest(CODE)) hideTip(); });
  document.addEventListener('keydown', e => {
    if (e.key === 'Escape' && tipFor) hideTip();
    const c = e.target.closest?.(CODE);
    if (c && root.contains(c) && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); openCard(c); return; }
    const a = e.target.closest?.('g.thr-att');
    if (a && root.contains(a) && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); a.dispatchEvent(new MouseEvent('click', {bubbles: true, cancelable: true})); return; }
    const f = e.target.closest?.('[data-fold]');
    if (f && root.contains(f) && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); toggleFold(f); return; }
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

  // what threads_pane.js reads and asks of this script
  window.Threads = {
    root, model: () => model, byId: id => byId[id], sel: () => sel, view: () => view,
    path, go, render, nodes: () => model.nodes, markSmall, askSent, att, flagged, flagWord, flagsOf, shownViews
  };
  addEventListener('hashchange', render);
  twoViews.addEventListener('change', render);
  if (load()) render();
})();

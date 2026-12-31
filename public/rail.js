"use strict";

// The rail of the shell (public/shell.css), drawn from the index's model
// (GET /model, lib/ledger_viewer/render/index_model.rb): the one renderer
// of the squares of the collapsed rail, of the ledgers' tree, of what
// waits on the user and of Resume, on the ledger page and on the index.
// The page embeds the model it was drawn with (script[data-rail-data]);
// a change to any ledger fetches it again, once, with If-None-Match, and
// draws what changed when the answer is 200 (nothing on 304), keeping the
// scroll and the focus. Each place the rail draws in is a slot,
// [data-rail-slot]: minis (the squares), full (the open rail of a ledger
// page: the tree, the queue, Resume), resume (the index's Resume, whose
// queue is the index's own). The codes are public/item_code.js's.
(() => {
  const data = document.querySelector('script[data-rail-data]');
  if (!data) return;
  const esc = s => ItemCode.esc(s);
  const here = document.getElementById('threads')?.dataset.lid || '';

  const marker = (counts, id, lid) => Attachments.button(counts, id, ` data-att-lid="${lid}"`);

  /* what a row says of an item */
  let nodes = new Map();
  const code = (node, id) => {
    const f = node.facts?.[id] || {};
    return ItemCode.html(id, {state: f.state, title: f.title, reason: f.reason, next: f.next_step, touched: f.touched, risk: f.risk, plan: f.plan, inert: true});
  };
  // the address of an item: the answers view for an ask, the outline for the rest
  const link = (lid, id, view) => `href="/l/${lid}#${view || (id.startsWith('U') ? 'answers' : 'outline')}/${esc(id)}" data-lid="${lid}" data-item="${esc(id)}"`;
  const pad = n => String(n).padStart(2, '0');
  // "HH:MM" for today, else "YYYY-MM-DD"
  const when = ms => {
    const t = new Date(ms);
    if (t.toDateString() === new Date().toDateString()) return `${pad(t.getHours())}:${pad(t.getMinutes())}`;
    return `${t.getFullYear()}-${pad(t.getMonth() + 1)}-${pad(t.getDate())}`;
  };
  // two letters stand for a ledger in the collapsed rail
  const short = name => {
    const two = [...name.matchAll(/[\p{L}\p{M}\p{Nd}]/gu)].slice(0, 2).map(m => m[0]).join('');
    const [first = '', ...rest] = Array.from(two);
    return first.toUpperCase() + rest.join('').toLowerCase();
  };
  const waiting = n => n.figures.waiting;

  /* the squares, the tree, the queue, Resume */
  const mini = n => `<li><a href="/l/${n.lid}"${n.lid === here ? ' aria-current="page"' : ''} title="${esc(n.name)}: ${waiting(n)} waiting on you"><span class="rm-n">${esc(short(n.name))}</span>${waiting(n) > 0 ? `<span class="rm-c">◆ ${waiting(n)}</span>` : ''}</a></li>\n`;
  const branch = b => {
    const n = nodes.get(b.lid), subs = b.subs.map(branch).join('');
    return `<li><a href="/l/${n.lid}"${n.lid === here ? ' aria-current="page"' : ''}><span class="rt-n">${esc(n.name)}</span>${waiting(n) > 0 ? `<span class="rt-c">◆ ${waiting(n)}</span>` : ''}</a>${subs ? `<ul>${subs}</ul>` : ''}</li>\n`;
  };
  const tree = item => item.family === undefined ? branch(item) : `<li><span class="rt-fam">${esc(item.family)}</span><ul>${item.branches.map(branch).join('')}</ul></li>`;
  const entry = (n, e) => `<li><a class="rq-link" ${link(n.lid, e.id, e.view)} title="${esc(e.tag)}">${code(n, e.id)} <span class="rq-title">${esc(e.title)}</span></a>${marker(e.attach, e.id, n.lid)}</li>\n`;
  const group = n => `<li class="rq-group"><a class="rq-name" href="/l/${n.lid}">${esc(n.name)}</a> <span class="st is-waiting">◆ ${waiting(n)}</span>\n<ul>${n.waits.owed.map(e => entry(n, e)).join('')}</ul></li>\n`;
  const queue = lids => lids.length ? `<ul class="rail-queue">${lids.map(l => group(nodes.get(l))).join('')}</ul>` : '<p class="lede">Nothing waits on you.</p>';
  const row = found => {
    const n = nodes.get(found.lid), pin = n.pin;
    return `<li class="res"><span class="res-proj">${esc(found.name)}</span><a class="res-item pk" ${link(n.lid, pin.id)}>${code(n, pin.id)} ${esc(pin.title)}</a><span class="res-when">${when(pin.at)}${marker(pin.attach, pin.id, n.lid)}</span></li>\n`;
  };
  const resume = found => found.length ? `<ul class="resume">${found.map(row).join('')}</ul>` : '<p class="lede">No session has written in a ledger yet.</p>';

  const built = {
    minis: rail => rail.minis.map(l => mini(nodes.get(l))).join(''),
    full: rail => `<h2>Ledgers</h2>\n<ul class="rail-tree">${rail.tree.map(tree).join('')}</ul>\n<h2>Waiting on you</h2>\n${queue(rail.queue)}\n<h2>Resume</h2>\n${resume(rail.resume)}\n`,
    resume: rail => resume(rail.resume)
  };

  /* drawing keeps what the user holds: the focus, on the same row or marker, and the scroll of the rail */
  const FOCUSABLE = 'a[href], button';
  const held = slot => {
    const at = document.activeElement;
    if (!at || at === document.body || !slot.contains(at)) return null;
    return {href: at.getAttribute('href'), item: at.dataset.item, att: at.dataset.att, lid: at.dataset.attLid, index: [...slot.querySelectorAll(FOCUSABLE)].indexOf(at)};
  };
  const same = (el, was) => el.getAttribute('href') === was.href && el.dataset.item === was.item && el.dataset.att === was.att && el.dataset.attLid === was.lid;
  const refocus = (slot, was) => {
    if (!was) return;
    const all = [...slot.querySelectorAll(FOCUSABLE)];
    const to = all.find(el => same(el, was)) || all[Math.min(Math.max(was.index, 0), all.length - 1)];
    to?.focus({preventScroll: true});
  };
  const drawn = new Map();
  const draw = model => {
    nodes = new Map(model.ledgers.map(n => [n.lid, n]));
    const rail = document.getElementById('rail');
    const [top, inner] = [rail?.scrollTop ?? 0, rail?.querySelector('.rail-full')?.scrollTop ?? 0];
    for (const slot of document.querySelectorAll('[data-rail-slot]')) {
      const name = slot.dataset.railSlot, html = built[name]?.(model.rail);
      if (html === undefined || drawn.get(slot) === html) continue;
      const was = held(slot);
      slot.innerHTML = html;
      drawn.set(slot, html);
      refocus(slot, was);
    }
    if (rail) { rail.scrollTop = top; const full = rail.querySelector('.rail-full'); if (full) full.scrollTop = inner; }
  };

  /* a change to any ledger: the model is asked for once, with the tag of the one drawn; 200 draws it, 304 nothing. A change that comes meanwhile asks again when the answer is in */
  let tag = '', busy = false, again = false;
  const follow = async () => {
    if (busy) { again = true; return; }
    busy = true;
    try {
      const r = await fetch(data.dataset.url, {cache: 'no-store', credentials: 'same-origin', headers: {'If-None-Match': tag}});
      if (r.status === 200) {
        const model = JSON.parse(await r.text());
        tag = r.headers.get('ETag') || tag;
        draw(model);
      }
    } catch (e) { /* the next change draws it */ }
    busy = false;
    if (again) { again = false; follow(); }
  };

  const first = JSON.parse(data.textContent);
  tag = `"${first.rev}"`;
  draw(first);
  window.Rail = {follow};
})();

"use strict";

// An item's code in the browser, the one producer of its markup there
// (lib/ledger_viewer/render/item_code.rb draws the same in the server's
// pages): the letter on a pale half, the number on the chip's own,
// coloured by the item's state. An interactive code is a real link,
// `#VIEW/ID` (another ledger's `/l/LID#VIEW/ID`), that a page selects in
// place by registering what answers it (ItemCode.use); a record's code
// (X, F, C, N, D) reveals its record instead. Inside a link of its own a
// code is an inert span and the row is the one target. Both carry the same
// data attributes: code, state, title, reason, next, touched (ISO 8601),
// risk (a piece's N of N/10), plan (the first line of its plan). One tip, drawn
// from them alone, on hover over any code and on focus of a clickable code or
// of the link or button that holds an inert one: one popover for the page.
(() => {
  const STATES = ['unopened', 'live', 'waiting', 'parked', 'done', 'dropped'];
  const RECORD = /^[XFCND]\d+$/;
  const esc = s => String(s ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const klass = state => STATES.includes(state) ? `code is-${state}` : 'code';
  const target = (id, o) => {
    if (o.href) return o.href;
    const at = RECORD.test(id) ? `record/${id}` : `${o.view || 'outline'}/${id}`;
    return o.lid ? `/l/${o.lid}#${at}` : `#${at}`;
  };
  const halves = id => `<span class="l">${esc(id[0])}</span><span class="n">${esc(id.slice(1))}</span>`;
  // the options of a code from a node of the page's model: what its tip says
  const facts = n => ({state: n.state, title: n.title, reason: n.reason, next: n.next, touched: n.touched, risk: n.risk, plan: n.plan});
  const isoOf = t => { const d = t ? new Date(t) : null; return d && !isNaN(d) ? d.toISOString() : ''; };
  // the name a code reads as: its id and title, then what it waits on (o.waits, ids) when it waits
  const label = (id, o) => `aria-label="${esc([o.title ? `${id}, ${o.title}` : id, o.waits?.length ? `waits on ${o.waits.join(', ')}` : ''].filter(Boolean).join(', '))}"`;
  const data = (id, o, named = false) => [`data-code="${esc(id)}"`, named ? label(id, o) : '', STATES.includes(o.state) ? `data-state="${o.state}"` : '',
    ...['title', 'reason', 'next'].map(k => o[k] ? `data-${k}="${esc(o[k])}"` : ''),
    o.touched ? `data-touched="${esc(isoOf(o.touched))}"` : '', o.risk != null && o.risk !== '' ? `data-risk="${esc(o.risk)}"` : '',
    o.plan ? `data-plan="${esc(o.plan)}"` : '',
    o.lid ? `data-lid="${esc(o.lid)}"` : ''].filter(Boolean).join(' ');

  // the code of ID as markup: o = {state, title, reason, next, touched, risk, plan, waits, lid, view, href, inert, attrs}
  const html = (id, o = {}) => {
    if (!/^[A-Z]\d+$/.test(id)) return esc(id);
    const attrs = o.attrs ? ` ${o.attrs}` : '';
    if (o.inert) return `<span class="${klass(o.state)}" ${data(id, o)}${attrs}>${halves(id)}</span>`;
    return `<a class="${klass(o.state)}" href="${esc(target(id, o))}" ${data(id, o, true)}${attrs}>${halves(id)}</a>`;
  };
  // the same in an SVG, at (x, y), W wide: the map's box carries it. A link of the SVG, focusable and read as one
  const svg = (id, o, x, y, w) => {
    const lw = 15;
    return `<a class="${klass(o.state)}" href="${esc(target(id, o))}" ${data(id, o, true)}><rect class="bg" x="${x}" y="${y}" width="${w}" height="18" rx="4"/><rect class="lbg" x="${x}" y="${y}" width="${lw}" height="18" rx="4"/><text class="lt" x="${x + lw / 2}" y="${y + 13}" text-anchor="middle">${esc(id[0])}</text><text class="nt" x="${x + lw + (w - lw) / 2}" y="${y + 13}" text-anchor="middle">${esc(id.slice(1))}</text></a>`;
  };

  /* the tip: one popover for the page, anchored to the code it speaks of */
  let tip = null, tipFor = null, anchored = null;
  const tipBox = () => {
    if (tip) return tip;
    tip = document.createElement('div');
    tip.id = 'code-tip'; tip.setAttribute('popover', 'manual'); tip.setAttribute('role', 'tooltip');
    document.body.append(tip);
    return tip;
  };
  // an SVG element is no CSS box, so a popover anchors to a box laid over it in the map's own box
  const anchorBox = el => {
    if (!(el instanceof SVGElement)) return el;
    const box = el.closest('.thr-mapbox'), at = el.getBBox();
    if (!box) return el.parentElement;
    let proxy = box.querySelector('.thr-anchor');
    if (!proxy) { proxy = document.createElement('span'); proxy.className = 'thr-anchor'; proxy.setAttribute('aria-hidden', 'true'); box.append(proxy); }
    proxy.style.cssText = `left:${at.x}px;top:${at.y}px;width:${at.width}px;height:${at.height}px`;
    return proxy;
  };
  // an age as the page says it: 'just now', '5 min ago', '3 h ago', '4 d ago'
  const age = ms => {
    const m = Math.max(0, Math.round((Date.now() - ms) / 60000));
    if (m < 1) return 'just now';
    if (m < 60) return `${m} min ago`;
    if (m < 2880) return `${Math.round(m / 60)} h ago`;
    return `${Math.round(m / 1440)} d ago`;
  };
  // the one content of a tip, from the code's data attributes alone; a code of no thread (a record's) says its title only
  const say = el => {
    const d = el.dataset, line = (k, text) => `<span class="tip-${k}">${text}</span>`;
    const out = [`<b>${esc(d.code)}${d.title ? ' · ' + esc(d.title) : ''}</b>`];
    if (!d.state) return out[0];
    out.push(line('state', esc(d.state) + (d.reason ? ' — ' + esc(d.reason) : '')));
    out.push(line('next', d.next ? 'next: ' + esc(d.next) : 'no next step recorded'));
    const at = d.touched ? Date.parse(d.touched) : NaN;
    out.push(line('touched', isNaN(at) ? 'no time recorded' : 'touched ' + age(at)));
    if (d.risk) out.push(line('risk', `risk ${esc(d.risk)}/10`));
    if (d.plan) out.push(line('plan', 'plan: ' + esc(d.plan)));
    return out.join('');
  };
  const showTip = (el, owner = el) => {
    const box = tipBox();
    hideTip();
    tipFor = owner;
    box.innerHTML = say(el);
    if (anchored) anchored.style.anchorName = '';
    anchored = anchorBox(el);
    anchored.style.anchorName = '--code-pop';
    owner.setAttribute('aria-describedby', 'code-tip');
    try { box.showPopover(); } catch (e) { /* no popover */ }
  };
  const hideTip = () => {
    if (tipFor) { tipFor.removeAttribute('aria-describedby'); tipFor = null; }
    try { tip?.hidePopover(); } catch (e) { /* none open */ }
  };
  // a code, clickable or inert, under the pointer
  const codeOf = e => e.target.closest?.('.code[data-code]');
  // a code the focus is on: a clickable one, or the first inert one inside the link or button that has the focus
  const focusedCode = e => {
    const c = codeOf(e);
    if (c) return [c, c];
    const row = e.target.closest?.('a, button');
    const inner = row?.querySelector('.code[data-code]');
    return inner ? [inner, row] : null;
  };
  document.addEventListener('mouseover', e => { const c = codeOf(e); if (c) showTip(c, c.closest('a, button') || c); });
  document.addEventListener('mouseout', e => { if (codeOf(e)) hideTip(); });
  document.addEventListener('focusin', e => { const f = focusedCode(e); if (f) showTip(...f); });
  document.addEventListener('focusout', e => { if (focusedCode(e)) hideTip(); });
  document.addEventListener('keydown', e => { if (e.key === 'Escape' && tipFor) hideTip(); });

  /* a click or Enter on a code: the page that registered an answer selects the item in place */
  let answer = null;
  document.addEventListener('click', e => {
    const c = e.target.closest?.('a.code[data-code]');
    if (!c || !answer || e.defaultPrevented || e.button || e.ctrlKey || e.metaKey || e.shiftKey || e.altKey) return;
    if (answer(c.dataset.code, c.dataset.lid || null, c)) { e.preventDefault(); hideTip(); }
  });

  window.ItemCode = {
    STATES, RECORD, html, svg, esc, facts, age,
    isRecord: id => RECORD.test(id),
    hide: hideTip,
    // answer(id, lid, el): true when the page took the code in place, false to let the link go
    use: fn => { answer = fn; },
    // what a record's reveal waits for, set by the page that holds the Record
    pending: null
  };
})();

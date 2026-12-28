"use strict";

// An item's code in the browser, the one producer of its markup there
// (lib/ledger_viewer/render/item_code.rb draws the same in the server's
// pages): the letter on a pale half, the number on the chip's own,
// coloured by the item's state. An interactive code is a real link,
// `#VIEW/ID` (another ledger's `/l/LID#VIEW/ID`), that a page selects in
// place by registering what answers it (ItemCode.use); a record's code
// (X, F, C, N, D) reveals its record instead. Inside a link of its own a
// code is an inert span and the row is the one target. One tip on hover
// and on focus says what the item is, in one popover for the page.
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
  const data = (id, o) => [`data-code="${esc(id)}"`, `aria-label="${esc(o.title ? `${id}, ${o.title}` : id)}"`,
    STATES.includes(o.state) ? `data-state="${o.state}"` : '', o.title ? `data-title="${esc(o.title)}"` : '',
    o.lid ? `data-lid="${esc(o.lid)}"` : ''].filter(Boolean).join(' ');

  // the code of ID as markup: o = {state, title, lid, view, href, inert, attrs}
  const html = (id, o = {}) => {
    if (!/^[A-Z]\d+$/.test(id)) return esc(id);
    const attrs = o.attrs ? ` ${o.attrs}` : '';
    if (o.inert) return `<span class="${klass(o.state)}"${attrs}>${halves(id)}</span>`;
    return `<a class="${klass(o.state)}" href="${esc(target(id, o))}" ${data(id, o)}${attrs}>${halves(id)}</a>`;
  };
  // the same in an SVG, at (x, y), W wide: the map's box carries it. A link of the SVG, focusable and read as one
  const svg = (id, o, x, y, w) => {
    const lw = 15;
    return `<a class="${klass(o.state)}" href="${esc(target(id, o))}" ${data(id, o)}><rect class="bg" x="${x}" y="${y}" width="${w}" height="18" rx="4"/><rect class="lbg" x="${x}" y="${y}" width="${lw}" height="18" rx="4"/><text class="lt" x="${x + lw / 2}" y="${y + 13}" text-anchor="middle">${esc(id[0])}</text><text class="nt" x="${x + lw + (w - lw) / 2}" y="${y + 13}" text-anchor="middle">${esc(id.slice(1))}</text></a>`;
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
  const say = el => `<b>${esc(el.dataset.code)}${el.dataset.title ? ' · ' + esc(el.dataset.title) : ''}</b>${esc(el.dataset.state || '')}`;
  const showTip = el => {
    const box = tipBox();
    hideTip();
    tipFor = el;
    box.innerHTML = ItemCode.tipOf ? ItemCode.tipOf(el) || say(el) : say(el);
    if (anchored) anchored.style.anchorName = '';
    anchored = anchorBox(el);
    anchored.style.anchorName = '--code-pop';
    el.setAttribute('aria-describedby', 'code-tip');
    try { box.showPopover(); } catch (e) { /* no popover */ }
  };
  const hideTip = () => {
    if (tipFor) { tipFor.removeAttribute('aria-describedby'); tipFor = null; }
    try { tip?.hidePopover(); } catch (e) { /* none open */ }
  };
  const codeOf = e => e.target.closest?.('a.code[data-code]');
  document.addEventListener('mouseover', e => { const c = codeOf(e); if (c) showTip(c); });
  document.addEventListener('mouseout', e => { if (codeOf(e)) hideTip(); });
  document.addEventListener('focusin', e => { const c = codeOf(e); if (c) showTip(c); });
  document.addEventListener('focusout', e => { if (codeOf(e)) hideTip(); });
  document.addEventListener('keydown', e => { if (e.key === 'Escape' && tipFor) hideTip(); });

  /* a click or Enter on a code: the page that registered an answer selects the item in place */
  let answer = null;
  document.addEventListener('click', e => {
    const c = codeOf(e);
    if (!c || !answer || e.defaultPrevented || e.button || e.ctrlKey || e.metaKey || e.shiftKey || e.altKey) return;
    if (answer(c.dataset.code, c.dataset.lid || null, c)) { e.preventDefault(); hideTip(); }
  });

  window.ItemCode = {
    STATES, RECORD, html, svg, esc,
    isRecord: id => RECORD.test(id),
    hide: hideTip,
    // answer(id, lid, el): true when the page took the code in place, false to let the link go
    use: fn => { answer = fn; },
    // what a record's reveal waits for, set by the page that holds the Record
    pending: null,
    // the page may say more on a tip: tipOf(el) returns markup, or nothing for the default
    tipOf: null
  };
})();

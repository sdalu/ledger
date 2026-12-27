"use strict";

// The order and the risk filter of the band's Waiting on you panel: the
// oldest wait first, or the highest risk first, and all of it, the risk 4 or
// more, or 7 or more. The server gives each question to answer and word to
// send its rating and its place in the oldest-first order (band.waits);
// what has none (an answer to read, a trigger to pick up) is unrated and
// last. The choice is kept in the browser, one for the ledger pages. Loaded
// after public/threads_pane.js; it works the panel through an observer on
// the band, so each redraw of the band brings it again.
(() => {
  const root = document.getElementById('threads');
  const band = document.getElementById('thr-band');
  const P = window.ThreadsPane;
  if (!root || !band || !P) return;
  const KEY = 'waiting-view';
  const view = {order: 'oldest', show: 'all'};
  try {
    const kept = JSON.parse(localStorage.getItem(KEY));
    if (kept && ['oldest', 'risk'].includes(kept.order)) view.order = kept.order;
    if (kept && ['all', '4', '7'].includes(kept.show)) view.show = kept.show;
  } catch (e) { /* the defaults */ }
  const keep = () => { try { localStorage.setItem(KEY, JSON.stringify(view)); } catch (e) { /* not kept */ } };

  const waits = () => new Map((window.Threads.model().band?.waits || []).map(w => [w.id, w]));
  // [rating, place] of a row; no rating is undefined, no place last
  const factsOf = (li, by) => {
    const w = by.get(li.querySelector('[data-pick]')?.dataset.pick);
    return {risk: w?.risk ?? undefined, at: w ? w.at : Infinity};
  };
  const order = (a, b) => {
    if (view.order === 'risk' && a.risk !== b.risk) {
      if (a.risk === undefined || b.risk === undefined) return a.risk === undefined ? 1 : -1;
      return b.risk - a.risk;
    }
    return a.at === b.at ? 0 : a.at < b.at ? -1 : 1;
  };
  const off = f => view.show !== 'all' && !(f.risk !== undefined && f.risk >= +view.show);

  const radio = (name, value, label) => `<label><input type="radio" name="waits-${name}" value="${value}"${view[name] === value ? ' checked' : ''}> ${label}</label>`;
  const controls = () => `<div class="thr-waits-view" data-waits-x><div role="group" aria-labelledby="thr-waits-order"><span id="thr-waits-order">Order</span>${radio('order', 'oldest', 'Oldest wait')}${radio('order', 'risk', 'Highest risk')}</div><div role="group" aria-labelledby="thr-waits-show"><span id="thr-waits-show">Show</span>${radio('show', 'all', 'All')}${radio('show', '4', 'Risk 4+')}${radio('show', '7', 'Risk 7+')}</div></div>`;

  const watch = new MutationObserver(() => augment());
  const augment = () => {
    watch.disconnect();
    band.querySelectorAll('[data-waits-x]').forEach(n => n.remove());
    const head = band.querySelector('#thr-wpanel h3'), list = band.querySelector('#thr-wpanel ul');
    if (head && list) {
      const close = window.Threads.model().band?.closing;
      if (close) head.insertAdjacentHTML('afterend', `<p class="thr-hint thr-closing${close.ready ? ' is-ready' : ''}" data-waits-x role="status">${close.said.replace(/&/g, '&amp;').replace(/</g, '&lt;')}</p>`);
      head.insertAdjacentHTML('afterend', controls());
      const by = waits();
      const rows = [...list.children].filter(li => li.matches('li')).map(li => ({li, ...factsOf(li, by)}));
      const sorted = [...rows].sort(order);
      sorted.forEach((r, at) => { if (list.children[at] !== r.li) list.insertBefore(r.li, list.children[at]); });
      let hidden = 0, unrated = 0;
      for (const r of rows) {
        r.li.hidden = off(r);
        if (r.li.hidden) { hidden++; if (r.risk === undefined) unrated++; }
      }
      if (hidden) list.insertAdjacentHTML('beforebegin', `<p class="thr-hint" data-waits-x role="status">${hidden} hidden by the risk filter${unrated ? ` (${unrated} unrated)` : ''} <button type="button" class="thr-btn is-small" data-waits-all>Show all</button></p>`);
    }
    watch.observe(band, {childList: true});
  };
  band.addEventListener('change', e => {
    const r = e.target.closest?.('input[name^="waits-"]');
    if (!r) return;
    view[r.name.slice(6)] = r.value;
    keep();
    augment();
    band.querySelector(`input[name="${r.name}"]:checked`)?.focus();
  });
  band.addEventListener('click', e => {
    if (!e.target.closest?.('[data-waits-all]')) return;
    view.show = 'all';
    keep();
    augment();
    band.querySelector('input[name="waits-show"]:checked')?.focus();
  });
  root.addEventListener('thr:drawn', augment);
  augment();
})();

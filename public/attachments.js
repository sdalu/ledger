"use strict";

// The attachments marker's glyphs and words, the one home of them in the
// browser: a glyph and a count for each kind an item carries, under one
// name. The same as lib/ledger_viewer/render/attachments.rb draws on the
// server (test/attachments_test.rb keeps the table and it alike). Drawn by
// public/threads.js (its rows, its map) and public/rail.js (the rail's rows).
(() => {
  const ATT = {
    picture: {one: 'a picture', many: 'pictures', fold: 'pics', path: 'M1.5 2.5h9v7h-9z M1.5 9l3-3 2 2 1.5-1.5 2.5 2.5 M8 4.5h.01'},
    page: {one: 'a page', many: 'pages', fold: 'pics', path: 'M1.5 2h9v8h-9z M1.5 4.5h9 M3 3.25h.01 M4.5 3.25h.01'},
    figure: {one: 'a figure', many: 'figures', fold: 'pics', path: 'M1.5 1.5h9v9h-9z M3.5 4h5 M3.5 6h3.5 M3.5 8h4.5'},
    diff: {one: 'a diff', many: 'diffs', fold: 'diff', path: 'M2.5 3.5h4 M4.5 1.5v4 M5.5 8.5h4 M2 10.5l8-9'}
  };
  // the kinds COUNTS ({picture: 2, diff: 1}) holds, in the table's order
  const kinds = counts => Object.keys(ATT).filter(k => (counts || {})[k] > 0);
  // "2 pictures, a diff"
  const name = counts => kinds(counts).map(k => counts[k] === 1 ? ATT[k].one : `${counts[k]} ${ATT[k].many}`).join(', ');
  // the marker button of item ID; ATTRS are more attributes, already written, after data-att; '' for none
  const button = (counts, id, attrs = '') => {
    const ks = kinds(counts);
    if (!ks.length) return '';
    const words = name(counts);
    const glyphs = ks.map(k => `<span class="k" data-att-fold="${ATT[k].fold}" aria-hidden="true"><svg class="thr-att-g" viewBox="0 0 12 12" width="14" height="14" aria-hidden="true" focusable="false"><path d="${ATT[k].path}"/></svg>${counts[k]}</span>`);
    return `<button type="button" class="thr-att" data-att="${id}"${attrs} data-att-fold="${ATT[ks[0]].fold}" aria-label="${words}" title="${words}">${glyphs.join('')}</button>`;
  };
  window.Attachments = {table: ATT, kinds, name, button};
})();

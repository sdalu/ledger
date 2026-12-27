"use strict";

// The geometry of the threads page's Map and Board (public/threads.js draws
// them), kept apart from the drawing so it can be run and tested alone
// (test/threads_layout_test.rb runs it under node). It reads the page's data
// (the nodes of script[data-threads-data]) and decides places, never
// markup; it measures nothing in a browser: a text's width is its length
// times a per-character width, so the same tree always lays out the same.
//
// The map's rule: a thread is a box sized to its text (a minimum and a
// maximum width, the title wrapped to at most two lines, then cut with an
// ellipsis); its column is its depth, a column as wide as its widest box
// plus a gap; a thread with no children showing takes the next row; one
// with children takes the middle of the span from its first child's row to
// its last, except a thread on the selected path (the optional third
// argument), which takes the row of its child on the path, so the path is one
// row from its root to the selection; the goals stand one under the other,
// each tree after the last.
// A node may carry `word` (what its header says, else its state) and `group` (no code of its own).
// A closed thread (isOpen(id) false) shows no children and says how many it
// hides. Boxes come back in the order the drawing reads, top to bottom then
// left to right, which is the Tab order.
(() => {
  const M = {padX: 12, padY: 26, boxH: 60, rowGap: 16, colGap: 64, minW: 124, maxW: 244,
    textPad: 10, codeCh: 7.4, headCh: 6.9, titleCh: 7.1, lines: 2, codePad: 10, fold: 30};

  const words = text => String(text).trim().split(/\s+/).filter(Boolean);

  // `title` wrapped to at most M.lines lines of `max` characters, the last cut with an ellipsis
  const wrap = (title, max) => {
    const pieces = words(title).flatMap(w => w.match(new RegExp(`.{1,${max}}`, 'g')));
    const lines = [];
    for (const w of pieces) {
      if (lines.length && (lines[lines.length - 1] + ' ' + w).length <= max) lines[lines.length - 1] += ' ' + w;
      else lines.push(w);
    }
    if (lines.length <= M.lines) return lines;
    return [...lines.slice(0, M.lines - 1), lines[M.lines - 1].slice(0, max - 1) + '…'];
  };

  // The map of `nodes` (outline order, each with id, parent, children, title, state): { boxes, edges, width, height }.
  // `onPath` (a Set of ids, the selected thread and the ones above it) is laid on one row: each of its threads
  // stands level with the next one down it, the siblings before it above that row and the ones after below.
  const map = (nodes, isOpen, onPath = new Set()) => {
    const byId = Object.fromEntries(nodes.map(n => [n.id, n]));
    const maxCh = Math.floor((M.maxW - 2 * M.textPad) / M.titleCh);
    const pitch = M.boxH + M.rowGap;
    const shown = n => (isOpen(n.id) ? n.children : []).map(c => byId[c]).filter(Boolean);
    const boxes = [], at = {};
    // a thread's block of rows: how many it takes (`rows`), the row its box stands on (`y`, from the block's top), its children's blocks
    const measure = n => {
      const kids = shown(n).map(measure);
      let top = 0;
      for (const k of kids) { k.top = top; top += k.rows; }
      if (!kids.length) return {n, kids, rows: 1, y: 0};
      const lead = kids.find(k => onPath.has(k.n.id));
      const y = onPath.has(n.id) && lead ? lead.top + lead.y : (kids[0].top + kids[0].y + kids[kids.length - 1].top + kids[kids.length - 1].y) / 2;
      return {n, kids, rows: top, y};
    };
    const place = (m, depth, top) => {
      const n = m.n;
      const lines = wrap(n.title, maxCh);
      const hidden = isOpen(n.id) ? 0 : n.children.length;
      const word = n.word || n.state;
      const codeW = n.group ? 0 : n.id.length * M.codeCh + M.codePad;
      const head = 8 + (codeW ? codeW + 8 : 0) + (word.length + (hidden ? String(hidden).length + 4 : 0)) * M.headCh + 8;
      const text = 2 * M.textPad + Math.max(0, ...lines.map(l => l.length)) * M.titleCh;
      const w = Math.round(Math.min(M.maxW, Math.max(M.minW, head, text)));
      m.kids.forEach(k => place(k, depth + 1, top + k.top));
      at[n.id] = {id: n.id, depth, y: M.padY + (top + m.y) * pitch, w, h: M.boxH, lines, hidden, codeW, hasKids: n.children.length > 0};
      boxes.push(at[n.id]);
    };
    let row = 0;
    for (const n of nodes.filter(n => !n.parent)) {
      const m = measure(n);
      place(m, 0, row);
      row += m.rows;
    }
    const colW = [];
    for (const b of boxes) colW[b.depth] = Math.max(colW[b.depth] || 0, b.w);
    const colX = [];
    colW.forEach((w, d) => { colX[d] = d ? colX[d - 1] + colW[d - 1] + M.colGap : M.padX; });
    for (const b of boxes) b.x = colX[b.depth];
    const edges = [];
    for (const b of boxes) {
      const p = byId[b.id].parent && at[byId[b.id].parent];
      if (p) edges.push({from: p.id, to: b.id, x1: p.x + p.w, y1: p.y + p.h / 2, x2: b.x, y2: b.y + b.h / 2});
    }
    boxes.sort((a, b) => a.y - b.y || a.x - b.x);
    const last = colW.length - 1;
    return {boxes, edges,
      width: boxes.length ? colX[last] + colW[last] + M.fold + M.padX : 0,
      height: M.padY + Math.max(row, 1) * pitch};
  };

  // The board's columns, one per state of `states` in order: all its items in the
  // tree's order, those shown (the first `cap`, or all when the state is in `expanded`) and how many hide.
  const board = (nodes, states, cap, expanded) => states.map(state => {
    const items = nodes.filter(n => n.state === state);
    const open = expanded.has(state);
    const shown = open ? items : items.slice(0, cap);
    return {state, items, shown, more: items.length - shown.length, open};
  });

  const api = {map, board, METRICS: M};
  if (typeof module === 'object' && module.exports) module.exports = api;
  else globalThis.ThreadsLayout = api;
})();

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
// row from its root to the selection; the goals stand side by side, each
// tree starting on the first row with its own columns, to the right of the
// one before.
// A node may carry `waits` (the ids it waits on): the map says each as a link
// from the thread waited on to the one that waits, ending at the nearest
// thread showing when one of them is hidden by a fold.
// A node may carry `word` (what its header says, else its state) and `group` (no code of its own).
// A closed thread (isOpen(id) false) shows no children and says how many it
// hides. Boxes come back in the order the drawing reads, top to bottom then
// left to right, which is the Tab order.
(() => {
  const M = {padX: 12, padY: 26, boxH: 60, rowGap: 16, colGap: 64, minW: 124, maxW: 244,
    textPad: 10, codeCh: 7.4, headCh: 6.9, titleCh: 7.1, lines: 2, codePad: 10, fold: 30,
    linkY: 46, linkBend: 48, linkLoop: 24, linkLoopStep: 10};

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

  // The map of `nodes` (outline order, each with id, parent, children, title, state): { boxes, edges, links, width, height }.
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
    const place = (m, depth, top, tree) => {
      const n = m.n;
      const lines = wrap(n.title, maxCh);
      const hidden = isOpen(n.id) ? 0 : n.children.length;
      const word = n.word || n.state;
      const codeW = n.group ? 0 : n.id.length * M.codeCh + M.codePad;
      const head = 8 + (codeW ? codeW + 8 : 0) + (word.length + (hidden ? String(hidden).length + 4 : 0)) * M.headCh + 8;
      const text = 2 * M.textPad + Math.max(0, ...lines.map(l => l.length)) * M.titleCh;
      const w = Math.round(Math.min(M.maxW, Math.max(M.minW, head, text)));
      m.kids.forEach(k => place(k, depth + 1, top + k.top, tree));
      at[n.id] = {id: n.id, depth, tree, y: M.padY + (top + m.y) * pitch, w, h: M.boxH, lines, hidden, codeW, hasKids: n.children.length > 0};
      boxes.push(at[n.id]);
    };
    const roots = nodes.filter(n => !n.parent);
    let rows = 1;
    roots.forEach((n, tree) => {
      const m = measure(n);
      place(m, 0, 0, tree);
      rows = Math.max(rows, m.rows);
    });
    // each goal's tree has columns of its own, the next tree starting past the last one's fold buttons
    let right = M.padX;
    roots.forEach((_, tree) => {
      const mine = boxes.filter(b => b.tree === tree);
      const colW = [];
      for (const b of mine) colW[b.depth] = Math.max(colW[b.depth] || 0, b.w);
      const colX = [];
      colW.forEach((w, d) => { colX[d] = d ? colX[d - 1] + colW[d - 1] + M.colGap : (tree ? right + M.fold + M.colGap : M.padX); });
      for (const b of mine) b.x = colX[b.depth];
      right = colX[colW.length - 1] + colW[colW.length - 1];
    });
    const edges = [];
    for (const b of boxes) {
      const p = byId[b.id].parent && at[byId[b.id].parent];
      if (p) edges.push({from: p.id, to: b.id, x1: p.x + p.w, y1: p.y + p.h / 2, x2: b.x, y2: b.y + b.h / 2});
    }
    const links = waitLinks(nodes, byId, at);
    boxes.sort((a, b) => a.y - b.y || a.x - b.x);
    const reach = Math.max(0, ...links.map(l => Math.max(l.c1x, l.c2x))) + M.padX;
    return {boxes, edges, links,
      width: boxes.length ? Math.max(right + M.fold + M.padX, Math.ceil(reach)) : 0,
      height: M.padY + rows * pitch};
  };

  // The thread showing for `id`: its own box, else its nearest ancestor's (a fold or a group hides it)
  const showing = (id, byId, at) => {
    for (let n = byId[id]; n; n = byId[n.parent]) if (at[n.id]) return at[n.id];
    return null;
  };

  // The link from box `a` (what is waited on) to box `b` (what waits), one anchor on each box's lower edge: beside
  // the tree's edges, which meet the middle. Boxes in different columns join side to side; boxes in
  // one column loop out on their right.
  const link = (a, b) => {
    const y1 = a.y + M.linkY, y2 = b.y + M.linkY;
    const bend = gap => Math.min(M.linkBend, gap / 2);
    if (a.x + a.w + 8 <= b.x) {
      const c = bend(b.x - a.x - a.w);
      return {x1: a.x + a.w, y1, x2: b.x, y2, c1x: a.x + a.w + c, c2x: b.x - c};
    }
    if (b.x + b.w + 8 <= a.x) {
      const c = bend(a.x - b.x - b.w);
      return {x1: a.x, y1, x2: b.x + b.w, y2, c1x: a.x - c, c2x: b.x + b.w + c};
    }
    // the further apart the rows, the further out the loop, so links down the same column do not run over each other
    const apart = Math.min(4, Math.round(Math.abs(b.y - a.y) / (M.boxH + M.rowGap)));
    const out = Math.max(a.x + a.w, b.x + b.w) + M.linkLoop + apart * M.linkLoopStep;
    return {x1: a.x + a.w, y1, x2: b.x + b.w, y2, c1x: out, c2x: out};
  };

  // one link for each pair of boxes that a node and what it waits on stand at, in the nodes' order
  const waitLinks = (nodes, byId, at) => {
    const seen = new Set(), out = [];
    for (const n of nodes) {
      for (const w of n.waits || []) {
        const from = showing(w, byId, at), to = showing(n.id, byId, at), key = from && to && `${from.id} ${to.id}`;
        if (!key || from === to || seen.has(key)) continue;
        seen.add(key);
        out.push({from: from.id, to: to.id, ...link(from, to)});
      }
    }
    return out;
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

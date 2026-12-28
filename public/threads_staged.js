"use strict";

// The tray of the ledger's page: a word or a comment of the pane that waits
// here, as a second button beside its Send ("Stage"), instead of being sent
// at once. The band says how many are staged and its panel lists them, with
// Send all behind a confirm: one request (POST data-say + "-batch") that
// files every item or none, the items refused marked with why. The tray is
// kept per ledger in localStorage; without it, it lasts as long as the page.
// Loaded after public/threads_pane.js, whose helpers it uses
// (window.ThreadsPane); it draws into the band and the pane through
// observers, so a redraw of either brings its marks again.
(() => {
  const root = document.getElementById('threads');
  const band = document.getElementById('thr-band');
  const pane = document.getElementById('thr-pane');
  const P = window.ThreadsPane;
  if (!root || !band || !pane || !P) return;
  const body = pane.querySelector('[data-pane-body]');
  const T = () => window.Threads;
  const key = 'tray:' + root.dataset.lid;
  const local = {
    get: k => { try { return localStorage.getItem(k); } catch (e) { return null; } },
    set: (k, v) => { try { localStorage.setItem(k, v); } catch (e) { /* kept for the page only */ } },
    drop: k => { try { localStorage.removeItem(k); } catch (e) { /* nothing kept */ } },
  };
  let tray = [];
  try {
    const kept = JSON.parse(local.get(key) || '[]');
    if (Array.isArray(kept)) tray = kept.filter(i => i && i.id && i.fields && i.fields.ref);
  } catch (e) { tray = []; }
  // null, 'send' or 'empty': the question the panel is asking
  let asking = null, says = '', sending = false;

  const keep = () => { if (tray.length) local.set(key, JSON.stringify(tray)); else local.drop(key); };
  const first = s => (s || '').trim().split('\n')[0];
  const kindOf = f => f.word ? 'word' : 'comment';
  const kindLabel = i => i.kind === 'word' ? 'Word ' + i.fields.word : 'Comment';
  const lineOf = i => {
    const text = first(i.fields.text);
    return i.kind === 'word' ? i.fields.word + (text ? ' — ' + text : '') : text;
  };
  const gone = i => !T().byId(i.fields.ref);

  /* staging: the second button of a form of the pane */
  const stage = btn => {
    const form = btn.closest('form');
    if (!form) return;
    const lack = P.missing(form);
    if (lack) { P.say(form, lack[1]); lack[0]?.focus(); return; }
    const fields = {};
    for (const [k, v] of P.fieldsOf(form)) if (k !== 'token' && !(k in fields)) fields[k] = v;
    const item = {id: Date.now().toString(36) + Math.random().toString(36).slice(2, 6), kind: kindOf(fields), fields};
    form.reset();
    tray.push(item);
    keep();
    says = '';
    markStaged();
    window.ThreadsBand?.draw();
    P.toast(`${kindLabel(item)} on ${fields.ref} staged. Send all is in the band.`);
  };

  // the pane's own forms for what is staged are replaced by a line saying so, with a Remove
  const markStaged = () => {
    body.querySelectorAll('[data-stage][hidden]').forEach(b => { b.hidden = false; });
    const id = body.querySelector('[data-pane]')?.dataset.pane;
    for (const item of tray) {
      if (item.fields.ref !== id || body.querySelector(`.thr-staged-line[data-item="${item.id}"]`)) continue;
      const forms = [...body.querySelectorAll(item.kind === 'word' ? 'form[data-form="word"]' : 'form[data-form="comment"]')];
      const form = forms.find(f => item.kind === 'comment' || f.querySelector('[name="word"]')?.value === item.fields.word);
      if (!form) continue;
      form.hidden = true;
      form.dataset.staged = item.id;
      const line = document.createElement('p');
      line.className = 'thr-staged-line';
      line.dataset.item = item.id;
      line.setAttribute('role', 'status');
      line.innerHTML = `<span>${P.esc(kindLabel(item))} staged in the tray</span><button type="button" class="thr-btn is-small" data-unstage="${item.id}" aria-label="Remove the ${P.esc(kindLabel(item).toLowerCase())} on ${P.esc(item.fields.ref)} from the tray">Remove</button>`;
      form.before(line);
    }
  };
  const unmark = id => {
    body.querySelector(`.thr-staged-line[data-item="${id}"]`)?.remove();
    const form = body.querySelector(`form[data-staged="${id}"]`);
    if (form) { form.hidden = false; delete form.dataset.staged; }
  };
  const unstage = id => {
    const at = tray.findIndex(i => i.id === id);
    if (at < 0) return;
    tray.splice(at, 1);
    keep();
    says = '';
    if (!tray.length) asking = null;
    unmark(id);
    window.ThreadsBand?.draw();
  };

  /* the band: "N staged" beside Waiting, and the list in its panel */
  // the tray's item as a code: a link to it while it is on the page
  const refCode = i => {
    const n = T().byId(i.fields.ref);
    return n ? T().code(n) : ItemCode.html(i.fields.ref, {inert: true});
  };
  const rowOf = i => {
    const text = gone(i) ? 'no longer on the page' : lineOf(i);
    const why = i.refused ? `<p class="thr-fmsg">${P.esc(i.refused)}</p>` : '';
    return `<li${gone(i) ? ' class="is-gone"' : ''}><span class="thr-what">${refCode(i)} <span class="thr-mtag">${P.esc(i.kind)}</span> ${P.esc(P.short(text, 90))}${why}</span><button type="button" class="thr-btn is-small" data-unstage="${i.id}" aria-label="Remove the ${P.esc(i.kind)} on ${P.esc(i.fields.ref)} from the tray">Remove</button></li>`;
  };
  const acts = () => {
    if (asking === 'send') return `<span>Send ${tray.length} staged item${tray.length > 1 ? 's' : ''}? Each is filed as its own entry in the ledger's inbox, or none is.</span> <button type="button" class="thr-btn is-small is-primary" data-staged-go>Confirm</button> <button type="button" class="thr-btn is-small" data-staged-cancel>Cancel</button>`;
    if (asking === 'empty') return `<span>Empty the tray of ${tray.length}?</span> <button type="button" class="thr-btn is-small" data-staged-empty-go>Yes, empty it</button> <button type="button" class="thr-btn is-small" data-staged-cancel>Keep them</button>`;
    const blocked = tray.some(gone) || sending;
    return `<button type="button" class="thr-btn is-small is-primary" data-staged-send${blocked ? ' disabled' : ''}>Send all (${tray.length})</button> <button type="button" class="thr-btn is-small" data-staged-empty${sending ? ' disabled' : ''}>Empty tray</button>`;
  };
  const section = () => `<section class="thr-staged" data-staged-x aria-labelledby="thr-staged-h"><h3 id="thr-staged-h">Staged (${tray.length}): held here, not sent</h3><ul>${tray.map(rowOf).join('')}</ul><p class="thr-btns">${acts()}</p><p class="thr-hint" role="status">${P.esc(says || (tray.some(gone) ? 'Remove the items no longer on the page to send them all.' : ''))}</p></section>`;
  const watch = new MutationObserver(() => augment());
  const augment = () => {
    watch.disconnect();
    band.querySelectorAll('[data-staged-x]').forEach(n => n.remove());
    const tail = band.querySelector('.band-tail'), panel = band.querySelector('#thr-wpanel');
    if (tray.length && tail) {
      tail.querySelector('#thr-wait')?.insertAdjacentHTML('beforebegin', `<button type="button" class="thr-flag is-staged" data-flag="staged" data-band-open data-staged-x>${tray.length} staged</button>`);
      panel?.querySelector('ul')?.insertAdjacentHTML('afterend', section());
    }
    watch.observe(band, {childList: true});
  };

  /* Send all: one request, one write; refused, nothing is filed and the tray keeps them all */
  const send = async () => {
    if (sending || !tray.length || tray.some(gone)) return;
    const snap = [...tray];
    sending = true; asking = null; says = 'Sending…';
    for (const i of snap) delete i.refused;
    augment();
    let ok = false, refused = null;
    try {
      const r = await fetch(root.dataset.say + '-batch', {method: 'POST', credentials: 'same-origin', redirect: 'manual',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: new URLSearchParams({token: root.dataset.token, items: JSON.stringify(snap.map(i => i.fields))})});
      ok = r.type === 'opaqueredirect' || r.ok;
      if (!ok && (r.headers.get('Content-Type') || '').startsWith('application/json')) refused = await r.json();
      else if (!ok) says = `Not sent (${r.status}). The tray is kept.`;
    } catch (e) { says = 'Not sent: the viewer did not answer. The tray is kept.'; }
    sending = false;
    if (ok) {
      tray = tray.filter(i => !snap.includes(i));
      keep();
      says = '';
      P.toast(`${snap.length} staged item${snap.length > 1 ? 's' : ''} sent to the ledger's inbox. A session files them; until then they show as sent.`);
      await Promise.all([P.draw(true), P.record(true)]);
    } else if (refused) {
      for (const x of refused.items || []) if (snap[x.item]) snap[x.item].refused = x.why;
      keep();
      says = refused.why;
    }
    window.ThreadsBand?.draw();
  };

  /* events */
  document.addEventListener('click', e => {
    const t = e.target;
    if (!t.closest) return;
    const st = t.closest('[data-stage]');
    if (st && pane.contains(st)) { e.preventDefault(); stage(st); return; }
    const un = t.closest('[data-unstage]');
    if (un && (pane.contains(un) || band.contains(un))) { e.preventDefault(); unstage(un.dataset.unstage); return; }
    if (!band.contains(t)) return;
    const act = [['[data-staged-send]', () => { asking = 'send'; }], ['[data-staged-empty]', () => { asking = 'empty'; }],
      ['[data-staged-cancel]', () => { asking = null; }], ['[data-staged-empty-go]', () => { tray.slice().forEach(i => { unmark(i.id); }); tray = []; keep(); asking = null; says = ''; }]]
      .find(([sel]) => t.closest(sel));
    if (act) { act[1](); augment(); band.querySelector('[data-staged-go], [data-staged-send], [data-staged-empty-go]')?.focus(); if (!tray.length) window.ThreadsBand?.draw(); return; }
    if (t.closest('[data-staged-go]')) send();
  });
  new MutationObserver(markStaged).observe(body, {childList: true});
  root.addEventListener('thr:drawn', () => { markStaged(); augment(); });
  markStaged();
  augment();
})();

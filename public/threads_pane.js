"use strict";

// The band, the pane and the Record tab of the ledger's page
// (views/ledger/threads.erb), beside the views threads.js draws: it reads
// the tree through window.Threads and draws again on each thr:drawn. The
// index (public/index.js) mounts the same pane with a window.Threads of its
// own and no band.
// The pane is the server's fragment for the selected item (GET data-pane-url
// + ID), the Record tab the server's (GET data-record-url); each is fetched
// again when the page's data moves (its rev), what was typed in them, the
// folds opened and the focus kept. Every form of the pane posts to
// data-say, one entry in the ledger's inbox, which a session files; the
// page shows it as sent until then. A refusal is said in place and the
// form stays as it was typed.
(() => {
  const root = document.getElementById('threads');
  if (!root) return;
  const band = document.getElementById('thr-band');
  const pane = document.getElementById('thr-pane');
  const body = pane.querySelector('[data-pane-body]');
  const recordBox = root.querySelector('.thr-view[data-view="record"] [data-body]');
  const wide = matchMedia('(min-width: 64rem)');

  const esc = s => String(s ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const short = (t, n) => t.length > n ? t.slice(0, n - 1) + '…' : t;
  const T = () => window.Threads;
  const S = {sheet: 'half', panel: false, treeAct: null, confirm: null, paneId: null, paneRev: null, recRev: null, seq: 0, recSeq: 0};

  /* the band: where the session is, what is selected, what waits */
  const code = n => `<span class="thr-bcode">${esc(n.id)}</span>`;
  const pos = (glyph, label, n, pre = '') => n ? `<span class="thr-pos">${pre}<a href="#${T().view()}/${n.id}" data-pick="${n.id}" title="${label}: ${esc(n.title)}" aria-label="${label}: ${esc(n.title)}">${glyph} ${code(n)} ${esc(n.title)}</a></span>` : '';
  const pickedUp = n => (T().model().band.pickups || []).includes(n.id);
  const isFired = n => n.state === 'parked' && n.trigger && n.trigger.state === 'fired';
  // what you owe: a waiting thread (an ask only while its answer is unread and no mark read of it is sent), a fired trigger not picked up
  const owed = () => T().nodes().filter(n => (n.state === 'waiting' && !(n.kind === 'ask' && (!n.unread || T().askSent(n.id)))) || (isFired(n) && !pickedUp(n)));
  const flight = () => T().model().band.flight || [];
  const owes = n => isFired(n) ? `trigger fired: ${n.trigger.spec}` : (n.reason || n.state);
  const pickBtn = n => `<button type="button" class="thr-btn is-small is-primary" data-pickup="${n.id}">Pick up</button>`;
  const owedRow = n => `<li><span class="thr-what"><a href="#${n.kind === 'ask' ? 'answers' : T().view()}/${n.id}" data-pick="${n.id}" data-in="${n.kind === 'ask' ? 'answers' : ''}">${code(n)} ${esc(short(n.title, 60))}</a><br><span class="thr-owes">${esc(owes(n))}</span></span>${isFired(n) ? pickBtn(n) : ''}${T().markSmall(n)}</li>`;
  const counts = b => {
    const f = b.figures || {}, unread = (T().model().asks || []).filter(a => a.unread).length;
    return `<p class="thr-tiles"><span>${f.verified} of ${f.pieces} pieces verified</span><span>${f.kept} kept</span><span>${f.crit_met} of ${f.crit} criteria met</span><span>${unread} answers unread</span></p>`;
  };
  const drawBand = () => {
    if (!band) return;
    const t = T(), m = t.model(), b = m.band || {}, here = t.byId(m.here), sel = t.byId(t.sel());
    const goal = here && t.path(here.id)[0];
    const list = owed(), fl = flight(), firedN = t.nodes().filter(n => isFired(n) && !pickedUp(n)).length;
    const hadFocus = band.contains(document.activeElement) ? document.activeElement.id || document.activeElement.dataset.flag : null;
    band.innerHTML = `<div class="thr-band-grid">
      ${pos('◉', 'The session is here', here, goal && goal.id !== here.id ? `<a href="#${t.view()}/${goal.id}" data-pick="${goal.id}" title="${esc(goal.title)}">${code(goal)}</a> › ` : '')}${pos('▸', 'Selected', sel)}
      <div class="thr-band-tail">
        ${firedN ? `<button type="button" class="thr-flag is-fired" data-flag="fired" data-band-open>⚑ ${firedN} trigger${firedN > 1 ? 's' : ''} fired</button>` : ''}
        ${b.sent ? `<button type="button" class="thr-flag" data-flag="sent" data-band-open>▲ ${b.sent} not filed</button>` : ''}
        <button type="button" class="thr-wait" id="thr-wait" aria-expanded="${S.panel}" aria-controls="thr-wpanel">Waiting<span class="thr-full"> on you</span> <span class="thr-wcount">${list.length}</span><span class="thr-full"> · ${fl.length} in flight</span> ▾</button></div></div>
      <div class="thr-band-panel" id="thr-wpanel" ${S.panel ? '' : 'hidden'}>
        <h3>Waiting on you (${list.length}): only what you owe</h3><ul>${list.map(owedRow).join('') || '<li>nothing</li>'}</ul>
        ${b.sent ? `<h3>Sent from this page, not filed (${b.sent})</h3><p class="thr-hint">A session files each one; the pane of the item names it.</p>` : ''}
        <h3>In flight (${fl.length})</h3><ul>${fl.map(p => `<li><span class="thr-what"><a href="#${t.view()}/${p.id}" data-pick="${p.id}">${code(p)} ${esc(short(p.title, 60))}</a><br><span class="thr-owes">${esc(p.status)}${p.next ? ': ' + esc(short(p.next, 120)) : ''}</span></span></li>`).join('') || '<li>nothing in flight</li>'}</ul>
        ${(b.fails || []).length ? `<h3>Shape checks failing</h3><ul>${b.fails.map(([name, d]) => `<li>${esc(name)} ${esc(d || '')}</li>`).join('')}</ul>` : ''}
        <h3>Counts</h3>${counts(b)}</div>`;
    document.documentElement.style.setProperty('--band-h', band.offsetHeight + 'px');
    if (hadFocus) (hadFocus === 'thr-wait' ? band.querySelector('#thr-wait') : band.querySelector(`[data-flag="${hadFocus}"]`) || band.querySelector('#thr-wait'))?.focus({preventScroll: true});
  };

  /* what was typed is kept across a redraw: values by id, the radio picked, the folds, the scroll, the focus */
  const snapshot = box => {
    const keep = {};
    box.querySelectorAll('textarea[id], input[id], select[id]').forEach(el => { keep[el.id] = el.type === 'checkbox' ? el.checked : el.value; });
    const radios = {};
    box.querySelectorAll('input[type="radio"]:checked').forEach(r => { radios[r.name + '|' + (r.closest('form')?.dataset.form || '')] = r.value; });
    const open = {};
    box.querySelectorAll('details[data-key]').forEach(d => { open[d.dataset.key] = d.open; });
    const a = document.activeElement, inside = a && box.contains(a);
    return {keep, radios, open, scroll: box.scrollTop, focus: inside ? (a.id || null) : null, range: inside && a.selectionStart != null ? [a.selectionStart, a.selectionEnd] : null};
  };
  const restore = (box, snap, scrolled) => {
    for (const [id, v] of Object.entries(snap.keep)) {
      const el = box.querySelector('#' + CSS.escape(id));
      if (!el) continue;
      if (el.type === 'checkbox') el.checked = v;
      else if (el.tagName !== 'SELECT' || [...el.options].some(o => o.value === v)) el.value = v;
    }
    for (const [key, v] of Object.entries(snap.radios)) {
      const [name, form] = key.split('|');
      const r = [...box.querySelectorAll(`input[type="radio"][name="${name}"]`)].find(x => x.value === v && (x.closest('form')?.dataset.form || '') === form);
      if (r) r.checked = true;
    }
    for (const [k, v] of Object.entries(snap.open)) { const d = box.querySelector(`details[data-key="${k}"]`); if (d) d.open = v; }
    if (scrolled) box.scrollTop = snap.scroll;
    if (snap.focus) {
      const el = box.querySelector('#' + CSS.escape(snap.focus));
      if (el) { el.focus({preventScroll: true}); if (snap.range) try { el.setSelectionRange(...snap.range); } catch (e) { /* not a text field */ } }
    }
  };

  /* the pane */
  const sheetSize = () => document.documentElement.style.setProperty('--sheet-h', wide.matches ? '0px' : pane.offsetHeight + 'px');
  const setSheet = h => {
    S.sheet = h; pane.dataset.sheet = h;
    pane.querySelectorAll('[data-sheet-set]').forEach(b => b.setAttribute('aria-pressed', String(b.dataset.sheetSet === h)));
    sheetSize();
  };
  const triggerKinds = form => {
    const kind = form.querySelector('[data-trigger-kind]')?.value;
    form.querySelectorAll('.thr-tkind').forEach(d => { d.hidden = d.dataset.kind !== kind; });
    const item = form.querySelector('[data-trigger-item]'), status = form.querySelector('[data-trigger-status]');
    if (item && status) {
      const letter = item.value[0];
      for (const o of status.options) { o.hidden = o.dataset.for !== letter; o.disabled = o.dataset.for !== letter; }
      if (status.selectedOptions[0]?.disabled) status.value = [...status.options].find(o => !o.disabled)?.value;
    }
  };
  const showTree = () => {
    body.querySelectorAll('[data-tree]').forEach(b => { if (b.getAttribute('aria-disabled') !== 'true') b.setAttribute('aria-pressed', String(b.dataset.tree === S.treeAct)); });
    body.querySelectorAll('.thr-treeform').forEach(d => { d.hidden = d.dataset.action !== S.treeAct; });
    const hint = body.querySelector('[data-tree-hint]');
    if (hint) hint.hidden = !!S.treeAct;
    if (S.treeAct) body.querySelector('details[data-key="tree"]')?.setAttribute('open', '');
    body.querySelectorAll('form[data-action="park"]').forEach(triggerKinds);
  };
  const showConfirm = () => {
    if (!S.confirm) return;
    const form = [...body.querySelectorAll('form[data-confirm]')].find(f => formKey(f) === S.confirm);
    if (form) askConfirm(form); else S.confirm = null;
  };
  const drawPane = async force => {
    const t = T(), id = t.sel(), rev = t.model().rev;
    if (!id) return;
    const first = S.paneId !== id;
    if (!force && !first && S.paneRev === rev) return;
    if (first) { S.treeAct = null; S.confirm = null; }
    S.paneId = id; S.paneRev = rev;
    const seq = ++S.seq;
    let html;
    try {
      const r = await fetch(root.dataset.paneUrl + id, {credentials: 'same-origin', cache: 'no-store'});
      html = r.ok ? await r.text() : null;
    } catch (e) { html = null; }
    if (seq !== S.seq) return;
    if (html === null) { body.innerHTML = '<p class="thr-hint">The item could not be read. It is tried again on the next change.</p>'; S.paneRev = null; return; }
    const snap = snapshot(body);
    body.innerHTML = html;
    window.wireMockups(body);
    restore(body, snap, !first);
    if (first) body.scrollTop = 0;
    pane.querySelector('[data-pane-title]').textContent = id + ' ' + short(t.byId(id)?.title || '', 40);
    showTree(); showConfirm();
    sheetSize();
  };

  /* the Record tab */
  const drawRecord = async force => {
    if (T().view() !== 'record') return;
    const rev = T().model().rev;
    if (!force && S.recRev === rev && recordBox.dataset.ready) return;
    S.recRev = rev;
    const seq = ++S.recSeq;
    let html;
    try {
      const r = await fetch(root.dataset.recordUrl, {credentials: 'same-origin', cache: 'no-store'});
      html = r.ok ? await r.text() : null;
    } catch (e) { html = null; }
    if (seq !== S.recSeq) return;
    if (html === null) { recordBox.textContent = 'The record could not be read. It is tried again on the next change.'; S.recRev = null; return; }
    const snap = snapshot(recordBox);
    recordBox.innerHTML = html;
    // a code of an item of the tree selects it, as it does on every other surface
    recordBox.querySelectorAll('.tag.is-split').forEach(c => {
      const id = c.textContent.trim();
      if (T().byId(id)) { c.dataset.pick = id; c.setAttribute('role', 'link'); c.tabIndex = 0; }
    });
    recordBox.dataset.ready = '1';
    restore(recordBox, snap, true);
  };

  /* messages: a code of an item in them is a link that selects it */
  const linked = text => esc(text).replace(/\b([GPOUZ][1-9]\d*)\b/g, (m, id) => T().byId(id) ? `<a href="#${T().view()}/${id}" data-pick="${id}">${id}</a>` : m);
  let toastTimer = 0;
  const toast = text => {
    let el = document.getElementById('thr-toast');
    if (!el) { el = document.createElement('div'); el.id = 'thr-toast'; el.className = 'thr-toast'; el.setAttribute('role', 'status'); document.body.append(el); }
    el.innerHTML = linked(text); el.hidden = false;
    clearTimeout(toastTimer); toastTimer = setTimeout(() => { el.hidden = true; }, 5000);
  };
  const messageOf = form => {
    let m = form.querySelector('.thr-fmsg');
    if (!m) { m = document.createElement('p'); m.className = 'thr-fmsg'; m.setAttribute('role', 'alert'); m.hidden = true; form.append(m); }
    return m;
  };
  const say = (form, text) => {
    const m = form.closest('.thr-btns') ? (form.parentElement.nextElementSibling?.classList.contains('thr-fmsg') ? form.parentElement.nextElementSibling : messageOf(form)) : messageOf(form);
    m.innerHTML = linked(text); m.hidden = !text;
    if (text) m.scrollIntoView?.({block: 'nearest'});
  };
  const refusalText = async r => {
    let t = '';
    try { const doc = new DOMParser().parseFromString(await r.text(), 'text/html'); t = (doc.querySelector('h1 + p') || doc.querySelector('main p'))?.textContent.trim() || ''; } catch (e) { /* no text */ }
    return `Not sent (${r.status}): ${t || 'the viewer refused it'}`;
  };

  /* the sends */
  const formKey = f => [f.closest('[data-pane]')?.dataset.pane || '', f.dataset.form, f.dataset.action || '', f.querySelector('[name="word"]')?.value || ''].join(':');
  const labelOf = el => (el.id && root.querySelector(`label[for="${CSS.escape(el.id)}"]`)?.textContent) || el.getAttribute('aria-label') || el.name;
  const triggerOf = form => {
    const kind = form.querySelector('[data-trigger-kind]').value, box = form.querySelector(`.thr-tkind[data-kind="${kind}"]`);
    const arg = box.querySelector('[data-trigger-arg]')?.value.trim() || '';
    if (kind === 'state') return `state ${box.querySelector('[data-trigger-item]').value} ${box.querySelector('[data-trigger-status]').value}`;
    if (kind === 'commit') return 'commit';
    return arg ? `${kind} ${arg}` : null;
  };
  // the field a send lacks, as [element, why]; nothing when the form is complete
  const missing = form => {
    const need = (form.dataset.required || '').split(/\s+/).filter(Boolean);
    for (const name of need) {
      if (name === 'choice') { if (!form.querySelector('input[name="choice"]:checked')) return [form.querySelector('input[name="choice"]'), 'Pick one of the choices first.']; }
      else if (name === 'trigger') {
        const trig = triggerOf(form);
        if (!trig) { const box = form.querySelector('.thr-tkind:not([hidden])'); return [box.querySelector('input'), `Name the ${form.querySelector('[data-trigger-kind]').value} of the trigger first.`]; }
      } else {
        const el = form.querySelector(`[name="${name}"]`);
        if (el && !el.value.trim()) return [el, `${(labelOf(el) || name).replace(/\s*\(.*\)\s*$/, '').trim()} is required.`];
      }
    }
    return null;
  };
  function askConfirm(form) {
    if (S.sheet === 'min') setSheet('half');
    form.querySelector('.thr-confirm')?.remove();
    S.confirm = formKey(form);
    const bar = document.createElement('div');
    bar.className = 'thr-confirm';
    bar.innerHTML = `<span>${esc(form.dataset.confirm)} Send it for ${esc(form.dataset.ref || form.querySelector('[name="item"]')?.value || '')}?</span><span class="thr-btns"><button type="button" class="thr-btn is-primary" data-confirm-go>Confirm</button><button type="button" class="thr-btn" data-confirm-cancel>Cancel</button></span>`;
    form.append(bar);
    form.querySelectorAll('button[type="submit"]').forEach(b => { b.hidden = true; });
    bar.querySelector('[data-confirm-go]').focus();
  }
  const endConfirm = form => {
    form.querySelector('.thr-confirm')?.remove();
    form.querySelectorAll('button[type="submit"]').forEach(b => { b.hidden = false; });
    S.confirm = null;
  };
  const lock = (form, on) => {
    form.toggleAttribute('aria-busy', on);
    form.querySelectorAll('button').forEach(b => { b.disabled = on; });
  };
  const sending = new Set();
  const post = async (form, fields) => {
    const key = formKey(form);
    if (sending.has(key)) return;
    sending.add(key); lock(form, true); say(form, '');
    try {
      const r = await fetch(form.getAttribute('action'), {method: 'POST', credentials: 'same-origin', redirect: 'manual',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'}, body: fields});
      if (r.type === 'opaqueredirect' || r.ok) {
        S.confirm = null;
        toast(`Sent to the ledger's inbox: ${form.dataset.form === 'tree' ? form.dataset.action : form.dataset.form}. A session files it; until then it shows as sent.`);
        if (form.dataset.form === 'tree') S.treeAct = null;
        sending.delete(key);
        await Promise.all([drawPane(true), drawRecord(true)]);
        return;
      }
      lock(form, false); endConfirm(form);
      say(form, await refusalText(r));
      form.querySelector('textarea, input[type="text"], select')?.focus({preventScroll: true});
    } catch (e) {
      lock(form, false); endConfirm(form);
      say(form, 'Not sent: the viewer did not answer. What you typed is still here.');
    }
    sending.delete(key);
  };
  const fieldsOf = form => {
    const data = new URLSearchParams(new FormData(form));
    if (form.dataset.prefix && data.get('text')) data.set('text', form.dataset.prefix + data.get('text'));
    if (form.dataset.form === 'tree' && form.dataset.action === 'park') data.set('trigger', triggerOf(form) || '');
    return data;
  };
  const submit = form => {
    if (form.hasAttribute('aria-busy')) return;
    const lack = missing(form);
    if (lack) { say(form, lack[1]); lack[0]?.focus(); return; }
    if (form.dataset.confirm && !form.querySelector('.thr-confirm')) { askConfirm(form); return; }
    post(form, fieldsOf(form));
  };
  // a fired trigger's Pick up, on a row, a card, the band or the pane: a note to the session
  const pickup = async id => {
    const n = T().byId(id);
    if (!n) return;
    const text = `Pick up ${id}: its trigger fired.${n.ret ? ` Return to ${n.ret} when it is done.` : ''}`;
    try {
      const r = await fetch(root.dataset.say, {method: 'POST', credentials: 'same-origin', redirect: 'manual',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'}, body: new URLSearchParams({token: root.dataset.token, text})});
      if (r.type === 'opaqueredirect' || r.ok) { toast(`Pick up of ${id} sent. A session files it.`); await drawPane(true); }
      else toast(await refusalText(r));
    } catch (e) { toast('Not sent: the viewer did not answer.'); }
  };

  /* events */
  root.addEventListener('thr:drawn', () => { drawBand(); drawPane(false); drawRecord(false); });
  document.addEventListener('submit', e => {
    const f = e.target.closest?.('form[action$="/say"]');
    if (!f || !root.contains(f)) return;
    e.preventDefault(); submit(f);
  });
  document.addEventListener('click', e => {
    const t = e.target;
    if (!t.closest) return;
    const pk = t.closest('[data-pickup]');
    if (pk && (root.contains(pk) || document.getElementById('thr-card').contains(pk))) { e.preventDefault(); e.stopImmediatePropagation(); pickup(pk.dataset.pickup); return; }
    const wb = t.closest('#thr-wait, [data-band-open]');
    if (wb) { S.panel = wb.id === 'thr-wait' ? !S.panel : true; drawBand(); return; }
    if (S.panel && !t.closest('#thr-wpanel') && !t.closest('#thr-band')) { S.panel = false; drawBand(); }
    const sh = t.closest('[data-sheet-set]');
    if (sh) { setSheet(sh.dataset.sheetSet); return; }
    const pick = t.closest('[data-pick]');
    if (pick && root.contains(pick)) { e.preventDefault(); S.panel = false; const v = pick.dataset.in || T().view(); T().go(v === 'record' ? 'outline' : v, pick.dataset.pick); return; }
    const tr = t.closest('[data-tree]');
    if (tr && pane.contains(tr)) { if (tr.getAttribute('aria-disabled') === 'true') return; S.treeAct = S.treeAct === tr.dataset.tree ? null : tr.dataset.tree; S.confirm = null; showTree(); return; }
    const cg = t.closest('[data-confirm-go]');
    if (cg) { const f = cg.closest('form'); post(f, fieldsOf(f)); return; }
    const cc = t.closest('[data-confirm-cancel]');
    if (cc) { const f = cc.closest('form'); endConfirm(f); f.querySelector('button[type="submit"]')?.focus(); }
  }, true);
  document.addEventListener('change', e => {
    const f = e.target.closest?.('form[data-action="park"]');
    if (f && pane.contains(f)) triggerKinds(f);
  });
  document.addEventListener('keydown', e => {
    const link = e.key === 'Enter' && e.target.closest?.('[data-pick][role="link"]');
    if (link && root.contains(link)) { e.preventDefault(); link.click(); return; }
    if (e.key === 'Escape' && S.panel) { S.panel = false; drawBand(); document.getElementById('thr-wait')?.focus(); }
    if (e.key === 'Escape' && S.confirm) { const f = [...document.querySelectorAll('form[data-confirm]')].find(x => formKey(x) === S.confirm); if (f) { endConfirm(f); f.querySelector('button[type="submit"]')?.focus(); } }
  });
  if (band) new ResizeObserver(() => { document.documentElement.style.setProperty('--band-h', band.offsetHeight + 'px'); sheetSize(); }).observe(band);
  new ResizeObserver(sheetSize).observe(pane);
  wide.addEventListener('change', sheetSize);
  setSheet(S.sheet);
  window.ThreadsPane = {draw: drawPane, record: drawRecord, band: drawBand, state: S};
  if (window.Threads) { drawBand(); drawPane(false); drawRecord(false); }
})();

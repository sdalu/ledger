"use strict";

// The pane and the Record tab of the ledger's page
// (views/ledger/threads.erb), beside the views threads.js draws and the
// band threads_band.js draws: it reads the tree through window.Threads and
// draws again on each thr:drawn. The index (public/index.js) mounts the
// same pane with a window.Threads of its own and no band.
// The pane is the server's fragment for the selected item (GET data-pane-url
// + ID), the Record tab the server's (GET data-record-url); the pane is
// fetched again when the page's data moves (its rev) and the change touched
// its item (or is not known to have touched others), the Record only while
// it is the tab shown; what was typed in them, the folds opened and the
// focus kept. Every form of the pane posts to
// data-say, one entry in the ledger's inbox, which a session files; the
// page shows it as sent until then, with a Withdraw that takes it back
// while no session has (the entry's words return to their form). A refusal
// is said in place and the form stays as it was typed. It answers the codes of
// items (public/item_code.js): one selects its item and puts the focus on the
// pane's heading; a record's reveals the record, in the pane or the Record tab.
(() => {
  const root = document.getElementById('threads');
  if (!root) return;
  const pane = document.getElementById('thr-pane');
  const body = pane.querySelector('[data-pane-body]');
  const recordBox = root.querySelector('.thr-view[data-view="record"] [data-body]');
  const wide = matchMedia('(min-width: 64rem)');

  const esc = s => String(s ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const short = (t, n) => t.length > n ? t.slice(0, n - 1) + '…' : t;
  const T = () => window.Threads;
  const S = {sheet: 'half', treeAct: null, confirm: null, restore: null, paneId: null, paneRev: null, recRev: null, seq: 0, recSeq: 0};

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
  // what a withdrawn entry said goes back into the form that sent it
  const putBack = () => {
    const spec = S.restore;
    if (!spec) return;
    S.restore = null;
    const form = body.querySelector(`form[data-form="${spec.form}"]${spec.action ? `[data-action="${spec.action}"]` : ''}`);
    if (!form) return;
    for (const [name, value] of Object.entries(spec.fields || {})) {
      form.querySelectorAll(`[name="${CSS.escape(name)}"]`).forEach(el => {
        if (el.type === 'radio') el.checked = el.value === value;
        else if (el.type !== 'hidden') el.value = value;
      });
    }
    if (spec.form === 'tree') showTree();
    form.querySelector('textarea, input[type="text"]')?.focus({preventScroll: true});
  };
  const showConfirm = () => {
    if (!S.confirm) return;
    const form = [...body.querySelectorAll('form[data-confirm]')].find(f => formKey(f) === S.confirm);
    if (form) askConfirm(form); else S.confirm = null;
  };
  // an attachments marker names a fold: it opens, scrolled to, once the item's fragment is in place; Pictures is the fold `pics`, the diff stands in the section `change`
  const showFold = () => {
    if (!S.fold || !S.paneId || !body.querySelector(`[data-pane="${CSS.escape(S.paneId)}"]`)) return;
    const key = S.fold;
    S.fold = null;
    const el = body.querySelector(`details[data-key="${key}"]`) || body.querySelector(`[data-section="${key === 'diff' ? 'change' : key}"]`);
    if (!el) return;
    if (el.tagName === 'DETAILS') el.open = true;
    if (S.sheet === 'min') setSheet('half');
    el.scrollIntoView({block: 'start'});
  };
  const drawPane = async force => {
    const t = T(), id = t.sel(), rev = t.model().rev;
    if (!id) return;
    const first = S.paneId !== id;
    if (!force && !first && S.paneRev === rev) return;
    // a change that touched other items leaves this one's fragment as it is, unless the model's own entry for the item moved (threads.js adds those to the event's codes: a comment filed moves none a change names)
    if (!force && !first && S.paneRev !== null && !(t.touched?.() ?? [id]).includes(id)) { S.paneRev = rev; return; }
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
    showTree(); showConfirm(); putBack();
    sheetSize();
    showFold();
    if (first && t.byId(id)?.ret) t.note?.({event: 'return-point-shown', ref: id, detail: t.byId(id).kind});
    settle();
    applyReveal();
  };

  /* an item's code opened the pane: its heading takes the focus once the item's fragment is in place, the sheet of a phone raised from its minimum */
  const settle = () => {
    const id = S.want;
    const head = id && body.querySelector(`[data-pane="${CSS.escape(id)}"] #thr-pane-h`);
    if (!head) return;
    S.want = null;
    if (S.sheet === 'min') setSheet('half');
    head.focus({preventScroll: true});
  };
  const focusHeading = id => { S.want = id; settle(); };

  /* a record's code: the record opens (its folds too), scrolled to and focused, in the pane when it is there, else in the Record tab */
  const recordOf = id => {
    const sel = `[data-record="${CSS.escape(id)}"], #crit-${CSS.escape(id)}`;
    return body.querySelector(sel) || (recordBox.dataset.ready ? recordBox.querySelector(sel) : null);
  };
  const applyReveal = () => {
    const id = ItemCode.pending;
    if (!id) return;
    const el = recordOf(id);
    if (!el) return;
    ItemCode.pending = null;
    for (let d = el.closest('details'); d; d = d.parentElement?.closest('details')) d.open = true;
    if (!el.hasAttribute('tabindex')) el.tabIndex = -1;
    el.scrollIntoView({block: 'center'});
    el.focus({preventScroll: true});
  };
  const reveal = id => {
    ItemCode.pending = id;
    if (recordOf(id)) { applyReveal(); return; }
    if (T().view() !== 'record') T().go('record'); else drawRecord(true);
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
    recordBox.dataset.ready = '1';
    restore(recordBox, snap, true);
    applyReveal();
  };

  /* messages: a code of an item in them is a link that selects it */
  const linked = text => esc(text).replace(/\b([GPOUZ][1-9]\d*)\b/g, (m, id) => {
    const n = T().byId(id);
    return n ? ItemCode.html(id, {...ItemCode.facts(n), view: T().view() === 'record' ? 'outline' : T().view()}) : m;
  });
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
  const missing = (form, sub) => {
    const need = (form.dataset.required || '').split(/\s+/).filter(Boolean);
    for (const name of need) {
      if (sub?.name === 'comment' && name !== 'text') continue;
      if (name === 'choice') {
        const pick = form.querySelector('input[name="choice"]:checked');
        if (!pick) return [form.querySelector('input[name="choice"]'), 'Pick one of the choices first.'];
        const note = pick.hasAttribute('data-needs-note') && form.querySelector(`[name="note:${CSS.escape(pick.value)}"]`);
        if (note && !note.value.trim()) return [note, 'This choice needs its comment: write it in the option\'s comment box.'];
      } else if (name === 'picks') { if (!form.querySelector('input[name^="pick:"]:checked')) return [form.querySelector('input[name^="pick:"]'), 'Pick an option for at least one item first.']; }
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
        sending.delete(key);
        await Promise.all([drawPane(true), drawRecord(true)]);
        return true;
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
  // Withdraw: the entry is removed unless a session took it first; either way the reason is said
  const withdraw = async form => {
    if (form.hasAttribute('aria-busy')) return;
    const id = form.dataset.withdraw;
    lock(form, true); say(form, '');
    try {
      const r = await fetch(form.getAttribute('action'), {method: 'POST', credentials: 'same-origin', redirect: 'manual',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'}, body: new URLSearchParams(new FormData(form))});
      if (r.type === 'opaqueredirect' || r.ok) {
        S.restore = JSON.parse(form.dataset.restore || 'null');
        if (S.restore?.form === 'tree') S.treeAct = S.restore.action;
        toast(`Withdrawn ${id}: what you wrote is back in its form.`);
        await Promise.all([drawPane(true), drawRecord(true)]);
        return;
      }
      lock(form, false);
      say(form, (await refusalText(r)).replace(/^Not sent/, 'Not withdrawn'));
    } catch (e) {
      lock(form, false);
      say(form, 'Not withdrawn: the viewer did not answer.');
    }
  };
  const fieldsOf = (form, sub) => {
    const data = new URLSearchParams(new FormData(form, sub?.type === 'submit' ? sub : undefined));
    if (form.dataset.prefix && data.get('text')) data.set('text', form.dataset.prefix + data.get('text'));
    if (form.dataset.form === 'tree' && form.dataset.action === 'park') data.set('trigger', triggerOf(form) || '');
    return data;
  };
  // the start of the piece that builds a question, sent after its answer: the word its own Start sends
  const startAfter = async id => {
    let why = 'the viewer did not answer';
    try {
      const r = await fetch(root.dataset.say, {method: 'POST', credentials: 'same-origin', redirect: 'manual',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'}, body: new URLSearchParams({token: root.dataset.token, ref: id, word: 'start'})});
      if (r.type === 'opaqueredirect' || r.ok) { toast(`Start of ${id} sent. A session files it.`); await drawPane(true); return; }
      why = (await refusalText(r)).replace(/^Not sent \(\d+\): /, '');
    } catch (e) { /* the default why */ }
    toast(`Answered; the start of ${id} was not sent: ${why}`);
  };
  const submit = async (form, sub) => {
    if (form.hasAttribute('aria-busy')) return;
    const lack = missing(form, sub);
    if (lack) { say(form, lack[1]); lack[0]?.focus(); return; }
    if (form.dataset.confirm && !form.querySelector('.thr-confirm')) { askConfirm(form); return; }
    if (await post(form, fieldsOf(form, sub)) && sub?.dataset.start) await startAfter(sub.dataset.start);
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

  // the band's Revoke of the standing grant: an action on the ledger itself, no item
  const revoke = async () => {
    try {
      const r = await fetch(root.dataset.say, {method: 'POST', credentials: 'same-origin', redirect: 'manual',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'}, body: new URLSearchParams({token: root.dataset.token, action: 'revoke', item: '', text: ''})});
      if (r.type === 'opaqueredirect' || r.ok) toast('Revoke sent. A session files it; the grant holds until then.');
      else toast(await refusalText(r));
    } catch (e) { toast('Not sent: the viewer did not answer.'); }
  };

  /* events */
  root.addEventListener('thr:drawn', () => { drawPane(false); drawRecord(false); });
  // a help mark says whether its popover is open (toggle does not bubble: captured)
  document.addEventListener('toggle', e => {
    document.querySelectorAll(`button[popovertarget="${e.target.id}"].help-mark`).forEach(b => b.setAttribute('aria-expanded', String(e.newState === 'open')));
  }, true);
  document.addEventListener('submit', e => {
    const w = e.target.closest?.('form[action$="/withdraw"]');
    if (w && root.contains(w)) { e.preventDefault(); withdraw(w); return; }
    const f = e.target.closest?.('form[action$="/say"]');
    if (!f || !root.contains(f)) return;
    e.preventDefault(); submit(f, e.submitter);
  });
  document.addEventListener('click', e => {
    const t = e.target;
    if (!t.closest) return;
    const rv = t.closest('[data-revoke]');
    if (rv && root.contains(rv)) { e.preventDefault(); e.stopImmediatePropagation(); revoke(); return; }
    const pk = t.closest('[data-pickup]');
    if (pk && root.contains(pk)) { e.preventDefault(); e.stopImmediatePropagation(); pickup(pk.dataset.pickup); return; }
    const at = t.closest('[data-att]');
    if (at && root.contains(at)) {
      // a marker of another ledger (the rail's) opens that ledger's page on the item
      if (at.dataset.attLid && at.dataset.attLid !== root.dataset.lid) { if (!root.dataset.lid) return; e.preventDefault(); location.assign(`/l/${at.dataset.attLid}#outline/${at.dataset.att}`); return; }
      e.preventDefault(); e.stopPropagation();
      S.fold = (t.closest('[data-att-fold]') || at).dataset.attFold;
      if (T().sel() === at.dataset.att) showFold(); else T().go(T().view(), at.dataset.att);
      return;
    }
    const sh = t.closest('[data-sheet-set]');
    if (sh) { setSheet(sh.dataset.sheetSet); return; }
    const pick = t.closest('[data-pick]');
    if (pick && root.contains(pick)) {
      e.preventDefault(); window.ThreadsBand?.close();
      if (pick.dataset.in) T().go(pick.dataset.in, pick.dataset.pick); else T().open(pick.dataset.pick);
      return;
    }
    // a row that links to an item (the rail's, Resume's): the item opens in place, on the page that holds it; the index's own rows (a.pk) are public/index.js's
    const row = t.closest('a[data-lid][data-item]');
    if (row && !(e.ctrlKey || e.metaKey || e.shiftKey || e.altKey || e.button) && !(row.classList.contains('pk') && !root.dataset.lid)
        && (!root.dataset.lid || row.dataset.lid === root.dataset.lid)) {
      e.preventDefault(); T().open(row.dataset.item, row.dataset.lid);
      return;
    }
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
    if (e.key === 'Escape' && S.confirm) { const f = [...document.querySelectorAll('form[data-confirm]')].find(x => formKey(x) === S.confirm); if (f) { endConfirm(f); f.querySelector('button[type="submit"]')?.focus(); } }
  });
  new ResizeObserver(sheetSize).observe(pane);
  wide.addEventListener('change', sheetSize);
  setSheet(S.sheet);
  window.ThreadsPane = {draw: drawPane, record: drawRecord, state: S, esc, short, toast, say, missing, fieldsOf, refusalText, focusHeading, reveal};
  // a code of an item answers here, on the ledger page and on the index alike: the page's own Threads.open selects it, in place
  ItemCode.use((id, lid) => {
    if (ItemCode.isRecord(id)) { if (!T().reveal) return false; T().reveal(id); return true; }
    return T().open(id, lid) !== false;
  });
  if (window.Threads) { drawPane(false); drawRecord(false); }
})();

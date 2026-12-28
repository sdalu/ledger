"use strict";

// One word for several pieces, in the band's Waiting on you panel: each set
// of two or more pieces that await the same words (band.groups) has a block
// at the head of the list, what it would do (pieces, words, the highest step
// and work risk, the pieces that cannot be taken back) and Send all behind a
// confirm. The send is one request, POST data-say + "-all" (token, refs, word):
// one word entry per piece, or none, refused when a piece no longer awaits
// exactly those words or already has a word not filed. Loaded after
// public/threads_pane.js; it works the panel through an observer on the band.
(() => {
  const root = document.getElementById('threads');
  const band = document.getElementById('thr-band');
  const P = window.ThreadsPane;
  if (!root || !band || !P) return;
  let asking = null, says = '', sending = false;
  const groups = () => window.Threads.model().band?.groups || [];
  const idOf = g => g.refs.join(' ');
  const rate = (cls, n, what) => n == null ? '' : ` <span class="${cls}">highest ${what} risk ${n}/10</span>`;

  const block = g => {
    const s = g.summary, id = idOf(g), words = g.words.join(', ');
    const links = g.refs.map(r => { const n = window.Threads.byId(r); return n ? window.Threads.code(n) : ItemCode.html(r, {inert: true}); }).join(' ');
    const acts = asking === id
      ? `<span>Send ${s.words} words to ${s.count} pieces? One entry per piece, or none.</span> <button type="button" class="thr-btn is-small is-primary" data-group-go="${P.esc(id)}">Confirm</button> <button type="button" class="thr-btn is-small" data-group-cancel>Cancel</button>`
      : `<button type="button" class="thr-btn is-small is-primary" data-group-send="${P.esc(id)}"${sending ? ' disabled' : ''}>Send all ${s.words} words</button>`;
    const irreversible = s.irreversible.length ? ` <span class="thr-mtag">irreversible: ${P.esc(s.irreversible.join(', '))}</span>` : '';
    return `<section class="thr-group" data-groups-x><p class="thr-owes">${s.count} await the same words: ${P.esc(g.labels.join(' + '))}</p><p class="thr-hint">${s.count} pieces, ${s.words} words${rate('', s.step, 'step')}${rate('', s.work, 'work')}${irreversible}</p><p class="thr-hint">${links}</p><p class="thr-btns">${acts}</p>${says && asking === id ? `<p class="thr-fmsg" role="alert">${P.esc(says)}</p>` : ''}<span hidden data-words="${P.esc(words)}"></span></section>`;
  };

  const watch = new MutationObserver(() => augment());
  const augment = () => {
    watch.disconnect();
    band.querySelectorAll('[data-groups-x]').forEach(n => n.remove());
    const list = band.querySelector('#thr-wpanel ul');
    if (list && groups().length) list.insertAdjacentHTML('beforebegin', groups().map(block).join(''));
    watch.observe(band, {childList: true});
  };

  const send = async id => {
    const g = groups().find(x => idOf(x) === id);
    if (!g || sending) return;
    sending = true; says = '';
    augment();
    let ok = false;
    try {
      const r = await fetch(root.dataset.say + '-all', {method: 'POST', credentials: 'same-origin', redirect: 'manual',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: new URLSearchParams({token: root.dataset.token, refs: id, word: g.words.join(', ')})});
      ok = r.type === 'opaqueredirect' || r.ok;
      if (!ok) says = await P.refusalText(r);
    } catch (e) { says = 'Not sent: the viewer did not answer.'; }
    sending = false;
    if (ok) {
      asking = null;
      P.toast(`${g.summary.words} words sent to ${g.summary.count} pieces. A session files them.`);
      await Promise.all([P.draw(true), P.record(true)]);
    }
    window.ThreadsBand?.draw();
    augment();
  };

  band.addEventListener('click', e => {
    const t = e.target.closest?.('[data-group-send], [data-group-go], [data-group-cancel]');
    if (!t) return;
    if (t.dataset.groupSend !== undefined) { asking = t.dataset.groupSend; says = ''; augment(); band.querySelector('[data-group-go]')?.focus(); }
    else if (t.dataset.groupCancel !== undefined) { asking = null; says = ''; augment(); band.querySelector('[data-group-send]')?.focus(); }
    else send(t.dataset.groupGo);
  });
  root.addEventListener('thr:drawn', augment);
  augment();
})();

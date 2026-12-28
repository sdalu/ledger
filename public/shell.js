"use strict";

// The shell of the index and of the ledger page (public/shell.css): the
// width class the window is in, the rail (collapsed, open, or a drawer on a
// phone), the splitter that sets the pane's width, and the context column of
// the widest class, to which the pane's folds move. What the user set is kept
// for each width class, so a narrow window's choice does not become a wide
// one's.
(() => {
  const shell = document.getElementById('threads');
  if (!shell || !shell.classList.contains('shell')) return;
  const $ = (s, r = document) => r.querySelector(s);
  const rail = $('#rail', shell), pane = $('#thr-pane', shell), split = $('[data-split="pane"]', shell);
  const toggle = $('[data-rail-toggle]', shell), context = $('#thr-context', shell);
  const PANE = {min: 22, max: 34};
  const rem = () => parseFloat(getComputedStyle(document.documentElement).fontSize) || 16;
  const store = (k, v) => {
    try { if (v === undefined) return JSON.parse(localStorage.getItem(k) || 'null'); localStorage.setItem(k, JSON.stringify(v)); } catch (e) { /* storage may be refused */ }
    return null;
  };

  /* the width class: s under 64rem, m, l from 100rem (two views), xl from 140rem (a context column) */
  const queries = [['xl', matchMedia('(min-width: 140rem)')], ['l', matchMedia('(min-width: 100rem)')], ['m', matchMedia('(min-width: 64rem)')]];
  const classOf = () => (queries.find(([, q]) => q.matches) || ['s'])[0];
  let wc = classOf();
  const mine = () => store(`ledger-shell:${wc}`) || {};
  const keep = patch => store(`ledger-shell:${wc}`, {...mine(), ...patch});

  /* the pane's width, 22 to 34rem, set by the splitter */
  const setPane = (w, save = true) => {
    const v = Math.min(PANE.max, Math.max(PANE.min, Math.round(w * 4) / 4));
    shell.style.setProperty('--pane-w', `${v}rem`);
    if (split) {
      split.setAttribute('aria-valuenow', String(Math.round(v)));
      split.setAttribute('aria-valuetext', `${v} rem`);
    }
    if (save) keep({pane: v});
    return v;
  };
  const paneRem = () => pane.getBoundingClientRect().width / rem();
  if (split) {
    split.setAttribute('aria-valuemin', String(PANE.min));
    split.setAttribute('aria-valuemax', String(PANE.max));
    split.addEventListener('pointerdown', e => {
      split.setPointerCapture(e.pointerId);
      split.dataset.drag = '1';
      e.preventDefault();
    });
    split.addEventListener('pointermove', e => {
      if (!split.dataset.drag) return;
      setPane((pane.getBoundingClientRect().right - e.clientX) / rem());
    });
    const end = e => { delete split.dataset.drag; try { split.releasePointerCapture(e.pointerId); } catch (x) { /* not captured */ } };
    split.addEventListener('pointerup', end);
    split.addEventListener('pointercancel', end);
    split.addEventListener('keydown', e => {
      const step = e.shiftKey ? 4 : 1, now = paneRem();
      const to = {ArrowLeft: now + step, ArrowRight: now - step, Home: PANE.min, End: PANE.max}[e.key];
      if (to === undefined) return;
      e.preventDefault();
      setPane(to);
    });
  }

  /* the rail: collapsed or open from 64rem, a drawer under it */
  const scrim = document.createElement('div');
  scrim.className = 'rail-scrim';
  scrim.hidden = true;
  shell.append(scrim);
  const railState = () => {
    const kept = mine().rail;
    if (wc === 's') return 'closed';
    return kept || (wc === 'm' ? 'collapsed' : 'open');
  };
  const setRail = (state, save = true) => {
    if (!rail) return;
    rail.dataset.state = state;
    const on = state === 'open';
    if (toggle) {
      toggle.setAttribute('aria-expanded', String(on));
      toggle.title = on ? 'Fold the rail' : 'Open the rail';
    }
    scrim.hidden = !(wc === 's' && on);
    if (wc === 's') rail.inert = !on; else rail.inert = false;
    if (save && wc !== 's') keep({rail: state});
  };
  toggle?.addEventListener('click', () => setRail(rail.dataset.state === 'open' ? (wc === 's' ? 'closed' : 'collapsed') : 'open'));
  scrim.addEventListener('click', () => setRail('closed'));
  document.addEventListener('keydown', e => { if (e.key === 'Escape' && wc === 's' && rail?.dataset.state === 'open') { setRail('closed'); toggle?.focus(); } });
  // a link to a part of the rail opens it
  document.addEventListener('click', e => {
    const a = e.target.closest?.('a[href^="#"]');
    if (!a || !rail || a.getAttribute('href').length < 2) return;
    const target = document.getElementById(a.getAttribute('href').slice(1));
    if (target && rail.contains(target) && rail.dataset.state !== 'open') setRail('open', false);
  });
  // the rail's own links leave a phone's drawer
  rail?.addEventListener('click', e => { if (wc === 's' && e.target.closest('a[href]')) setRail('closed'); });

  /* the context column: the selected item's branch and the pane's folds, open */
  const branch = () => {
    const t = window.Threads;
    const sel = t?.sel?.();
    if (!sel || !t.path || !t.nodes().length) return '';
    const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');
    const row = n => `<a href="#${t.view()}/${n.id}" data-pick="${n.id}">${ItemCode.html(n.id, {state: n.state, title: n.title, inert: true})} ${esc(n.title)}</a>`;
    return `<h3>Branch</h3><p class="thr-branch">${t.path(sel).map(row).join(' › ')}</p>`;
  };
  const drawBranch = () => {
    let box = context.querySelector('[data-branch-box]');
    if (!box) { box = document.createElement('div'); box.dataset.branchBox = ''; context.prepend(box); }
    box.innerHTML = branch();
  };
  const fill = () => {
    if (!context || wc !== 'xl') return;
    const folds = [...pane.querySelectorAll('[data-pane-body] .thr-fold-d:not([data-key="tree"])')];
    drawBranch();
    if (!folds.length) return;
    context.querySelectorAll('.thr-fold-d').forEach(d => d.remove());
    for (const d of folds) { d.open = true; context.append(d); }
  };
  const paneBody = $('[data-pane-body]', pane);
  if (paneBody && context) new MutationObserver(fill).observe(paneBody, {childList: true});
  shell.addEventListener('thr:drawn', () => { if (wc === 'xl' && context) drawBranch(); });

  /* a change of class: what was kept for it, and the pane drawn again where the context took its folds */
  const apply = () => {
    const before = wc;
    wc = classOf();
    document.documentElement.dataset.wc = wc;
    const kept = mine();
    setPane(kept.pane ?? ({m: 26, l: 28, xl: 30}[wc] ?? 26), false);
    setRail(railState(), false);
    if (before !== wc && (before === 'xl' || wc === 'xl')) {
      if (context) context.innerHTML = '';
      window.ThreadsPane?.draw(true);
    }
  };
  for (const [, q] of queries) q.addEventListener('change', apply);
  apply();
  if (wc === 'xl') fill();
})();

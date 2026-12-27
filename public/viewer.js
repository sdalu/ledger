
(() => {
  // the path the viewer is served under, "" at the root: the server
  // writes data-root="/" and gives it the prefix, as every root-relative
  // URL of the page (LedgerViewer::Mount)
  const ROOT = (document.body.dataset.root || '/').replace(/\/$/, '');
  let here = document.body.dataset.stamp;
  // the page as the server sent it, before anything below opens a fold or
  // wakes a button: what a change made elsewhere is compared with
  const sentMain = document.querySelector('main')?.cloneNode(true);
  // the side list and the goal's words are folds on a narrow page and open
  // while the page is wide; narrow, each keeps its own state
  const wide = matchMedia('(min-width: 64rem)');
  // looked up each time: a goal or a list drawn anew in place brings
  // folds of its own
  const WIDTH = 'details.sections, .ledger-main > .goal > .goal-words';
  const widthFolds = () => [...document.querySelectorAll(WIDTH)];
  // a fold with an id keeps its state for the tab: on load, and in a part
  // drawn again after a change
  const foldsIn = root => {
    for (const d of [...(root.matches?.('details[id]') ? [root] : []), ...root.querySelectorAll('details[id]')]) {
      try {
        const v = sessionStorage.getItem('open:' + d.id);
        if (v !== null) d.open = v === '1';
      } catch (e) {}
      d.addEventListener('toggle', () => {
        if (d.matches(WIDTH) && wide.matches) return;
        try { sessionStorage.setItem('open:' + d.id, d.open ? '1' : '0'); } catch (e) {}
      });
    }
  };
  foldsIn(document);
  const narrowState = new WeakMap(widthFolds().map(d => [d, d.open]));
  // a toggle does not bubble: the document hears it while capturing
  document.addEventListener('toggle', e => {
    if (e.target.matches?.(WIDTH) && !wide.matches) narrowState.set(e.target, e.target.open);
  }, true);
  const fitFolds = () => {
    for (const d of widthFolds()) d.open = wide.matches || (narrowState.has(d) ? narrowState.get(d) : d.open);
  };
  fitFolds();
  wide.addEventListener('change', fitFolds);
  // the text selected outside a form, for the quote buttons. They stay
  // hidden until a first selection, a greyed button giving no reason why;
  // after it they are enabled only while there is a selection to quote.
  // A tap on the button can clear the selection just before its click, so
  // a cleared selection disables them only after a moment
  let quote = '', seen = false, lapse = 0;
  const quotable = on => {
    for (const b of document.querySelectorAll('button.a-quote')) { b.hidden = !seen; b.disabled = !on; }
  };
  // text selected inside a field is the user's own draft, never a quote,
  // even while the page keeps a selection of its own elsewhere
  const inField = () => {
    const f = document.activeElement;
    return !!f && f.matches('textarea, input') && f.selectionStart !== f.selectionEnd;
  };
  const look = () => {
    const s = document.getSelection();
    const t = s ? s.toString().trim() : '';
    const n = s && s.anchorNode && (s.anchorNode.nodeType === 1 ? s.anchorNode : s.anchorNode.parentElement);
    clearTimeout(lapse);
    if (!t || (n && n.closest('form')) || inField()) {
      if (quote) lapse = setTimeout(() => { quote = ''; quotable(false); }, 400);
      return;
    }
    quote = t;
    seen = true;
    quotable(true);
  };
  document.addEventListener('selectionchange', look);
  document.addEventListener('select', look, true);
  // what batch mode says on the buttons and forms of a root, once the tray
  // is known (below)
  let labelBatch = () => {};
  // the controls that need script, woken in a root: the whole page on load,
  // a card swapped in after a send
  // The form of a question with choices, wired once per form: a click on
  // the picked radio clears it, and the Clear choice button, shown while
  // a pick is made, does the same for the keyboard and a screen reader
  // (Space on a checked radio keeps it); a choice that asks for a comment
  // opens its fold and requires the text while it is picked; a comment on
  // an option that is not the one picked is said, beside it; with nothing
  // picked and a comment written, the submit button sends the comments as
  // a comment on the question; Send comment only shows while a pick and a
  // comment both stand. While Send is disabled a line under it says what
  // enables it, tied to the button by aria-describedby. The server refuses
  // what is left unsaid here.
  let hints = 0;
  const choiceForm = form => {
    const radios = [...form.querySelectorAll('input[name="choice"], input[name^="pick:"]')];
    const tiles = [...form.querySelectorAll('.choice')].filter(c => c.querySelector('textarea'));
    const clears = [...form.querySelectorAll('button.a-clear-choice')];
    const main = form.querySelector('.actions > button[type="submit"]:not(.a-comment-only)');
    const only = form.querySelector('button.a-comment-only');
    const status = form.querySelector('.say-status');
    const label = main && [...main.childNodes].filter(n => n.nodeType === 3 && n.nodeValue.trim()).pop();
    const usual = label && label.nodeValue;
    // the line saying an option is not the choice stands from the start,
    // tied to its comment box, so that it is read when the box is
    const warns = new Map();
    for (const c of tiles) {
      const ta = c.querySelector('textarea');
      const w = document.createElement('p');
      w.className = 'comment-unchosen';
      w.id = c.querySelector('input[type="radio"]').id + '-unchosen';
      w.setAttribute('role', 'status');
      ta.setAttribute('aria-describedby', [ta.getAttribute('aria-describedby'), w.id].filter(Boolean).join(' '));
      ta.after(w);
      warns.set(c, w);
    }
    // the line under the buttons saying what enables Send: it is there
    // while nothing is picked or written, the button names it only then
    const hint = document.createElement('p');
    hint.className = 'send-hint';
    hint.id = 'send-hint-' + (++hints);
    hint.hidden = true;
    const perItem = radios.some(r => r.name.startsWith('pick:'));
    hint.textContent = (perItem ? 'Pick an option for an item' : 'Pick an option') + ' or write a comment to send.';
    const actions = main && main.closest('.actions');
    if (actions) actions.after(hint);
    // a send in flight holds the card's buttons: they are not touched
    const busy = () => !!(form.closest('li') || document).querySelector('[aria-busy="true"]');
    const sync = () => {
      const picked = radios.some(r => r.checked);
      const written = [...form.querySelectorAll('textarea[name="text"], textarea[name^="note:"]')]
        .some(t => t.value.trim() !== '');
      for (const c of tiles) {
        const ta = c.querySelector('textarea');
        const on = c.querySelector('input[type="radio"]').checked;
        if (c.querySelector('.comment-needed')) {
          ta.required = on;
          if (on) c.querySelector('details').open = true;
        }
        const said = ta.value.trim() !== '' && picked && !on ? 'This option is not your choice' : '';
        const w = warns.get(c);
        if (w.textContent !== said) w.textContent = said;
      }
      for (const b of clears) b.hidden = !b.closest('fieldset').querySelector('input[type="radio"]:checked');
      if (only) only.hidden = !(picked && written);
      const lacking = !picked && !written;
      hint.hidden = !lacking;
      if (main) {
        if (lacking) main.setAttribute('aria-describedby', hint.id); else main.removeAttribute('aria-describedby');
      }
      if (!main || busy()) return;
      const asComment = !picked && written;
      main.disabled = !picked && !written;
      main.formNoValidate = asComment;
      if (asComment) main.dataset.asComment = '1'; else delete main.dataset.asComment;
      if (label) label.nodeValue = asComment ? 'Send comments' : usual;
    };
    const say = text => {
      if (!status) return;
      status.textContent = '';
      setTimeout(() => { status.textContent = text; });
    };
    const unpick = group => {
      for (const r of group) r.checked = false;
      sync();
      const item = group[0].closest('fieldset.pick');
      say(item ? 'Choice cleared for ' + item.querySelector('legend').textContent : 'Choice cleared');
      group[0].focus();
    };
    for (const b of clears) {
      b.addEventListener('click', () => unpick([...b.closest('fieldset').querySelectorAll('input[type="radio"]')]));
    }
    // a pointer press on the picked radio or its label arms the click that
    // follows to clear it; a key never arms
    let armed = null;
    const disarm = () => setTimeout(() => { armed = null; });
    form.addEventListener('pointerdown', e => {
      const hit = e.target.closest ? e.target.closest('input[type="radio"], label') : null;
      const r = hit && (hit.matches('input') ? hit : hit.control);
      armed = r && radios.includes(r) && r.checked ? r : null;
    }, true);
    form.addEventListener('pointerup', disarm, true);
    form.addEventListener('pointercancel', disarm, true);
    form.addEventListener('click', e => {
      if (!armed || e.target !== armed) return;
      const r = armed;
      armed = null;
      unpick(radios.filter(x => x.name === r.name));
    });
    form.addEventListener('input', sync);
    form.addEventListener('change', sync);
    form.addEventListener('reset', () => setTimeout(sync));
    sync();
  };
  const wire = root => {
    labelBatch(root);
    // the proposed order as a list of titles moved up and down, written
    // into the comma field (the form's own, kept for a page without
    // script); a field typed in puts the ids it names first in the list
    for (const list of root.querySelectorAll('ol.order-list')) {
      const field = list.closest('details')?.querySelector('input[name="order"]');
      if (!field) continue;
      list.hidden = false;
      const rows = () => [...list.children];
      const ends = () => rows().forEach((li, at, all) => {
        li.querySelector('.a-up').disabled = at === 0;
        li.querySelector('.a-down').disabled = at === all.length - 1;
      });
      const write = () => {
        field.value = rows().map(li => li.dataset.id).join(', ');
        field.dispatchEvent(new Event('input', {bubbles: true}));
      };
      const read = () => {
        const named = field.value.split(',').map(s => s.trim()).filter(Boolean);
        const byId = new Map(rows().map(li => [li.dataset.id, li]));
        for (const id of [...named].reverse()) if (byId.has(id)) list.prepend(byId.get(id));
        ends();
      };
      list.addEventListener('click', e => {
        const b = e.target.closest('button.a-up, button.a-down');
        if (!b || b.disabled) return;
        const li = b.closest('li'), up = b.classList.contains('a-up');
        if (up) li.previousElementSibling.before(li); else li.nextElementSibling.after(li);
        ends();
        write();
        // a button at an end of the list is disabled: the focus moves to its twin
        (b.disabled ? li.querySelector(up ? '.a-down' : '.a-up') : b).focus();
      });
      field.addEventListener('input', e => { if (e.isTrusted) read(); });
      field.addEventListener('change', read);
      read();
    }
    for (const b of root.querySelectorAll('button.a-quote')) {
      b.hidden = !seen;
      b.disabled = !quote;
      // a press on the button leaves the page's selection as it is
      b.addEventListener('mousedown', e => e.preventDefault());
      b.addEventListener('click', () => {
        if (!quote) return;
        const ta = b.form.querySelector('textarea[name="text"]');
        const fold = ta.closest('details');
        if (fold) fold.open = true;
        const q = quote.split('\n').map(l => '> ' + l).join('\n');
        // a blank line after the quote: a comment typed straight below a
        // quoted line would read as part of the quote
        ta.value = (ta.value.trim() ? ta.value.replace(/\s*$/, '\n\n') : '') + q + '\n\n';
        ta.focus();
        ta.setSelectionRange(ta.value.length, ta.value.length);
      });
    }
    for (const form of root.querySelectorAll('form.say')) {
      if (form.dataset.choices || !form.querySelector('input[name="choice"], input[name^="pick:"]')) continue;
      form.dataset.choices = '1';
      choiceForm(form);
    }
    // a word sent while the comment box holds text carries the comment:
    // each word button says so, so that it is not taken for the word alone
    for (const form of root.querySelectorAll('form.say')) {
      const ta = form.querySelector('.comment-box textarea');
      const words = [...form.querySelectorAll('.word-choices button[name="word"]')];
      if (!ta || !words.length) continue;
      const mark = () => {
        const on = ta.value.trim() !== '';
        for (const b of words) {
          let s = b.querySelector('.with-comment');
          if (on && !s) {
            s = document.createElement('span');
            s.className = 'with-comment';
            s.textContent = '(with comment)';
            b.append(s);
          } else if (!on && s) s.remove();
        }
      };
      ta.addEventListener('input', mark);
      form.addEventListener('reset', () => setTimeout(mark));
      mark();
    }
    // Cancel on a request closes its fold and gives the focus back to the
    // trash that opened it; without script the trash closes it as well
    for (const b of root.querySelectorAll('button.a-cancel:not(.give-all *)')) {
      b.hidden = false;
      b.addEventListener('click', () => {
        const fold = b.closest('details');
        fold.open = false;
        fold.querySelector('summary').focus();
      });
    }
    wireMockups(root);
  };
  // the thumbnails and Expand buttons of a root open the lightbox; the
  // item pane's script (threads_pane.js) calls it on the pictures it draws
  const wireMockups = root => {
    for (const b of root.querySelectorAll('button.a-expand')) {
      b.hidden = false;
      b.addEventListener('click', () => expand(b));
    }
  };
  window.wireMockups = wireMockups;
  wire(document);
  // what was chosen or typed and not sent, kept per ledger and item in
  // sessionStorage (keepDrafts), is put back on load with a line saying
  // so; a choice no longer offered is said, not dropped silently; a send
  // clears it; without storage nothing is kept
  const lid = (location.pathname.match(/^\/l\/([^/]+)/) || [])[1] || '';
  // the answer forms in a root, each under its item's ref (#2 for a second
  // form of the same item)
  const formsIn = root => {
    const seen = {};
    const out = [];
    for (const f of root.querySelectorAll('form.say')) {
      const ref = f.elements.ref && f.elements.ref.value;
      if (!ref || f.closest('.drop-fold')) continue;
      seen[ref] = (seen[ref] || 0) + 1;
      out.push([f, ref + (seen[ref] > 1 ? '#' + seen[ref] : '')]);
    }
    return out;
  };
  const draftForms = () => formsIn(document).map(([f, ref]) => [f, 'draft:' + lid + ':' + ref]);
  // what a form holds that the server did not send, or null
  const draftOf = f => {
    const radios = {}, texts = {};
    const all = [...f.querySelectorAll('input[type="radio"]')];
    for (const r of all) {
      if (r.checked && r.checked !== r.defaultChecked) radios[r.name] = r.value;
    }
    // a pick the server drew checked and the user cleared: kept as empty
    for (const r of all) {
      if (r.defaultChecked && !all.some(x => x.name === r.name && x.checked)) radios[r.name] = '';
    }
    for (const t of f.querySelectorAll('textarea, input[type="text"]')) {
      if (t.value !== t.defaultValue) texts[t.name] = t.value;
    }
    return Object.keys(radios).length || Object.keys(texts).length ? {radios, texts} : null;
  };
  // leaving: a form whose send is in flight, landed or unconfirmed holds
  // no draft, only what was typed and not sent is kept
  const inFlight = f => !!f.querySelector('[aria-busy="true"], .send-unconfirmed, .sent');
  const keepDrafts = (leaving = false) => {
    for (const [f, key] of draftForms()) {
      if (leaving && inFlight(f)) continue;
      const d = draftOf(f);
      try {
        if (d) sessionStorage.setItem(key, JSON.stringify(d));
        else if (!leaving) sessionStorage.removeItem(key);
      } catch (e) {}
    }
  };
  // a reload or a restored tab keeps what was typed through the same restore
  addEventListener('pagehide', () => keepDrafts(true));
  const letterOf = v => v.split(' = ')[0].replace(/^(pick|note):/, '');
  // a draft put back into a form drawn anew, with a line saying what came
  // back and what is no longer offered; `since` names what came between
  const putBack = (f, d, since) => {
    const kept = [], gone = [];
    for (const [name, value] of Object.entries(d.radios || {})) {
      if (value === '') {
        const group = [...f.querySelectorAll('input[type="radio"]')].filter(x => x.name === name);
        if (!group.length) continue;
        for (const x of group) x.checked = false;
        group[0].dispatchEvent(new Event('change', {bubbles: true}));
        kept.push('your cleared choice');
        continue;
      }
      const r = [...f.querySelectorAll('input[type="radio"]')].find(x => x.name === name && x.value === value);
      if (r) {
        r.checked = true;
        r.dispatchEvent(new Event('change', {bubbles: true}));
        kept.push('your choice ' + letterOf(value));
      } else gone.push('Your choice ' + letterOf(value));
    }
    let typed = 0;
    for (const [name, value] of Object.entries(d.texts || {})) {
      const t = [...f.querySelectorAll('textarea, input[type="text"]')].find(x => x.name === name);
      if (t) {
        t.value = value;
        // what reads the field (the order list, the unchosen-option line) follows it
        t.dispatchEvent(new Event('change', {bubbles: true}));
        const fold = t.closest('details');
        if (fold) fold.open = true;
        typed++;
      } else gone.push('Your comment on ' + letterOf(name));
    }
    if (typed) kept.push(typed > 1 ? 'your comments' : 'your comment');
    const lines = [];
    if (kept.length) lines.push('Kept from before the ' + since + ': ' + kept.join(' and ') + ', not sent yet.');
    for (const g of gone) lines.push(g + ' is no longer offered; nothing was sent.');
    if (!lines.length) return;
    const p = document.createElement('p');
    p.className = 'draft-note';
    p.setAttribute('role', 'status');
    p.textContent = lines.join(' ');
    f.prepend(p);
  };
  // a send clears the draft its form kept
  const clearOnSend = root => {
    for (const [f, ref] of formsIn(root)) {
      const key = 'draft:' + lid + ':' + ref;
      f.addEventListener('submit', () => { try { sessionStorage.removeItem(key); } catch (e) {} });
    }
  };
  clearOnSend(document);
  for (const [f, key] of draftForms()) {
    let d = null;
    try {
      d = JSON.parse(sessionStorage.getItem(key) || 'null');
      sessionStorage.removeItem(key);
    } catch (e) { d = null; }
    if (d) putBack(f, d, 'reload');
  }
  // a mockup opens beside the page when there is room for both, over it
  // when there is not; the frame keeps the card's sandbox; closing gives
  // the focus back to the button that opened it
  let pane = null, dlg = null, opener = null;
  const shell = (tag, cls, id) => {
    const box = document.createElement(tag);
    box.className = cls;
    box.innerHTML = '<header><span class="pane-title" id="' + id + '"></span><span class="pane-actions">'
      + '<button type="button" class="a-full" aria-pressed="false">__ICON_MAXIMIZE__<span>Full window</span></button>'
      + '<button type="button" class="a-close">__ICON_X__Close</button></span></header><div class="pane-view"></div>';
    box.setAttribute('aria-labelledby', id);
    // the same pane over the whole browser window, the page under it; the
    // same button or Esc brings it back to its place
    const full = box.querySelector('.a-full');
    full.addEventListener('click', () => setFull(box, !box.classList.contains('is-full')));
    document.body.append(box);
    return box;
  };
  // the pane's width, a share of the window kept in localStorage: a
  // separator on its left edge sets it by pointer or keys, and the
  // stylesheet's --pane-width gives the page the same room
  const PANE_MIN = 33, PANE_MAX = 80, PANE_DEFAULT = 50, paneKey = 'pane-width';
  const paneShare = () => {
    let v = NaN;
    try { v = parseFloat(localStorage.getItem(paneKey)); } catch (e) { v = NaN; }
    return Number.isFinite(v) ? Math.min(PANE_MAX, Math.max(PANE_MIN, v)) : PANE_DEFAULT;
  };
  const setPaneShare = (sep, pct, keep) => {
    const v = Math.min(PANE_MAX, Math.max(PANE_MIN, Math.round(pct * 10) / 10));
    document.documentElement.style.setProperty('--pane-width', v + 'vw');
    sep.setAttribute('aria-valuenow', String(Math.round(v)));
    if (keep) { try { localStorage.setItem(paneKey, String(v)); } catch (e) {} }
    return v;
  };
  const paneSeparator = () => {
    const sep = document.createElement('div');
    sep.className = 'pane-sep';
    sep.setAttribute('role', 'separator');
    sep.setAttribute('aria-orientation', 'vertical');
    sep.setAttribute('aria-label', 'Picture width');
    sep.setAttribute('aria-valuemin', String(PANE_MIN));
    sep.setAttribute('aria-valuemax', String(PANE_MAX));
    sep.tabIndex = 0;
    setPaneShare(sep, paneShare(), false);
    let share = paneShare(), lastUp = 0, lastX = 0;
    const drag = e => { share = setPaneShare(sep, 100 * (document.documentElement.clientWidth - e.clientX) / innerWidth, false); };
    sep.addEventListener('pointerdown', e => {
      if (e.button !== 0) return;
      sep.setPointerCapture(e.pointerId);
      sep.classList.add('is-dragging');
      document.body.classList.add('is-resizing');
    });
    sep.addEventListener('pointermove', e => { if (sep.hasPointerCapture(e.pointerId)) drag(e); });
    const end = e => {
      if (!sep.hasPointerCapture(e.pointerId)) return;
      sep.releasePointerCapture(e.pointerId);
      sep.classList.remove('is-dragging');
      document.body.classList.remove('is-resizing');
      setPaneShare(sep, share, true);
    };
    sep.addEventListener('pointerup', e => {
      end(e);
      // a double-click resets the width; counted here because Firefox
      // reports each click of a captured pointer as a first one
      const now = e.timeStamp, still = Math.abs(e.clientX - lastX) < 4;
      if (now - lastUp < 500 && still) { share = setPaneShare(sep, PANE_DEFAULT, true); lastUp = 0; }
      else { lastUp = now; lastX = e.clientX; }
    });
    sep.addEventListener('pointercancel', end);
    sep.addEventListener('keydown', e => {
      const step = {ArrowLeft: 2, ArrowRight: -2}[e.key];
      if (step !== undefined) share = setPaneShare(sep, share + step, true);
      else if (e.key === 'Home') share = setPaneShare(sep, PANE_DEFAULT, true);
      else return;
      e.preventDefault();
    });
    return sep;
  };
  const setFull = (box, on) => {
    box.classList.toggle('is-full', on);
    const full = box.querySelector('.a-full');
    full.setAttribute('aria-pressed', on ? 'true' : 'false');
    full.querySelector('span').textContent = on ? 'Exit full window' : 'Full window';
  };
  const fill = (box, b) => {
    box.querySelector('.pane-title').textContent = b.dataset.label;
    const view = box.querySelector('.pane-view');
    view.replaceChildren();
    let el;
    if (b.dataset.kind === 'image') {
      el = document.createElement('img');
      el.alt = 'mockup ' + b.dataset.label;
      el.src = b.dataset.src;
    } else if (b.dataset.kind === 'text') {
      // a pair's side holds its own full copy, so After shows After
      const own = b.closest('.side') || b.closest('figure');
      el = (own.querySelector('pre.figure-full') || own.querySelector('pre')).cloneNode(true);
      el.hidden = false;
    } else {
      el = document.createElement('iframe');
      el.setAttribute('sandbox', 'allow-scripts');
      el.title = 'mockup ' + b.dataset.label;
      el.src = b.dataset.src;
    }
    view.append(el);
  };
  const paneOpen = () => pane && !pane.hidden;
  // the picture the pane shows is marked on the page, so the eye finds
  // which one it is among its neighbours; one at a time
  const markShown = b => {
    for (const m of document.querySelectorAll('button.a-expand[aria-current]')) m.removeAttribute('aria-current');
    if (b) b.setAttribute('aria-current', 'true');
  };
  const closePane = (refocus = true) => {
    if (!paneOpen()) return;
    setFull(pane, false);
    pane.hidden = true;
    document.body.classList.remove('is-paned');
    markShown(null);
    if (refocus && opener) opener.focus();
  };
  const expand = b => {
    opener = b;
    markShown(wide.matches ? b : null);
    if (wide.matches) {
      if (!pane) {
        pane = shell('aside', 'mock-pane', 'mock-pane-title');
        pane.querySelector('.a-close').addEventListener('click', () => closePane());
        pane.prepend(paneSeparator());
      }
      fill(pane, b);
      pane.hidden = false;
      document.body.classList.add('is-paned');
      pane.querySelector('.a-close').focus();
    } else {
      if (!dlg) {
        dlg = shell('dialog', 'mock-dialog', 'mock-dialog-title');
        dlg.querySelector('.a-close').addEventListener('click', () => dlg.close());
        dlg.addEventListener('close', () => { setFull(dlg, false); if (opener) opener.focus(); });
        // a dialog's Esc steps out of the full window before it closes
        dlg.addEventListener('cancel', e => { if (dlg.classList.contains('is-full')) { e.preventDefault(); setFull(dlg, false); } });
      }
      fill(dlg, b);
      dlg.showModal();
    }
  };
  // Esc leaves the full window first, then closes the pane
  document.addEventListener('keydown', e => {
    if (e.key !== 'Escape') return;
    if (paneOpen() && pane.classList.contains('is-full')) setFull(pane, false); else closePane();
  });
  // an open status tag is one pill: a click on its explanation closes it
  // too, not only a click on the word (the summary toggles by itself)
  document.addEventListener('click', e => {
    const fold = e.target.closest('details.status-fold[open]');
    if (fold && !e.target.closest('summary')) fold.open = false;
  });
  // a window narrowed below the pane's width moves the mockup over the page
  // a link to the note box opens its fold and puts the cursor in it
  const toNote = () => {
    const box = document.getElementById('say-note');
    if (!box) return;
    box.closest('details').open = true;
    box.focus();
  };
  // delegated: the head is swapped after a send
  document.addEventListener('click', e => {
    if (!e.target.closest('a[href="#say-note"]')) return;
    e.preventDefault();
    toNote();
  });
  if (location.hash === '#say-note') toNote();
  // a link to a card or a criterion inside a closed fold (On record) opens
  // every fold around it, then shows it; a piece drawn as a row opens
  // into its card
  const reveal = () => {
    const id = decodeURIComponent(location.hash.slice(1));
    const el = id && id !== 'say-note' && document.getElementById(id);
    if (!el) return;
    for (let f = el.closest('details'); f; f = f.parentElement.closest('details')) f.open = true;
    const row = el.querySelector(':scope > details.piece-row');
    if (row) row.open = true;
    el.scrollIntoView({block: 'start'});
  };
  window.addEventListener('hashchange', reveal);
  reveal();
  // a link to the piece the address already names changes no hash: the
  // click itself opens its row again
  document.addEventListener('click', e => {
    const a = e.target.closest('a[href^="#"]');
    const el = a && document.getElementById(decodeURIComponent(a.getAttribute('href').slice(1)));
    const row = el && el.querySelector(':scope > details.piece-row');
    if (row) row.open = true;
  });
  wide.addEventListener('change', e => {
    if (!e.matches && paneOpen()) { closePane(false); expand(opener); }
  });
  // a changed ledger is pushed over /events; the poll stays as the fallback,
  // every 3 s while the stream is not open and every 30 s while it is
  const ledgerPage = document.body.dataset.page === 'ledger';
  const threadsPage = document.body.dataset.page === 'threads';
  // a closed ledger's page, and the list of them, are read-only and never change:
  // no stamp is polled, no stream opened, no page fetched again
  const closedPage = document.body.dataset.page === 'closed';
  // a send in flight, or its own stamp not yet taken as the page's: the
  // user's own send is not a change to announce
  let sending = false;
  // what keeps the page from following the ledger, said in place, quietly:
  // a status in the head (the receipt, the index's summary), no focus
  // taken, gone once the page follows again. The stream down for 10 s
  // (below); the page's own fetch failing or not 200; the ledger closed or
  // unknown; the session ended. Neither navigates: the page stays as it was
  // last drawn and tries again on the next stamp or poll
  const liveHost = () => document.querySelector('.receipt, .queue-summary') || document.querySelector('main');
  const LIVE = {
    stream: ['Live updates paused \u2014 reconnecting'],
    paused: ['Live updates paused \u2014 the page could not be read; trying again'],
    closed: ['This ledger is closed or no longer served; this page stays as it was. ', '/', 'All ledgers'],
    signin: ['Signed out: live updates stopped. ', ROOT + '/sign-in', 'Sign in'],
  };
  let streamDown = false, fetchState = '', liveSaid = null;
  const sayLive = () => {
    const kind = fetchState || (streamDown ? 'stream' : '');
    if (!kind) { liveSaid?.remove(); liveSaid = null; return; }
    if (liveSaid?.isConnected && liveSaid.dataset.live === kind) return;
    liveSaid?.remove();
    const [text, href, link] = LIVE[kind];
    liveSaid = document.createElement('span');
    liveSaid.className = 'live-state';
    liveSaid.dataset.live = kind;
    liveSaid.setAttribute('role', 'status');
    liveSaid.append(text);
    if (href) {
      const a = document.createElement('a');
      a.href = href;
      a.textContent = link;
      liveSaid.append(a);
    }
    liveHost().append(' ', liveSaid);
  };
  const fetched = kind => { if (fetchState !== kind) { fetchState = kind; sayLive(); } };
  // a group form as the server drew it, kept while the risk filter rewrites
  // the live one from its shown cards: the form's key, and what a page
  // fetched is compared with, stay the server's
  const groupSrc = new WeakMap();
  const sentGroup = f => groupSrc.get(f) || f;
  // the parts of a page drawn again one at a time when the ledger changes
  // elsewhere, each under a key naming it in the page shown and the page
  // fetched, wherever the page puts it: a card moves from one section to
  // another as itself
  const PARTS = {
    ledger: [['header.ledger-head', () => 'head'], ['nav.question-nav', () => 'nav'],
             ['h2[id] > .count', e => 'count:' + e.parentElement.id], ['section.waiting form.give-all', e => 'give-all:' + sentGroup(e).querySelector('[name=refs]').value],
             ['[data-key]', e => e.dataset.key], ['details.done-fold[id]', e => e.id], ['li[id]', e => e.id]],
    index: [['p.queue-summary', () => 'summary'], ['[data-key]', e => e.dataset.key]],
    links: [['header.links-head', () => 'head'], ['section.links-back', () => 'back'], ['section.links-forward', () => 'forward']],
    // the threads page draws its views from this data, in its own script: a part of its own, so a change swaps the data; the rail and the freshness stamp are the server's alone, each a part of its own, so the columns the script draws stay where they are
    threads: [['script[data-threads-data]', () => 'threads-data'], ['aside.rail', () => 'rail'], ['.thr-stamp', () => 'stamp']],
  }[document.body.dataset.page] || [];
  const PART_SEL = PARTS.map(([sel]) => sel).join(', ');
  const isPart = el => !!PART_SEL && el.matches(PART_SEL);
  const keyOf = el => { const p = PARTS.find(([sel]) => el.matches(sel)); return p ? p[1](el) : ''; };
  // what the script adds between the server's elements, which no page
  // fetched has: left where it is
  const OWN = '.view-status';
  // the rest of the page is made of places and parts of their own: an
  // element holding parts is a place, whose children are laid out as the
  // page fetched lays them out; any other element is a part, drawn whole
  // (the goal, the note, the order form, a section's heading). One with
  // an id is named by it; one without, by its tag and classes after the
  // last named element before it in its place, counted
  const isPlace = el => !isPart(el) && !!PART_SEL && !!el.querySelector(PART_SEL);
  const childrenOf = (box, scope) => {
    const out = [], seen = new Map();
    let named = '^';
    for (const el of box.children) {
      if (el.matches(OWN)) continue;
      let key;
      if (isPart(el)) key = keyOf(el);
      else if (el.id) key = '#' + el.id;
      else {
        const sig = scope + '>' + el.tagName + [...el.classList].filter(c => !c.startsWith('is-')).map(c => '.' + c).join('') + '@' + named;
        const n = seen.get(sig) || 0;
        seen.set(sig, n + 1);
        key = sig + (n ? '~' + n : '');
      }
      if (isPart(el) || el.id) named = key;
      out.push([key, el]);
    }
    return out;
  };
  // key => element, parts and places alike, in the page's order; a part
  // inside another goes with it (a card of a record fold is drawn with
  // the fold)
  const partsOf = (root, scope = 'main', out = new Map()) => {
    for (const [k, el] of childrenOf(root, scope)) {
      out.set(k, el);
      if (isPlace(el)) partsOf(el, k, out);
    }
    return out;
  };
  // the tips are numbered across the page: a part's own markup does not
  // change when a part above it gains or loses one; what the clock alone
  // changes is not a change to the part: a text marked [data-age] (a wait
  // age), and the key of a mockup's path (/m/k/KEY/), issued for an hour
  // from the moment the page is drawn
  const norm = html => html.replace(/tip-\d+/g, 'tip-#').replace(/(data-age(?:="")?>)[^<]*/g, '$1')
    .replace(/ data-wait-order="\d+"/g, '')
    .replace(/\/m\/k\/[^/"]+\//g, '/m/k/#/');
  // those clock texts and keys of `mine` set to those of `fresh`, in place
  // and silently, when both have the same ones; `skip` holds the parts
  // drawn on their own, whose texts are theirs. A loaded frame's or
  // image's src keeps its key: rewriting it would load the picture again
  const within = (root, sel, skip) => [...root.querySelectorAll(sel)]
    .filter(a => !skip.some(p => p !== root && p.contains(a)));
  const KEYED = '[href*="/m/k/"], [data-src*="/m/k/"]';
  const renew = (mine, fresh, skipMine = [], skipFresh = []) => {
    const a = within(mine, '[data-age]', skipMine), b = within(fresh, '[data-age]', skipFresh);
    if (a.length === b.length) a.forEach((x, i) => { if (x.textContent !== b[i].textContent) x.textContent = b[i].textContent; });
    const c = within(mine, KEYED, skipMine), d = within(fresh, KEYED, skipFresh);
    if (c.length !== d.length) return;
    c.forEach((x, i) => {
      for (const at of ['href', 'data-src']) {
        const v = d[i].getAttribute(at);
        if (v !== null && x.getAttribute(at) !== v) x.setAttribute(at, v);
      }
    });
  };
  // a place's own markup, its children aside: its attributes but those the
  // script or the user set (a fold's open state, a hidden card), and its
  // own text
  const VOLATILE = ['open', 'hidden', 'style', 'tabindex', 'data-wait-order'];
  const attrsOf = el => [...el.attributes].filter(a => !VOLATILE.includes(a.name)).map(a => [a.name, a.value]);
  const shellOf = el => JSON.stringify([el.tagName, attrsOf(el),
    [...el.childNodes].filter(n => n.nodeType === 3).map(n => n.nodeValue)]);
  const snapshot = main => {
    const parts = new Map(), shells = new Map();
    for (const [k, el] of partsOf(main)) {
      if (isPlace(el)) shells.set(k, shellOf(el)); else parts.set(k, norm(el.outerHTML));
    }
    return {parts, shells};
  };
  // what the server last sent for each part and place, never the live
  // page, which wire() and the user change
  let last = sentMain ? snapshot(sentMain) : null;
  // a part the user holds: a form differing from what the server sent, its
  // picture open, a tray item for it, or a send on it in flight or not
  // confirmed, whose note would go; focus alone does not hold it, it
  // follows the part drawn anew (refocus)
  const holds = el => !!el.querySelector('.send-unconfirmed, form[aria-busy="true"], form [aria-busy="true"]')
    || [...el.querySelectorAll('form textarea, form input[type="text"]')].some(t => t.value !== t.defaultValue)
    || [...el.querySelectorAll('form input[type="radio"], form input[type="checkbox"]')].some(r => r.checked !== r.defaultChecked)
    || (!!opener && el.contains(opener) && (paneOpen() || !!(dlg && dlg.open)))
    || tray.some(i => i.card === el.id || !!el.querySelector('[id="' + CSS.escape(i.card) + '"]'));
  const foldsOf = root => [...(root.matches('details[id]') ? [root] : []), ...root.querySelectorAll('details[id]')];
  // a part drawn anew in place of `old`: the folds the user opened or
  // closed stay so, a collapsed receipt stays collapsed, and what the
  // script added to the head moves into the new one
  // the batch switch, once the page has drawn it (below): what puts it
  // into a head drawn anew
  let placeSwitch = () => {};
  // what focus is on inside a part, before the part is drawn anew: its
  // id, its name and value for an input, its place among the part's
  // focusable elements
  const FOCUSABLE = 'a[href], button, input:not([type="hidden"]), select, textarea, summary, iframe, [tabindex]';
  const focusOf = old => {
    const at = document.activeElement;
    if (!at || at === document.body || !old.contains(at)) return null;
    return {self: at === old, id: at.id, name: at.matches('input') ? at.name : '', value: at.value,
            index: [...old.querySelectorAll(FOCUSABLE)].indexOf(at)};
  };
  // focus back on the counterpart in the part drawn anew, else on the
  // part itself; the window does not scroll for it
  const refocus = (mine, was) => {
    if (!was) return;
    const list = [...mine.querySelectorAll(FOCUSABLE)];
    let to = was.self ? mine : null;
    if (!to && was.id) to = mine.id === was.id ? mine : mine.querySelector('[id="' + CSS.escape(was.id) + '"]');
    if (!to && was.name) to = [...mine.querySelectorAll('input')].find(i => i.name === was.name && i.value === was.value) || null;
    if (!to && was.index >= 0 && was.index < list.length) to = list[was.index];
    if (!to) { to = mine; mine.tabIndex = -1; }
    to.focus({preventScroll: true});
  };
  const swapPart = (old, fresh) => {
    const mine = document.importNode(fresh, true);
    foldsIn(mine);
    const open = new Map(foldsOf(old).map(d => [d.id, d.open]));
    for (const d of foldsOf(mine)) if (open.has(d.id)) d.open = open.get(d.id);
    if (old.classList.contains('is-collapsed') && mine.querySelector('.sent, .sent-line')) mine.classList.add('is-collapsed');
    if (old.matches('.ledger-head')) placeSwitch(mine);
    const ls = old.querySelector('.live-state');
    if (ls) (mine.matches('.receipt, .queue-summary') ? mine : mine.querySelector('.receipt') || mine).append(' ', ls);
    old.replaceWith(mine);
    wire(mine);
    clearOnSend(mine);
    return mine;
  };
  // parts held while the page changed: key => the part as the server now
  // has it (null when it is gone), and the line that says so
  const pending = new Map(), flags = new Map();
  // the sections of a part the reader sees a label on, by that label:
  // [selector, label, or how to read it off the section]
  const label = t => { t = t.trim().replace(/\s+/g, ' '); return t.charAt(0).toLowerCase() + t.slice(1); };
  const SECTIONS = [
    [':scope > .text, .card-head > .text, .piece-row > summary > .text', 'title'],
    ['.tag.status', 'status'],
    ['.facet', s => label(s.querySelector('dt')?.textContent || '')],
    ['dl.case > dt', s => label(s.textContent)],
    ['.raid-part.risk', 'risk'],
    ['details.covers, details.refs', s => label(s.querySelector('summary')?.textContent || '')],
    ['fieldset', 'choices'],
    ['figure.mockup, .mock-strip, .picture-ask', 'picture'],
    ['.word-evidence', 'evidence'],
  ];
  // a dl's term goes with the descriptions after it
  const sectionHtml = s => {
    if (!s.matches('dt')) return norm(s.outerHTML);
    let html = s.outerHTML;
    for (let d = s.nextElementSibling; d && d.matches('dd'); d = d.nextElementSibling) html += d.outerHTML;
    return norm(html);
  };
  const sectionsOf = part => {
    const out = new Map(), els = [];
    for (const [sel, name] of SECTIONS) {
      for (const s of part.querySelectorAll(sel)) {
        const n = typeof name === 'string' ? name : name(s);
        if (!n) continue;
        out.set(n, (out.get(n) || '') + sectionHtml(s));
        els.push(s);
        if (s.matches('dt')) for (let d = s.nextElementSibling; d && d.matches('dd'); d = d.nextElementSibling) els.push(d);
      }
    }
    return [out, els];
  };
  const parse = html => { const t = document.createElement('template'); t.innerHTML = html; return t.content.firstElementChild; };
  // what the line says: the labelled sections that differ between the part
  // as the server sent it and as it has it now, three at most; 'and more'
  // for a fourth, or for a change outside every labelled section
  const changeText = (key, fresh) => {
    if (!fresh) return 'Removed since you started';
    const was = last.parts.has(key) ? parse(last.parts.get(key)) : null;
    if (!was) return 'Changed since you started';
    const now = parse(norm(fresh.outerHTML));
    // the card's rating for the risk filter changes with its risk section, which says so
    for (const el of [was, now]) el.removeAttribute('data-risk');
    const [a, aEls] = sectionsOf(was), [b, bEls] = sectionsOf(now);
    const names = [...new Set([...a.keys(), ...b.keys()])].filter(n => a.get(n) !== b.get(n));
    for (const s of [...aEls, ...bEls]) s.remove();
    const rest = was.outerHTML !== now.outerHTML;
    if (!names.length) return 'Changed since you started';
    const more = names.length > 3 || rest;
    return 'Changed since you started: ' + names.slice(0, 3).join(', ') + (more ? ' and more' : '');
  };
  const flag = (key, el, fresh) => {
    pending.set(key, fresh);
    const said = flags.get(key);
    if (said?.isConnected) { said.querySelector('span').textContent = changeText(key, fresh); return; }
    const line = document.createElement(el.matches('tr') ? 'div' : 'p');
    line.className = 'changed-line';
    line.setAttribute('role', 'status');
    const what = document.createElement('span');
    what.textContent = changeText(key, fresh);
    const b = button('a-take', 'Update');
    b.addEventListener('click', () => take(key));
    line.append(what, ' ', b);
    const head = el.querySelector(':scope > .card-head, :scope > summary');
    if (head) head.after(line);
    else (el.matches('tr') ? el.cells[0] : el).prepend(line);
    flags.set(key, line);
  };
  const unflag = key => { flags.get(key)?.remove(); flags.delete(key); pending.delete(key); };
  // the forms of a part by item (formsIn), and those of no item (the note
  // to the session) by their place among them
  const draftsIn = root => [...formsIn(root),
    ...[...root.querySelectorAll('form.say')].filter(f => !f.elements.ref?.value && !f.closest('.drop-fold')).map((f, i) => [f, '#' + i])];
  // Update on a held part: it is drawn as the server now has it, and what
  // was typed or chosen in it comes back where its field still is
  const take = key => {
    const old = partsOf(document.querySelector('main')).get(key);
    const fresh = pending.get(key);
    unflag(key);
    if (!old) return;
    const drafts = draftsIn(old).map(([f, ref]) => [ref, draftOf(f)]).filter(([, d]) => d);
    settle(() => {
      if (!fresh) { old.remove(); last.parts.delete(key); dropKept(); return; }
      const mine = swapPart(old, fresh);
      const byRef = new Map(draftsIn(mine).map(([f, ref]) => [ref, f]));
      for (const [ref, d] of drafts) if (byRef.has(ref)) putBack(byRef.get(ref), d, 'update');
      last.parts.set(key, norm(fresh.outerHTML));
      markTray();
      drawBar();
      mine.tabIndex = -1;
      mine.focus({preventScroll: true});
    });
  };
  // places kept only for a held part the page fetched no longer has in
  // them: each goes once nothing held is left in it
  const kept = new Set();
  const dropKept = () => {
    for (const box of kept) if (!box.querySelector('.changed-line')) { box.remove(); kept.delete(box); }
  };
  // what is left of a place the page fetched no longer has: its held
  // parts, and the places holding them
  const emptyOut = (box, ctx) => {
    for (const n of [...box.childNodes]) {
      if (n.nodeType === 1 && (ctx.pinned.has(n) || n.matches(OWN))) continue;
      if (n.nodeType === 1 && isPlace(n) && n.querySelector('.changed-line')) { emptyOut(n, ctx); continue; }
      n.remove();
    }
  };
  // the live element for the fetched element NODE under KEY: a place is
  // laid out anew (draw), a part kept, drawn anew or made; null for a held
  // part, which stays where it is
  const drawChild = (key, node, ctx) => {
    let mine = ctx.now.get(key);
    if (mine && mine.tagName !== node.tagName) mine = null;
    if (isPlace(node) || (mine && isPlace(mine))) {
      if (!mine) {
        mine = document.importNode(node, false);
        foldsIn(mine);
        ctx.now.set(key, mine);
      }
      draw(mine, node, key, ctx);
      return mine;
    }
    if (mine && ctx.pinned.has(mine)) return null;
    const html = ctx.parts.get(key);
    if (mine && last.parts.get(key) !== html) {
      unflag(key);
      const was = focusOf(mine);
      mine = swapPart(mine, node);
      ctx.focus.push([mine, was]);
    } else if (mine) {
      if (pending.has(key)) unflag(key);
      renew(mine, node);
    } else {
      mine = document.importNode(node, true);
      foldsIn(mine);
      ctx.added.push(mine);
    }
    last.parts.set(key, html);
    return mine;
  };
  // the place BOX laid out as the fetched FRESH: its own attributes and
  // text, then its children in the fetched order, each moved only when out
  // of it; what the script added and the held parts stay where they are
  const draw = (box, fresh, scope, ctx) => {
    const shell = shellOf(fresh);
    if (last.shells.get(scope) !== shell) {
      const want = attrsOf(fresh);
      for (const [n, v] of want) if (box.getAttribute(n) !== v) box.setAttribute(n, v);
      for (const [n] of attrsOf(box)) if (!fresh.hasAttribute(n)) box.removeAttribute(n);
      last.shells.set(scope, shell);
    }
    const mineText = [...box.childNodes].filter(n => n.nodeType === 3);
    const freshText = [...fresh.childNodes].filter(n => n.nodeType === 3);
    const sameText = mineText.length === freshText.length && mineText.every((n, i) => n.nodeValue === freshText[i].nodeValue);
    const keys = new Map(childrenOf(fresh, scope).map(([k, el]) => [el, k]));
    const want = [];
    let t = 0;
    for (const node of fresh.childNodes) {
      if (node.nodeType === 3) { want.push(sameText ? mineText[t] : document.createTextNode(node.nodeValue)); t++; continue; }
      if (!keys.has(node)) continue;
      const el = drawChild(keys.get(node), node, ctx);
      if (el) want.push(el);
    }
    const keep = new Set(want);
    for (const n of [...box.childNodes]) {
      if (keep.has(n) || (n.nodeType === 1 && (n.matches(OWN) || ctx.pinned.has(n)))) continue;
      if (n.nodeType === 1 && isPlace(n) && n.querySelector('.changed-line')) { emptyOut(n, ctx); kept.add(n); continue; }
      n.remove();
    }
    let at = box.firstChild;
    for (const n of want) {
      while (at && at !== n && !keep.has(at)) at = at.nextSibling;
      if (at === n) { at = at.nextSibling; continue; }
      box.insertBefore(n, at);
    }
  };
  // the fetched page drawn into this one: each part the server now draws
  // differently drawn anew where the page fetched puts it, each place laid
  // out as it lays it out; a part the user holds stays as it is, with a
  // line saying it changed or went
  const apply = doc => {
    const mainNew = doc.querySelector('main'), main = document.querySelector('main');
    const fresh = snapshot(mainNew), freshEls = partsOf(mainNew), now = partsOf(main);
    const pinned = new Set();
    for (const [k, el] of now) {
      if (isPlace(el)) continue;
      const html = fresh.parts.get(k);
      if (html === undefined) {
        if (freshEls.has(k)) continue;
        if (holds(el)) { flag(k, el, null); pinned.add(el); } else { unflag(k); last.parts.delete(k); }
      } else if (html !== last.parts.get(k) && holds(el)) { flag(k, el, freshEls.get(k)); pinned.add(el); }
    }
    for (const k of [...last.shells.keys()]) if (!fresh.shells.has(k)) last.shells.delete(k);
    const ctx = {now, parts: fresh.parts, pinned, added: [], focus: []};
    draw(main, mainNew, 'main', ctx);
    for (const el of ctx.added) { wire(el); clearOnSend(el); }
    // focus back once every part is in its place: a move drops it
    for (const [el, was] of ctx.focus) refocus(el, was);
    dropKept();
    document.title = doc.title;
    if (ledgerPage) { markTray(); drawBar(); syncView(doc); }
  };
  // the elements at the top of the window, so that the page does not move
  // under the reader when a part above them is drawn anew: the first few
  // in view, the first of them still on the page after the change being
  // the one kept in place; the side list stays put by itself (sticky)
  const anchor = () => {
    const out = [];
    for (const el of document.querySelectorAll('main h2, main [id], main [data-key]')) {
      if (el.closest('details.sections')) continue;
      const r = el.getBoundingClientRect();
      if (r.bottom > 0 && r.height > 0) out.push([el, r.top]);
      if (out.length === 8) break;
    }
    return out;
  };
  const keepPlace = seen => {
    const a = seen.find(([el]) => el.isConnected);
    const top = a && a[0].getBoundingClientRect().top;
    if (a && top !== a[1]) scrollBy(0, top - a[1]);
  };
  let swapping = false, again = false;
  // the page as the server has it now, or why it could not be read: the
  // session ended (signin), the ledger closed or unknown (closed), any
  // other failure or page of another kind (paused)
  const fetchPage = async () => {
    let r;
    try {
      r = await fetch(location.pathname, {cache: 'no-store', credentials: 'same-origin'});
    } catch (e) { return {fail: 'paused'}; }
    if (r.status === 401 || new URL(r.url).pathname === ROOT + '/sign-in') return {fail: 'signin'};
    if (r.status === 404 && lid) return {fail: 'closed'};
    if (r.status !== 200) return {fail: 'paused'};
    try {
      const doc = new DOMParser().parseFromString(await r.text(), 'text/html');
      if (doc.querySelector('form[data-page="sign-in"]')) return {fail: 'signin'};
      const same = doc.body.dataset.page === document.body.dataset.page && doc.querySelector('main') && doc.body.dataset.stamp;
      return same ? {doc} : {fail: 'paused'};
    } catch (e) { return {fail: 'paused'}; }
  };
  // a change made elsewhere: the page is fetched again and only the parts
  // the server now draws differently are drawn anew; a page that could not
  // be read says why in place, and is tried again on the next change
  const outside = async () => {
    if (swapping) { again = true; return; }
    swapping = true;
    const {doc, fail} = await fetchPage();
    // the user's own send draws the page from its own answer
    if (sending) { swapping = false; return; }
    fetched(fail || '');
    const stamp = doc && doc.body.dataset.stamp;
    if (doc && stamp !== here) {
      const active = document.activeElement;
      await settle(() => {
        const seen = anchor();
        apply(doc);
        keepPlace(seen);
        if (active && active.isConnected && document.activeElement !== active) active.focus({preventScroll: true});
      });
      here = stamp;
      document.body.dataset.stamp = stamp;
      known = waitingSig(doc);
    }
    swapping = false;
    if (again) { again = false; outside(); }
  };
  // the keys of a mockup's files (/m/k/KEY/) lapse: a page left quiet
  // fetches itself, as the live update does, shortly before the earliest
  // lapses (5 minutes, at most half of the lifetime the page was drawn
  // with) and takes the fresh keys into its links; a frame or image
  // already loaded keeps its own src
  const keyExpiry = el => {
    const m = /\/m\/k\/([^/.]+)\./.exec(el.getAttribute('href') || el.getAttribute('data-src') || '');
    try { return m ? +atob(m[1].replace(/-/g, '+').replace(/_/g, '/')).split('.')[1] * 1000 : Infinity; } catch (e) { return Infinity; }
  };
  const earliestKey = () => Math.min(Infinity, ...[...document.querySelectorAll(KEYED)].map(keyExpiry));
  const keyLead = Math.min(300000, (earliestKey() - Date.now()) / 2);
  let renewing = false;
  const keepKeys = async () => {
    if (renewing || swapping || sending || earliestKey() - Date.now() > keyLead) return;
    renewing = true;
    const {doc} = await fetchPage();
    const mine = document.querySelector('main'), fresh = doc && doc.querySelector('main');
    if (mine && fresh && !sending) renew(mine, fresh);
    renewing = false;
  };
  if (!closedPage) setInterval(keepKeys, 5000);
  const changed = stamp => {
    if (sending || stamp.trim() === here) return;
    if (last) outside();
  };
  // after the user's own send, the parts it drew again are as the server
  // sent them; the rest is drawn from the same page when somebody else
  // changed it too (drawRest), or on the next change
  // every group form is a part of its own, keyed by the pieces it names: the
  // ones the page fetched replace those last shown
  const rebaseGroups = parts => {
    for (const k of [...last.parts.keys()]) if (k.startsWith('give-all:')) last.parts.delete(k);
    for (const [k, html] of parts) if (k.startsWith('give-all:')) last.parts.set(k, html);
  };
  const rebase = (doc, keys) => {
    const mainNew = last && doc.querySelector('main');
    if (!mainNew) return;
    const {parts} = snapshot(mainNew);
    for (const k of keys) {
      if (k === 'give-all') rebaseGroups(parts);
      else if (parts.has(k)) last.parts.set(k, parts.get(k)); else last.parts.delete(k);
    }
  };
  // the page a send came back with, drawn in place for what the send did
  // not draw itself: a change made elsewhere meanwhile, or the card the
  // answer moved or removed; a page of another kind is fetched again
  const drawRest = async doc => {
    const stamp = doc.body.dataset.stamp;
    if (doc.body.dataset.page !== document.body.dataset.page || !doc.querySelector('main') || !stamp) {
      sending = false;
      outside();
      return;
    }
    await settle(() => { const seen = anchor(); apply(doc); keepPlace(seen); });
    here = stamp;
    document.body.dataset.stamp = stamp;
    known = waitingSig(doc);
  };
  // an answer or a word is sent with fetch: the answered card is swapped for
  // its receipt, collapsed to one line, and the page moves on to the next card
  // waiting, which is focused and pulses once. Anything else, a refusal, a
  // failed fetch or a card that did not become a receipt, goes the plain way
  // the form would have gone
  const reduced = () => matchMedia('(prefers-reduced-motion: reduce)').matches;
  // the regions that say what waits on the user, drawn again from the page a
  // send came back with, so the page agrees with itself
  const regions = ['.ledger-head p.next', '.ledger-head nav.tiles', '.ledger-details .status',
                   'section.waiting > h2 .count', 'nav.question-nav'];
  const giveAll = 'section.waiting form.give-all';
  // the parts (PARTS) those regions are whole of: the head is drawn again
  // only in part, so it is not among them
  const inboxKeys = ['count:inbox', 'inbox', 'inbox-empty', lid + '-filed'];
  const redrawn = ['nav', 'count:waiting', 'give-all', ...inboxKeys];
  // the waiting cards as the server last showed them: id, title and question
  const waitingSig = root => new Map([...root.querySelectorAll('section.waiting > ul.entries:not(.answered) > li[id]')]
    .map(li => [li.id, [li.querySelector('.card-head .text')?.textContent, li.querySelector(':scope > .detail')?.textContent].join('|')]));
  let known = waitingSig(document);
  // Your messages as the fetched page has it: its count, and the list, the
  // line saying nothing was sent, the fold of the filed, each put where
  // the fetched page has it, after the heading; the user's own send
  // is one more entry there
  const inboxParts = ['[data-key="inbox"]', '[data-key="inbox-empty"]', 'details.done-fold[id="' + lid + '-filed"]'];
  const redrawInbox = doc => {
    const head = document.getElementById('inbox'), fresh = doc.getElementById('inbox');
    if (!head || !fresh) return;
    head.querySelector('.count').textContent = fresh.querySelector('.count').textContent;
    let at = head;
    for (const sel of inboxParts) {
      const a = document.querySelector('main ' + sel), b = doc.querySelector('main ' + sel);
      if (a && !b) { a.remove(); continue; }
      let el = a;
      if (a && b && norm(a.outerHTML) !== norm(b.outerHTML)) el = swapPart(a, b);
      else if (!a && b) { el = document.importNode(b, true); foldsIn(el); at.after(el); wire(el); }
      if (el) at = el;
    }
  };
  const redraw = doc => {
    redrawInbox(doc);
    for (const sel of regions) {
      const a = document.querySelector(sel), b = doc.querySelector(sel);
      if (!a || !b) continue;
      if (sel.endsWith('.count')) a.textContent = b.textContent;
      else { const c = document.importNode(b, true); a.replaceWith(c); wire(c); }
    }
    // the one-click forms for sets of pieces come and go with what still
    // waits: a word sent on one card leaves a form naming pieces already
    // given. A form the server draws as shown stays as it is.
    const bars = [...document.querySelectorAll(giveAll)], fresh = [...doc.querySelectorAll(giveAll)];
    // compared as the parts are, tooltip numbers aside: a form above
    // gaining or losing a chip renumbers the tips of those below
    const shown = new Map(bars.map(f => [norm(sentGroup(f).outerHTML), f]));
    const kept = fresh.map(f => shown.get(norm(f.outerHTML)));
    for (const f of bars) if (!kept.includes(f)) f.remove();
    let at = document.querySelector('section.waiting > h2');
    fresh.forEach((f, i) => {
      const el = kept[i] || document.importNode(f, true);
      if (at && at.nextElementSibling !== el) at.after(el);
      at = el;
    });
    // the head's count of sent entries nothing wakes a session for grows
    // with each send, and comes or goes with the first and the last
    const unread = document.querySelector('.ledger-head > .waker-unread'), now = doc.querySelector('.ledger-head > .waker-unread');
    const actions = document.querySelector('.ledger-head > .ledger-actions');
    if (unread && !now) unread.remove();
    else if (unread && now) unread.replaceWith(document.importNode(now, true));
    else if (now && actions) actions.after(document.importNode(now, true));
  };
  // anything but the cards acted on gone from what waits, or changed, is
  // somebody else's change
  const outsideOf = (doc, mine) => {
    const now = waitingSig(doc);
    return [now, [...known].some(([id, sig]) => !mine.includes(id) && now.get(id) !== sig)
      || [...now.keys()].some(id => !known.has(id))];
  };
  const settle = fn => {
    if (reduced() || !document.startViewTransition) { fn(); return Promise.resolve(); }
    return document.startViewTransition(fn).finished.catch(() => {});
  };
  document.addEventListener('submit', async e => {
    const f = e.target;
    if (!f.matches || !f.matches('form.say') || f.dataset.plain) return;
    if (batch && /\/say$/.test(new URL(f.action).pathname)) {
      const kind = trayKind(f, e.submitter);
      if (kind) { e.preventDefault(); toTray(f, e.submitter, kind); return; }
    }
    // Send comment only, or the submit button reading Send comments (nothing
    // picked): the comments go as a comment on the question
    const comment = !!(e.submitter && (e.submitter.classList.contains('a-comment-only') || e.submitter.dataset.asComment));
    const card = f.closest('li.is-card[id]');
    if (!card || !/^[qp]-/.test(card.id) || !/\/say$/.test(new URL(f.action).pathname)) return;
    e.preventDefault();
    if (sending || f.dataset.unconfirmed) return;
    sending = true;
    // while the send is out the card's submit buttons are held: the one
    // pressed says Sending, the others wait; the drafts stay editable
    const held = [];
    // a disabled button drops the focus, which keeps the card's own form
    // as the user's while a change elsewhere is drawn (holds()): it goes
    // back to the pressed button with the rest
    const focused = document.activeElement === e.submitter;
    const hold = () => {
      for (const b of card.querySelectorAll('form.say button[type="submit"]:not(:disabled)')) {
        const text = b === e.submitter
          ? [...b.childNodes].filter(n => n.nodeType === 3 && n.nodeValue.trim()).pop() : null;
        held.push({b, text, was: text && text.nodeValue});
        if (text) {
          text.nodeValue = 'Sending…';
          b.setAttribute('aria-busy', 'true');
        }
        b.disabled = true;
      }
    };
    const release = () => {
      for (const {b, text, was} of held.splice(0)) {
        if (text) text.nodeValue = was;
        b.removeAttribute('aria-busy');
        b.disabled = false;
      }
      // a choice form works its buttons out again from what it holds
      f.dispatchEvent(new Event('input', {bubbles: true}));
      if (focused && e.submitter.isConnected && document.activeElement !== e.submitter) e.submitter.focus({preventScroll: true});
    };
    const plain = () => {
      sending = false;
      release();
      f.dataset.plain = '1';
      // the comment-only button posts as a comment for the server's own page
      const mark = comment && document.createElement('input');
      if (mark) { mark.type = 'hidden'; mark.name = 'comment'; mark.value = '1'; f.append(mark); }
      f.requestSubmit(e.submitter);
      if (mark) mark.remove();
    };
    // a send that got no answer may have landed: the form is not posted
    // again by itself, the card says so and offers a Check against the
    // page, which turns into Retry once the send is seen not to be there
    const sentText = c => [...c.querySelectorAll('.sent, .sent-line, .asked-line')].map(x => x.textContent).join('|');
    const partIn = c => {
      const which = f.closest('.ask-about') ? '.ask-about' : f.closest('.picture-ask') ? '.picture-ask' : '';
      return which ? c?.querySelector(which) : c;
    };
    const unconfirmed = () => {
      sending = false;
      release();
      f.dataset.unconfirmed = '1';
      const note = document.createElement('p');
      note.className = 'send-unconfirmed';
      note.dataset.key = 'unconfirmed-' + card.id;
      note.setAttribute('role', 'alert');
      const says = document.createElement('span');
      says.textContent = 'Delivery unconfirmed: the viewer did not answer, so the send may or may not have landed. Your draft is kept.';
      const act = document.createElement('button');
      act.type = 'button';
      act.className = 'a-check';
      act.textContent = 'Check';
      note.append(says, ' ', act);
      f.querySelector('.send-unconfirmed')?.remove();
      f.append(note);
      let retry = false;
      act.addEventListener('click', async () => {
        if (retry) { delete f.dataset.unconfirmed; note.remove(); f.requestSubmit(e.submitter); return; }
        act.disabled = true;
        says.textContent = 'Checking…';
        let page = null;
        try {
          const g = await fetch(location.pathname + location.search, {credentials: 'same-origin', cache: 'no-store'});
          if (g.ok) page = new DOMParser().parseFromString(await g.text(), 'text/html');
        } catch (err) { page = null; }
        act.disabled = false;
        const fresh = page && partIn(page.getElementById(card.id));
        if (!fresh) { says.textContent = 'Delivery unconfirmed: the page could not be read to check. Your draft is kept.'; return; }
        if (sentText(fresh) !== sentText(partIn(card))) {
          delete f.dataset.unconfirmed;
          note.remove();
          sending = true;
          await land(page);
          return;
        }
        retry = true;
        act.textContent = 'Retry';
        says.textContent = 'Not delivered: nothing of it is on the page. Your draft is kept.';
      });
    };
    let doc = null, r = null;
    try {
      const body = new URLSearchParams(new FormData(f, e.submitter));
      if (comment) body.set('comment', '1');
      hold();
      r = await fetch(f.action, {
        method: 'POST',
        credentials: 'same-origin',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body,
      });
      if (r.ok && r.redirected) doc = new DOMParser().parseFromString(await r.text(), 'text/html');
    } catch (err) { doc = null; }
    const land = async doc => {
      // the send landed: what was typed in its form is sent, no longer a
      // draft to keep across a reload or the redraw that follows
      for (const [g, ref] of formsIn(card)) {
        if (g === f) try { sessionStorage.removeItem('draft:' + lid + ':' + ref); } catch (err) {}
      }
      // a comment empties the overall comment and the option comments with
      // it, which went along: the pick stays, and the draft of what remains
      // is kept again
      if (comment) {
        for (const box of f.querySelectorAll('textarea[name="text"], textarea[name^="note:"]')) {
          box.value = '';
          box.defaultValue = '';
        }
        f.dispatchEvent(new Event('input', {bubbles: true}));
        keepDrafts();
      } else f.reset();
      // the answer moved the card or no longer has it: the page is drawn
      // in place as the answer has it, and the card, wherever it now is,
      // comes into view with the focus
      const elsewhere = async () => {
        await drawRest(doc);
        sending = false;
        const moved = document.getElementById(card.id);
        if (!moved) return;
        moved.tabIndex = -1;
        moved.focus({preventScroll: true});
        moved.scrollIntoView({block: 'start'});
        history.replaceState(null, '', '#' + card.id);
      };
      // a question asked about a card, or a picture asked of it, leaves it
      // answerable: only that part is drawn again, so an answer being
      // written on the card stays
      const ask = comment ? card.querySelector('.ask-about') : f.closest('.ask-about, .picture-ask');
      if (ask) {
        const which = ask.matches('.ask-about') ? '.ask-about' : '.picture-ask';
        const part = doc.getElementById(card.id)?.querySelector(which);
        release();
        if (!part) { await elsewhere(); return; }
        sending = false;
        const now = waitingSig(doc);
        const outside = [...known].some(([id, sig]) => now.get(id) !== sig)
          || [...now.keys()].some(id => !known.has(id));
        const mine = document.importNode(part, true);
        ask.replaceWith(mine);
        wire(mine);
        // a picture asked folds nothing back: its line takes the focus
        const into = mine.querySelector('summary') || mine;
        if (into === mine) mine.tabIndex = -1;
        into.focus();
        known = now;
        redrawInbox(doc);
        rebase(doc, inboxKeys);
        if (outside) await drawRest(doc); else here = doc.body.dataset.stamp || here;
        return;
      }
      const fresh = doc.getElementById(card.id);
      if (!fresh || !fresh.querySelector('.sent, .sent-line')) { release(); await elsewhere(); return; }
      const mine = document.importNode(fresh, true);
      mine.classList.add('is-collapsed');
      const link = mine.querySelector('a.next-waiting[href^="#"]');
      keepView(card, mine);
      const next = nextCard(card, link);
      // the cards near the answered one are named, so they slide into the room the collapse
      // leaves; naming every card of a long page would delay the scroll by seconds
      const reach = innerHeight * 2, top = card.getBoundingClientRect().top;
      for (const c of document.querySelectorAll('.entries > li[id]')) {
        const r = c.getBoundingClientRect();
        if (r.bottom > top - reach && r.top < top + reach) c.style.viewTransitionName = 'card-' + c.id;
      }
      mine.style.viewTransitionName = 'card-' + card.id;
      // anything but the answered card gone from what waits is somebody else's change
      const now = waitingSig(doc);
      const outside = [...known].some(([id, sig]) => id !== card.id && now.get(id) !== sig)
        || [...now.keys()].some(id => !known.has(id));
      await settle(() => {
        card.replaceWith(mine);
        wire(mine);
        markTray();
        redraw(doc);
        syncView(doc);
      });
      for (const c of document.querySelectorAll('.entries > li[id]')) c.style.viewTransitionName = '';
      known = now;
      rebase(doc, [card.id, ...redrawn]);
      if (outside) await drawRest(doc); else here = doc.body.dataset.stamp || here;
      sending = false;
      // nothing left waiting on the user: the receipt's line says so, read
      // out politely, and takes the focus
      if (!next) {
        const none = mine.querySelector('.next-waiting.is-none');
        if (none) none.focus();
        else { mine.tabIndex = -1; mine.focus({preventScroll: true}); }
        return;
      }
      next.tabIndex = -1;
      next.focus({preventScroll: true});
      next.scrollIntoView({behavior: reduced() ? 'auto' : 'smooth', block: 'start'});
      history.replaceState(null, '', '#' + next.id);
      if (reduced()) return;
      next.classList.add('is-pulse');
      next.addEventListener('animationend', () => next.classList.remove('is-pulse'), {once: true});
    };
    // Answer and start: once the answer is accepted, the start of the
    // piece building the question goes as a post of its own, after it;
    // an answer refused sends nothing more. A start that fails leaves the
    // answer sent, and the card says why and offers the start again.
    const starts = doc && !comment && e.submitter && e.submitter.dataset.start;
    let unstarted = null;
    if (starts) {
      try {
        const s = await fetch(f.action, {
          method: 'POST',
          credentials: 'same-origin',
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: new URLSearchParams({token: f.elements.token.value, ref: starts, word: 'start'}),
        });
        if (s.ok && s.redirected) { doc = new DOMParser().parseFromString(await s.text(), 'text/html'); r = s; }
        else {
          const said = new DOMParser().parseFromString(await s.text(), 'text/html');
          unstarted = said.querySelector('h1 + p')?.textContent.trim() || 'refused (' + s.status + ')';
        }
      } catch (err) { unstarted = 'the viewer did not answer'; }
    }
    if (!doc) return r && r.status >= 400 && r.status < 500 ? plain() : unconfirmed();
    await land(doc);
    if (unstarted) startAgain(card.id, starts, unstarted, f.action, f.elements.token.value);
  });
  // a group form's send, the card forms' way: its buttons held while the
  // send is out (the pressed one says Sending), then the page drawn from
  // the answer, the pieces it covers showing as sent. A send not taken
  // says why by the form, with Retry, and the page stays; without script
  // the form posts as it is and the server's answer is the page.
  const groupRefused = (f, why, send) => {
    f.querySelector('.give-all-refused')?.remove();
    const note = document.createElement('p');
    note.className = 'give-all-refused';
    note.setAttribute('role', 'alert');
    const says = document.createElement('span');
    says.textContent = why;
    const act = document.createElement('button');
    act.type = 'button';
    act.className = 'a-retry';
    act.textContent = 'Retry';
    act.addEventListener('click', () => { note.remove(); f.requestSubmit(send); });
    note.append(says, ' ', act);
    f.querySelector('.give-all-fold').after(note);
    act.focus({preventScroll: true});
  };
  document.addEventListener('submit', async e => {
    const f = e.target;
    if (!f.matches?.('form.give-all') || !e.submitter?.matches('.a-send')) return;
    e.preventDefault();
    if (sending) return;
    sending = true;
    f.querySelector('.give-all-refused')?.remove();
    const send = e.submitter, focused = document.activeElement === send;
    const body = new URLSearchParams(new FormData(f, send));
    const text = [...send.childNodes].filter(n => n.nodeType === 3 && n.nodeValue.trim()).pop();
    const was = text.nodeValue, buttons = [...f.querySelectorAll('button:not(:disabled)')];
    for (const b of buttons) b.disabled = true;
    text.nodeValue = 'Sending…';
    send.setAttribute('aria-busy', 'true');
    const release = () => {
      text.nodeValue = was;
      send.removeAttribute('aria-busy');
      for (const b of buttons) b.disabled = false;
      if (focused && f.isConnected) send.focus({preventScroll: true});
    };
    let doc = null, why = 'The viewer did not answer, so the send may or may not have landed; a piece already given a word is refused, so Retry sends nothing twice.';
    try {
      const r = await fetch(f.action, {
        method: 'POST',
        credentials: 'same-origin',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body,
      });
      const page = new DOMParser().parseFromString(await r.text(), 'text/html');
      if (r.ok && r.redirected && page.querySelector('main') && page.body.dataset.stamp) doc = page;
      else if (r.status >= 400 && r.status < 500) why = page.querySelector('h1 + p')?.textContent.trim() || 'Refused (' + r.status + ').';
      else why = 'The viewer answered with an error (' + r.status + '), so the send may or may not have landed.';
    } catch (err) { /* why stays: no answer */ }
    release();
    if (!doc) {
      sending = false;
      groupRefused(f, why + ' Your page is kept.', send);
      return;
    }
    await drawRest(doc);
    sending = false;
    if (focused && !f.isConnected) {
      const bar = document.querySelector(giveAll + ' summary');
      const at = bar || document.querySelector('section.waiting > h2');
      if (at) { if (!bar) at.tabIndex = -1; at.focus({preventScroll: true}); }
    }
  });
  // the start of a piece not sent after its question's answer: a polite
  // line saying why, and a Start button posting the start alone, as the
  // piece's own Start does, through the card's send above
  const startAgain = (cardId, id, why, action, token) => {
    const at = document.getElementById(cardId);
    if (!at) return;
    const box = document.createElement('div');
    box.className = 'start-unsent';
    box.style.gridColumn = '1 / -1';
    const line = document.createElement('p');
    line.setAttribute('role', 'status');
    line.textContent = 'Answered; the start of ' + id + ' was not sent: ' + why;
    const form = document.createElement('form');
    form.className = 'say';
    form.method = 'post';
    form.action = action;
    for (const [name, value] of [['token', token], ['ref', id]]) {
      const input = document.createElement('input');
      input.type = 'hidden';
      input.name = name;
      input.value = value;
      form.append(input);
    }
    const button = document.createElement('button');
    button.type = 'submit';
    button.name = 'word';
    button.value = 'start';
    button.textContent = 'Start ' + id;
    form.append(button);
    box.append(line, form);
    at.append(box);
  };
  // Change on a collapsed receipt opens the card again, in place
  document.addEventListener('click', e => {
    const sum = e.target.closest('li.is-collapsed > details > summary');
    if (!sum) return;
    const card = sum.closest('li.is-collapsed');
    settle(() => card.classList.remove('is-collapsed'));
  });
  // the tray: with batch mode on, a word, a comment or a drop on a card
  // waits in it instead of being sent; its bar at the page's foot lists
  // them, and Send all sends them all in one write. The switch and the
  // tray are kept per ledger in localStorage; without it they last as
  // long as the page
  const local = {
    get: k => { try { return localStorage.getItem(k); } catch (e) { return null; } },
    set: (k, v) => { try { localStorage.setItem(k, v); } catch (e) {} },
    drop: k => { try { localStorage.removeItem(k); } catch (e) {} },
  };
  const trayKey = 'tray:' + lid, batchKey = 'batch:' + lid;
  let batch = ledgerPage && local.get(batchKey) === '1';
  let tray = [];
  try {
    const kept = JSON.parse(local.get(trayKey) || '[]');
    if (ledgerPage && Array.isArray(kept)) tray = kept.filter(i => i && i.fields && i.card);
  } catch (e) { tray = []; }
  const keepTray = () => { if (tray.length) local.set(trayKey, JSON.stringify(tray)); else local.drop(trayKey); };
  // what a form says, if the tray takes it: a word on a piece, a comment on
  // a piece or a question (Ask about), a drop of either
  const trayKind = (f, sub) => {
    if (!f.closest('li[id]') || f.closest('.picture-ask')) return '';
    const ref = f.elements.ref ? f.elements.ref.value : '';
    const word = sub && sub.name === 'word' ? sub.value : '';
    if (/^P\d+$/.test(ref)) return word === 'drop' ? 'drop' : word ? 'word' : 'comment';
    if (/^O\d+$/.test(ref)) return f.elements.comment ? 'comment' : word === 'drop' ? 'drop' : '';
    return '';
  };
  // with batch mode on, a button whose act goes to the tray says so
  // ("Commit to tray"), and an answer form, which the tray does not take,
  // says its answer still goes at once
  labelBatch = root => {
    for (const f of root.querySelectorAll('form.say')) {
      if (!/\/say$/.test(new URL(f.action).pathname)) continue;
      const subs = [...f.querySelectorAll('button[type="submit"]')];
      // the label is the button's last text, after its icon: rewritten in
      // place, so that what it says and its accessible name stay one text
      for (const b of subs) {
        const label = [...b.childNodes].filter(n => n.nodeType === 3 && n.nodeValue.trim()).pop();
        const kind = label && trayKind(f, b);
        if (!kind) continue;
        if (!('label' in b.dataset)) b.dataset.label = label.nodeValue;
        // a drop to the tray is no request yet: "Drop P2 to tray"
        const said = kind === 'drop' ? 'Drop ' + f.elements.ref.value : b.dataset.label;
        label.nodeValue = batch ? said + ' to tray' : b.dataset.label;
      }
      const answer = /^O\d+$/.test(f.elements.ref ? f.elements.ref.value : '') && f.closest('li[id]')
        && !f.closest('.picture-ask') && subs.length && subs.every(b => !trayKind(f, b));
      if (!answer) continue;
      let n = f.querySelector(':scope > .batch-at-once');
      if (!n) {
        n = document.createElement('p');
        n.className = 'batch-at-once';
        n.textContent = 'Batch mode is on: this answer is still sent at once, not put in the tray.';
        const row = f.querySelector(':scope > .actions');
        if (row) row.before(n); else f.append(n);
      }
      n.hidden = !batch;
    }
  };
  const firstLine = s => (s || '').trim().split('\n')[0];
  const lineOf = i => {
    const text = firstLine(i.fields.text);
    if (i.kind === 'word') return i.fields.word + (text ? ' — ' + text : '');
    if (i.kind === 'drop') return text || 'no reason given';
    return text;
  };
  const kindLabel = i => i.kind === 'word' ? 'Word ' + i.fields.word : i.kind === 'drop' ? 'Drop' : 'Comment';
  // the part of a card an item came from: its fold, or the form itself
  const partOf = (card, i) => {
    const f = card.querySelectorAll('form.say')[i.form];
    if (!f || !f.elements.ref || f.elements.ref.value !== i.ref) return null;
    const fold = f.parentElement.closest('details');
    return fold && card.contains(fold) ? fold : f;
  };
  const button = (cls, label) => {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = cls;
    b.textContent = label;
    return b;
  };
  // an item's card says it is in the tray, with a Remove; its form is closed
  // as after a send. Done again whenever a card is drawn anew
  const markTray = () => {
    for (const i of tray) {
      const card = document.getElementById(i.card);
      i.gone = !card;
      if (!card || card.querySelector('.tray-line[data-item="' + i.id + '"]')) continue;
      const part = partOf(card, i);
      if (part) {
        if (part.tagName === 'DETAILS') part.open = false;
        part.hidden = true;
        part.dataset.trayed = i.id;
      }
      const line = document.createElement('p');
      line.className = 'tray-line';
      line.dataset.item = i.id;
      line.setAttribute('role', 'status');
      const what = document.createElement('span');
      what.textContent = kindLabel(i) + ' in the tray';
      const rm = button('a-untray', 'Remove');
      rm.setAttribute('aria-label', 'Remove ' + kindLabel(i).toLowerCase() + ' on ' + i.ref + ' from the tray');
      rm.addEventListener('click', () => untray(i.id, true));
      line.append(what, rm);
      const head = card.querySelector(':scope > .card-head');
      if (head) head.after(line); else card.prepend(line);
    }
  };
  let bar = null, says = '';
  const drawBar = () => {
    if (!tray.length) { if (bar) bar.remove(); bar = null; says = ''; return; }
    if (!bar) {
      bar = document.createElement('aside');
      bar.className = 'tray-bar';
      bar.setAttribute('aria-labelledby', 'tray-count');
      document.body.append(bar);
    }
    const gone = tray.filter(i => i.gone).length;
    bar.replaceChildren();
    const head = document.createElement('div');
    head.className = 'tray-head';
    const count = document.createElement('h2');
    count.id = 'tray-count';
    count.textContent = tray.length + ' in the tray';
    const acts = document.createElement('div');
    acts.className = 'tray-acts';
    const ok = button('a-validate', 'Send all (' + tray.length + ')');
    ok.disabled = gone > 0;
    ok.addEventListener('click', validate);
    const empty = button('a-empty', 'Empty tray');
    empty.addEventListener('click', () => confirmEmpty(acts));
    acts.append(ok, empty);
    head.append(count, acts);
    const list = document.createElement('ul');
    list.className = 'tray-items';
    for (const i of tray) {
      const li = document.createElement('li');
      li.dataset.item = i.id;
      if (i.gone) li.classList.add('is-gone');
      if (i.refused) li.classList.add('is-refused');
      const id = document.createElement('a');
      id.className = 'tag';
      id.textContent = i.ref;
      if (!i.gone) id.href = '#' + i.card;
      const kind = document.createElement('span');
      kind.className = 'tray-kind';
      kind.textContent = i.kind;
      const text = document.createElement('span');
      text.className = 'tray-text';
      text.textContent = i.gone ? 'no longer on the page' : lineOf(i);
      const rm = button('a-untray', 'Remove');
      rm.setAttribute('aria-label', 'Remove ' + i.kind + ' on ' + i.ref);
      rm.addEventListener('click', () => untray(i.id, false));
      li.append(id, kind, text, rm);
      if (i.refused) {
        const why = document.createElement('p');
        why.className = 'tray-why';
        why.textContent = i.refused;
        li.append(why);
      }
      list.append(li);
    }
    const note = document.createElement('p');
    note.className = 'tray-says';
    note.setAttribute('role', 'status');
    note.textContent = says || (gone ? 'Remove the items no longer on the page to send them all.' : '');
    bar.append(head, list, note);
  };
  const toTray = (f, sub, kind) => {
    const card = f.closest('li[id]');
    const fields = {};
    for (const [k, v] of new FormData(f, sub)) {
      if (k !== 'token' && typeof v === 'string' && !(k in fields)) fields[k] = v;
    }
    const i = {id: Date.now().toString(36) + Math.random().toString(36).slice(2, 6),
               ref: fields.ref, kind, card: card.id, form: [...card.querySelectorAll('form.say')].indexOf(f), fields};
    f.reset();
    tray.push(i);
    keepTray();
    if (!sending) says = '';
    markTray();
    drawBar();
    const line = card.querySelector('.tray-line[data-item="' + i.id + '"] button');
    if (line) line.focus();
  };
  // Remove: the item leaves the tray, its form comes back; from a card the
  // focus goes back to what the form was, from the bar to the bar
  const untray = (id, fromCard) => {
    const at = tray.findIndex(i => i.id === id);
    if (at < 0) return;
    tray.splice(at, 1);
    keepTray();
    says = '';
    document.querySelector('.tray-line[data-item="' + id + '"]')?.remove();
    const part = document.querySelector('[data-trayed="' + id + '"]');
    if (part) { part.hidden = false; delete part.dataset.trayed; }
    drawBar();
    if (fromCard && part) (part.querySelector('summary, button') || part).focus();
    else if (bar) (bar.querySelectorAll('.tray-items .a-untray')[Math.min(at, tray.length - 1)] || bar.querySelector('.a-validate')).focus();
  };
  const emptyTray = () => {
    for (const i of [...tray]) untray(i.id, false);
  };
  // Empty asks inside the bar, never in a browser dialog
  const confirmEmpty = acts => {
    acts.replaceChildren();
    const q = document.createElement('span');
    q.className = 'tray-ask';
    q.textContent = 'Empty the tray of ' + tray.length + '?';
    const yes = button('a-empty', 'Yes, empty it');
    yes.addEventListener('click', emptyTray);
    const keep = button('a-keep', 'Keep them');
    keep.addEventListener('click', () => { drawBar(); bar.querySelector('.a-empty').focus(); });
    acts.append(q, yes, keep);
    keep.focus();
  };
  // Send all: every item in one request, one write; refused, nothing is
  // written and the tray keeps them all, the refused ones marked
  const validate = async () => {
    if (sending || !tray.length || tray.some(i => i.gone)) return;
    const token = document.querySelector('form.say input[name="token"]')?.value || '';
    // what is sent is what the tray holds now: an item added while the send
    // is out stays in the tray, and only these leave it
    const snap = [...tray];
    sending = true;
    says = 'Sending…';
    drawBar();
    let r = null, doc = null, refused = null;
    try {
      r = await fetch(ROOT + '/l/' + lid + '/say-batch', {
        method: 'POST',
        credentials: 'same-origin',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: new URLSearchParams({token, items: JSON.stringify(snap.map(i => i.fields))}),
      });
      if (r.ok && r.redirected) doc = new DOMParser().parseFromString(await r.text(), 'text/html');
      else if ((r.headers.get('Content-Type') || '').startsWith('application/json')) refused = await r.json();
    } catch (err) { doc = null; }
    if (!doc) {
      sending = false;
      for (const i of snap) delete i.refused;
      for (const x of (refused && refused.items) || []) if (snap[x.item]) snap[x.item].refused = x.why;
      keepTray();
      says = refused ? refused.why : 'Not sent: the viewer did not answer' + (r ? ' (' + r.status + ')' : '') + '. The tray is kept.';
      drawBar();
      return;
    }
    const cards = [...new Set(snap.map(i => i.card))];
    tray = tray.filter(i => !snap.includes(i));
    keepTray();
    says = '';
    const [now, outside] = outsideOf(doc, cards);
    await settle(() => {
      for (const id of cards) {
        const card = document.getElementById(id), fresh = doc.getElementById(id);
        if (!card) continue;
        if (!fresh) { card.remove(); continue; }
        const mine = document.importNode(fresh, true);
        if (/^[qp]-/.test(id) && mine.querySelector('.sent, .sent-line')) mine.classList.add('is-collapsed');
        keepView(card, mine);
        card.replaceWith(mine);
        wire(mine);
      }
      redraw(doc);
      syncView(doc);
      markTray();
      drawBar();
    });
    known = now;
    rebase(doc, [...cards, ...redrawn]);
    if (outside) await drawRest(doc); else here = doc.body.dataset.stamp || here;
    sending = false;
  };
  // the switch, in the head's Details with the waker: off by default, per
  // ledger; the fold's summary says its state beside the waker's
  if (ledgerPage) {
    const head = document.querySelector('.ledger-head');
    const state = document.createElement('span');
    state.className = 'batch-state';
    const sw = document.createElement('div');
    sw.className = 'batch-switch';
    sw.innerHTML = '<input type="checkbox" role="switch" id="batch-mode" class="a-batch">'
      + '<label for="batch-mode">Batch mode</label><span class="batch-says" id="batch-says"></span>';
    const box = sw.querySelector('input');
    box.setAttribute('aria-describedby', 'batch-says');
    const sayMode = () => {
      box.checked = batch;
      sw.querySelector('.batch-says').textContent = batch
        ? 'words, comments and drops wait in the tray until you send them all'
        : 'each word, comment and drop is sent at once';
      state.textContent = ', batch ' + (batch ? 'on' : 'off');
      labelBatch(document);
    };
    box.addEventListener('change', () => {
      batch = box.checked;
      local.set(batchKey, batch ? '1' : '0');
      sayMode();
    });
    sayMode();
    placeSwitch = into => {
      const fold = into && into.querySelector(':scope > .ledger-details');
      if (!fold) return;
      fold.querySelector(':scope > summary').append(state);
      const at = fold.querySelector(':scope > .waker');
      if (at) at.before(sw); else fold.append(sw);
    };
    placeSwitch(head);
    markTray();
    drawBar();
  }
  // Waiting on you in the order and with the filter the reader chose: the
  // server draws every card and side-list row with its rating (data-risk,
  // none when unrated) and its place in the oldest-first order
  // (data-wait-order); the choice is kept in the browser, one for the
  // ledger pages. Done again whenever the page draws something anew.
  const VIEW_KEY = 'waiting-view';
  const view = {order: 'oldest', show: 'all'};
  try {
    const kept = JSON.parse(local.get(VIEW_KEY));
    if (kept && ['oldest', 'risk'].includes(kept.order)) view.order = kept.order;
    if (kept && ['all', '4', '7'].includes(kept.show)) view.show = kept.show;
  } catch (e) {}
  const viewIsDefault = () => view.order === 'oldest' && view.show === 'all';
  // a card answered stays in its place as a receipt, and is never hidden
  const isReceipt = li => !!li.querySelector('.sent, .sent-line');
  const placeOf = li => (li.dataset.waitOrder === undefined ? Infinity : +li.dataset.waitOrder);
  const byView = (a, b) => {
    if (view.order === 'risk') {
      const [x, y] = [a.dataset.risk, b.dataset.risk];
      if ((x === undefined) !== (y === undefined)) return x === undefined ? 1 : -1;
      if (x !== y && x !== undefined) return y - x;
    }
    return (placeOf(a) - placeOf(b)) || 0;
  };
  const filtered = li => view.show !== 'all' && !isReceipt(li)
    && !(li.dataset.risk !== undefined && +li.dataset.risk >= +view.show);
  // the lists of what waits on the user: the section's cards, the side list's
  // rows
  const viewLists = () => [...document.querySelectorAll('section.waiting > ul.entries:not(.answered), nav.question-nav > ul')]
    .filter(ul => ul.querySelector(':scope > li[data-wait-order]'));
  // the receipt that takes a card's place keeps its rating and place
  const keepView = (card, receipt) => {
    for (const at of ['data-risk', 'data-wait-order']) {
      const v = card.getAttribute(at);
      if (v !== null) receipt.setAttribute(at, v);
    }
  };
  // the ratings and places the server now draws, put on the cards and rows shown
  const syncView = doc => {
    const same = (sel, live) => {
      for (const f of doc.querySelectorAll(sel)) {
        const li = live(f);
        if (!li || isReceipt(li)) continue;
        for (const at of ['data-risk', 'data-wait-order']) {
          const v = f.getAttribute(at);
          if (v === null) li.removeAttribute(at); else li.setAttribute(at, v);
        }
      }
    };
    same('section.waiting > ul.entries:not(.answered) > li[data-wait-order][id]', f => document.getElementById(f.id));
    same('nav.question-nav > ul > li[data-wait-order]', f => {
      const href = f.querySelector('a')?.getAttribute('href');
      return href && document.querySelector('nav.question-nav > ul > li[data-wait-order] > a[href="' + href + '"]')?.parentElement;
    });
    arrange();
  };
  // the card after the answered one in the displayed order, hidden ones
  // skipped, the first displayed when none follows; LINK is the receipt's link
  // to the next card in the server's order, which is the same one in the
  // default view and is made to name this one in another
  const nextCard = (card, link) => {
    if (!link) return null;
    if (viewIsDefault()) return document.getElementById(link.getAttribute('href').slice(1));
    const shown = [...card.parentElement.children].filter(c => c === card || (c.matches('li[id]') && !c.hidden && !isReceipt(c)));
    const next = shown[shown.indexOf(card) + 1] || shown.find(c => c !== card);
    if (!next) { link.remove(); return null; }
    link.setAttribute('href', '#' + next.id);
    const said = [...link.childNodes].find(n => n.nodeType === 3);
    if (said) said.nodeValue = 'Next waiting: ' + (next.querySelector('.card-head .text')?.textContent.trim() || next.id);
    return next;
  };
  // the cards hidden, said politely at the top of the section: those with
  // no rating, which no risk filter can place, counted apart
  const hiddenSaid = (section, count, unrated) => {
    let line = section.querySelector(':scope > .view-status');
    if (!line) {
      line = document.createElement('p');
      line.className = 'view-status';
      line.setAttribute('role', 'status');
      line.tabIndex = -1;
      (section.querySelector(':scope > form.give-all') || section.querySelector(':scope > .waiting-view')
        || section.querySelector(':scope > h2')).after(line);
    }
    let said = line.querySelector('span');
    if (!count) { if (said) line.replaceChildren(); return; }
    if (!said) {
      said = document.createElement('span');
      line.replaceChildren(said, ' ', button('a-show-all', 'Show all'));
    }
    const text = count + ' hidden by the risk filter' + (unrated ? ' (' + unrated + ' unrated)' : '');
    if (said.textContent !== text) said.textContent = text;
  };
  // the line under a group form's heading and the words of its confirm
  // button, said for the pieces shown: the server's wording, from the facts
  // it left on the form (data-pieces) for each piece
  const band = n => n >= 7 ? 'is-high' : n >= 4 ? 'is-mid' : 'is-low';
  const fitSummary = (form, shown) => {
    const rows = JSON.parse(form.dataset.pieces).filter(r => shown.includes(r.id));
    const words = rows.length * Number(form.dataset.per);
    const top = key => Math.max(...rows.map(r => r[key]).filter(n => n != null));
    const part = (cls, text, rate) => {
      const span = document.createElement('span');
      span.className = cls + (rate == null ? '' : ' ' + band(rate));
      span.textContent = text;
      return span;
    };
    const spans = [part('sum-count', rows.length + ' pieces, ' + words + ' words')];
    for (const [cls, key, name] of [['sum-step', 'step', 'step'], ['sum-work', 'work', 'work']]) {
      const n = top(key);
      if (Number.isFinite(n)) spans.push(part(cls, 'highest ' + name + ' risk ' + n + '/10', n));
    }
    const irreversible = rows.filter(r => r.irreversible).map(r => r.id);
    if (irreversible.length) spans.push(part('sum-irreversible', 'irreversible: ' + irreversible.join(', ')));
    const line = form.querySelector('.give-all-sum');
    line.replaceChildren(...spans.flatMap((s, i) => i ? [' ', s] : [s]));
    form.querySelector('.a-send').textContent = 'Send all ' + words + ' words';
  };
  // a group form names, counts and sends only the pieces whose cards are
  // shown: drawn from the server's form each time, and hidden when fewer
  // than two pieces are left
  const fitGroup = f => {
    if (!groupSrc.has(f)) groupSrc.set(f, f.cloneNode(true));
    const next = groupSrc.get(f).cloneNode(true);
    const refs = next.querySelector('[name=refs]');
    const ids = refs.value.split(' ');
    const shown = ids.filter(id => !document.getElementById('p-' + id)?.hidden);
    refs.setAttribute('value', shown.join(' '));
    const said = next.querySelector('p');
    said.firstChild.nodeValue = said.firstChild.nodeValue.replace(/\d+/, shown.length);
    const labelled = [...next.querySelector('summary').childNodes].filter(n => n.nodeType === 3).pop();
    labelled.nodeValue = labelled.nodeValue.replace(/\d+$/, shown.length);
    fitSummary(next, shown);
    next.querySelector('.a-cancel').hidden = false;
    // an open confirmation stays open while the form is drawn again
    if (f.querySelector('details')?.open) next.querySelector('details').open = true;
    for (const a of next.querySelectorAll('.give-all-refs a.id-link')) {
      if (shown.includes(a.getAttribute('href').slice(3))) continue;
      const tip = a.nextElementSibling;
      const gap = (tip?.matches('.tip') ? tip : a).nextSibling;
      if (tip?.matches('.tip')) tip.remove();
      if (gap?.nodeType === 3) gap.remove();
      a.remove();
    }
    if (next.innerHTML !== f.innerHTML) f.replaceChildren(...next.childNodes);
    const off = shown.length < 2;
    if (f.hidden !== off) f.hidden = off;
  };
  // a list holding focus is left as it is, and sorted when focus leaves it
  let unsorted = false;
  const arrange = () => {
    const control = document.querySelector('.waiting-view');
    if (control) {
      control.hidden = false;
      for (const [name, value] of [['view-order', view.order], ['view-show', view.show]]) {
        for (const r of control.querySelectorAll('input[name="' + name + '"]')) r.checked = r.value === value;
      }
    }
    let hidden = 0, unrated = 0;
    unsorted = false;
    for (const ul of viewLists()) {
      const rows = [...ul.children].filter(li => li.matches('li'));
      if (ul.contains(document.activeElement)) unsorted = true;
      else {
        const want = [...rows].sort(byView);
        want.forEach((li, i) => { if (ul.children[i] !== li) ul.insertBefore(li, ul.children[i]); });
      }
      for (const li of rows) {
        const off = filtered(li);
        if (li.hidden !== off) li.hidden = off;
        if (off && ul.matches('.entries, .queue')) {
          hidden++;
          if (li.dataset.risk === undefined) unrated++;
        }
      }
    }
    const section = document.querySelector('section.waiting');
    if (section && viewLists().length) hiddenSaid(section, hidden, unrated);
    for (const f of document.querySelectorAll(giveAll)) fitGroup(f);
  };
  // a group form's confirmation: the focus goes to the send button when it
  // opens; Cancel or Escape closes it and gives the focus back to the button
  // that opened it. Delegated, as the form is drawn again by fitGroup.
  document.addEventListener('toggle', e => {
    if (e.target.matches?.('.give-all-fold') && e.target.open) e.target.querySelector('.a-send').focus();
  }, true);
  const closeGroup = fold => { fold.open = false; fold.querySelector('summary').focus(); };
  document.addEventListener('click', e => {
    const b = e.target.closest?.('.give-all .a-cancel');
    if (b) closeGroup(b.closest('details'));
  });
  document.addEventListener('keydown', e => {
    const fold = e.key === 'Escape' && e.target.closest?.('.give-all-fold[open]');
    if (fold) { e.preventDefault(); closeGroup(fold); }
  });
  // a summary diff's Open all / Close all: every file fold of that diff,
  // the label saying what the next press does
  const diffFolds = box => [...box.querySelectorAll('details.diff-file')];
  const diffLabel = box => {
    const b = box.querySelector('.diff-toggle');
    if (b) b.textContent = diffFolds(box).every(d => d.open) ? 'Close all' : 'Open all';
  };
  document.addEventListener('click', e => {
    const b = e.target.closest?.('.diff-toggle');
    if (!b) return;
    const box = b.closest('.commit-diff');
    const open = !diffFolds(box).every(d => d.open);
    for (const d of diffFolds(box)) d.open = open;
    diffLabel(box);
  });
  document.addEventListener('toggle', e => {
    const box = e.target.matches?.('details.diff-file') && e.target.closest('.commit-diff');
    if (box) diffLabel(box);
  }, true);
  const choose = () => { local.set(VIEW_KEY, JSON.stringify(view)); arrange(); };
  document.addEventListener('change', e => {
    const input = e.target.closest?.('.waiting-view input');
    if (!input) return;
    view[input.name === 'view-order' ? 'order' : 'show'] = input.value;
    choose();
  });
  document.addEventListener('click', e => {
    if (!e.target.closest?.('.view-status .a-show-all')) return;
    view.show = 'all';
    choose();
    document.querySelector('.view-status')?.focus({preventScroll: true});
  });
  // a link to a card the risk filter hides shows every card first, so
  // the link lands on its card rather than on nothing
  document.addEventListener('click', e => {
    const a = e.target.closest?.('a[href^="#"]');
    const to = a && document.getElementById(a.getAttribute('href').slice(1));
    if (!to || !to.closest('li[hidden]') || view.show === 'all') return;
    view.show = 'all';
    choose();
  }, true);
  document.addEventListener('focusout', () => { if (unsorted) setTimeout(arrange, 0); });
  if (ledgerPage) {
    new MutationObserver(records => {
      const parts = r => [...r.addedNodes, ...r.removedNodes].some(n => n.nodeType === 1);
      if (records.some(r => parts(r) && !r.target.closest?.('.view-status, form.give-all'))) arrange();
    }).observe(document.querySelector('main'), {childList: true, subtree: true});
    arrange();
  }
  let live = false;
  // a ledger page watches its own ledger's stamp, which a write to another
  // ledger leaves alone; the index watches every ledger's
  const watched = ledgerPage || threadsPage ? 'lid=' + encodeURIComponent(lid) : '';
  const poll = async () => {
    try {
      const r = await fetch(ROOT + '/stamp' + (watched ? '?' + watched : ''), {cache: 'no-store'});
      // the session ended: said in place; signed in again, the page follows
      if (r.status === 401) fetched('signin');
      else if (r.ok) {
        if (fetchState === 'signin') fetched('');
        changed(await r.text());
      }
    } catch (e) {}
    setTimeout(poll, live ? 30000 : 3000);
  };
  if (window.EventSource && !closedPage) {
    // a stream down for 10 s is shown, quietly: a status in the head, no
    // focus; the poll carries on meanwhile. A failed connection closes the
    // source for good, so it is opened again after 2 s, doubling to 30 s,
    // never two at once
    let es = null, lost = 0, retry = 0, delay = 2000;
    const open = () => {
      retry = 0;
      es = new EventSource(ROOT + '/events?since=' + encodeURIComponent(here) + (watched ? '&' + watched : ''));
      es.addEventListener('open', () => {
        live = true; delay = 2000; clearTimeout(lost); lost = 0; clearTimeout(retry); retry = 0;
        if (streamDown) { streamDown = false; sayLive(); }
      });
      es.addEventListener('error', () => {
        live = false;
        if (!lost && !streamDown) {
          lost = setTimeout(() => {
            lost = 0;
            if (live || streamDown) return;
            streamDown = true;
            sayLive();
          }, 10000);
        }
        if (es.readyState === 2 && !retry) {
          es.close();
          retry = setTimeout(open, delay);
          delay = Math.min(delay * 2, 30000);
        }
      });
      es.addEventListener('stamp', e => changed(e.data));
    };
    open();
  }
  if (!closedPage) setTimeout(poll, 3000);
})();

(function () {
  'use strict';
  const { kanaToRomaji, romajiToHiragana, toHiragana, hasKanji } = window.Kana;
  const CARDS = window.DECK.cards;
  const N = CARDS.length;
  const byId = new Map(CARDS.map((c) => [c.id, c]));
  const $ = (s) => document.querySelector(s);
  const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

  // ---------- persistence ----------
  const KEY = 'n3fc.v1';
  const saved = JSON.parse(localStorage.getItem(KEY) || '{}');
  const settings = Object.assign({ dir: 'jp', from: 1, to: Math.min(20, N), shuffle: false, filter: 'all', furi: true, rom: true }, saved.settings);
  const stats = saved.stats || {}; // id -> { g, b, last }
  let session = saved.session || null; // { queue, dirs, total, good, bad, missed, seen }
  let history = []; // snapshots for undo (session only, not persisted)
  let flipped = false;
  const save = () => localStorage.setItem(KEY, JSON.stringify({ settings, stats, session }));

  // ---------- furigana ----------
  // Ruby for a word: keeps leading/trailing kana outside the <rt>.
  function ruby(w, r) {
    if (!r || !hasKanji(w)) return esc(w);
    const hw = toHiragana(w), hr = toHiragana(r);
    let a = 0, b = 0;
    while (a < w.length - 1 && !hasKanji(w[a]) && hw[a] === hr[a]) a++;
    while (b < w.length - a - 1 && !hasKanji(w[w.length - 1 - b]) && hw[hw.length - 1 - b] === hr[hr.length - 1 - b]) b++;
    const core = w.slice(a, w.length - b), coreR = r.slice(a, r.length - b);
    return `${esc(w.slice(0, a))}<ruby>${esc(core)}<rt>${esc(coreR)}</rt></ruby>${esc(w.slice(w.length - b))}`;
  }
  const isPunct = (t) => !t.m && /^[\s、。！？!?,.「」『』（）()・…〜~ー]+$/.test(t.w);
  function sentenceHTML(ex, opts = {}) {
    return ex.tokens.map((t, i) => {
      const cls = ['tk', t.t ? 'tgt' : ''].join(' ').trim();
      return isPunct(t) ? esc(t.w) : `<span class="${cls}" data-i="${i}">${ruby(t.w, t.r)}</span>`;
    }).join('');
  }
  const sentenceRomaji = (ex) =>
    ex.tokens.filter((t) => !isPunct(t)).map((t) => t.rm).join(' ').replace(/ ([.,])/g, '$1') + (/[。！？]$/.test(ex.tokens.at(-1)?.w) ? '.' : '');
  const sentenceText = (ex) => ex.tokens.map((t) => t.w).join('');

  // ---------- speech ----------
  function speak(text) {
    if (!('speechSynthesis' in window) || !text) return;
    speechSynthesis.cancel();
    const u = new SpeechSynthesisUtterance(text);
    u.lang = 'ja-JP';
    const v = speechSynthesis.getVoices().find((v) => v.lang && v.lang.startsWith('ja'));
    if (v) u.voice = v;
    u.rate = 0.9;
    speechSynthesis.speak(u);
  }

  // ---------- range controls ----------
  const fromRange = $('#fromRange'), toRange = $('#toRange'), fromNum = $('#fromNum'), toNum = $('#toNum');
  [fromRange, toRange, fromNum, toNum].forEach((el) => (el.max = N));
  function setRange(from, to, which) {
    from = Math.max(1, Math.min(N, Math.round(+from || 1)));
    to = Math.max(1, Math.min(N, Math.round(+to || 1)));
    if (from > to) { if (which === 'to') from = to; else to = from; }
    settings.from = from; settings.to = to;
    fromRange.value = fromNum.value = from;
    toRange.value = toNum.value = to;
    const pct = (v) => ((v - 1) / Math.max(1, N - 1)) * 100;
    $('#dualFill').style.left = pct(from) + '%';
    $('#dualFill').style.width = pct(to) - pct(from) + '%';
    $('#rangeCount').textContent = `· ${to - from + 1} cards`;
    // whichever thumb is at the far right must stay grabbable
    fromRange.style.zIndex = from > N - 10 ? 3 : 2;
    save();
  }
  fromRange.addEventListener('input', () => setRange(fromRange.value, settings.to, 'from'));
  toRange.addEventListener('input', () => setRange(settings.from, toRange.value, 'to'));
  fromNum.addEventListener('change', () => setRange(fromNum.value, settings.to, 'from'));
  toNum.addEventListener('change', () => setRange(settings.from, toNum.value, 'to'));
  [fromRange, toRange].forEach((el) => el.addEventListener('change', () => startSession()));
  [fromNum, toNum].forEach((el) => el.addEventListener('keydown', (e) => { if (e.key === 'Enter') { el.blur(); startSession(); } }));
  // mouse wheel over the bar nudges the nearest handle
  $('#dual').addEventListener('wheel', (e) => {
    e.preventDefault();
    const rect = e.currentTarget.getBoundingClientRect();
    const at = 1 + ((e.clientX - rect.left) / rect.width) * (N - 1);
    const step = (e.deltaY > 0 ? -1 : 1) * (e.shiftKey ? 10 : 1);
    if (Math.abs(at - settings.from) <= Math.abs(at - settings.to)) setRange(settings.from + step, settings.to, 'from');
    else setRange(settings.from, settings.to + step, 'to');
    clearTimeout(wheelT); wheelT = setTimeout(startSession, 600);
  }, { passive: false });
  let wheelT;

  // ---------- settings controls ----------
  function setDir(d) {
    settings.dir = d;
    document.querySelectorAll('#dirSeg button').forEach((b) => b.classList.toggle('on', b.dataset.dir === d));
    if (session) {
      session.dirs = {};
      for (const id of session.queue) session.dirs[id] = pickDir();
    }
    save(); render();
  }
  const pickDir = () => (settings.dir === 'mix' ? (Math.random() < 0.5 ? 'jp' : 'en') : settings.dir);
  document.querySelectorAll('#dirSeg button').forEach((b) => b.addEventListener('click', () => setDir(b.dataset.dir)));
  $('#shuffleChk').checked = settings.shuffle;
  $('#shuffleChk').addEventListener('change', (e) => { settings.shuffle = e.target.checked; startSession(); });
  $('#filterSel').value = settings.filter;
  $('#filterSel').addEventListener('change', (e) => { settings.filter = e.target.value; startSession(); });
  $('#startBtn').addEventListener('click', () => startSession());

  // ---------- session ----------
  function shuffle(a) { for (let i = a.length - 1; i > 0; i--) { const j = (Math.random() * (i + 1)) | 0; [a[i], a[j]] = [a[j], a[i]]; } return a; }
  function startSession(ids) {
    if (!ids) {
      ids = [];
      for (let i = settings.from; i <= settings.to; i++) {
        const s = stats[i];
        if (settings.filter === 'missed' && !(s && s.last === 'b')) continue;
        if (settings.filter === 'new' && s) continue;
        ids.push(i);
      }
    }
    if (settings.shuffle) ids = shuffle([...ids]);
    const dirs = {};
    ids.forEach((id) => (dirs[id] = pickDir()));
    session = { queue: ids, dirs, total: ids.length, good: 0, bad: 0, missed: [], seen: 0 };
    history = []; flipped = false;
    save(); render();
  }

  function grade(ok) {
    if (!session || !session.queue.length) return;
    if (!flipped) return flip(); // always see the answer before grading
    history.push(JSON.stringify({ s: session, id: session.queue[0], st: stats[session.queue[0]] ?? null }));
    if (history.length > 300) history.shift();
    const id = session.queue.shift();
    const st = (stats[id] ||= { g: 0, b: 0 });
    session.seen++;
    if (ok) { session.good++; st.g++; st.last = 'g'; }
    else {
      session.bad++; st.b++; st.last = 'b';
      if (!session.missed.includes(id)) session.missed.push(id);
      // comes back after a few cards (or at the end if the queue is short)
      const pos = Math.min(session.queue.length, 4 + ((Math.random() * 4) | 0));
      session.queue.splice(pos, 0, id);
    }
    flipped = false;
    save(); render();
  }
  function undo() {
    if (!history.length) return;
    const h = JSON.parse(history.pop());
    session = h.s;
    if (h.st) stats[h.id] = h.st; else delete stats[h.id];
    flipped = false;
    save(); render();
    flash('Undone');
  }
  function flip() {
    if (!session || !session.queue.length) return;
    flipped = !flipped;
    render();
  }

  // ---------- render ----------
  const card = $('#card');
  function render() {
    const s = session;
    const left = s ? s.queue.length : 0;
    $('#pLeft').textContent = s ? `${left} left · ${s.total} in session` : '';
    $('#pGood').textContent = s ? s.good : 0;
    $('#pBad').textContent = s ? s.bad : 0;
    const uniqueLeft = s ? new Set(s.queue).size : 0;
    $('#barFill').style.width = s && s.total ? ((s.total - uniqueLeft) / s.total) * 100 + '%' : '0';
    $('#undoBtn').disabled = !history.length;
    ['#badBtn', '#goodBtn', '#flipBtn', '#speakBtn'].forEach((q) => ($(q).disabled = !left));

    if (!s || !s.total) {
      card.className = 'card';
      card.innerHTML = `<div class="front"><div class="hint">No cards match. Adjust the range or filter, then press Start.</div></div>`;
      return;
    }
    if (!left) return renderDone();
    const c = byId.get(s.queue[0]);
    const dir = s.dirs[c.id] || settings.dir;
    const meta = `<div class="meta"><span>#${c.id}</span><span>${dir === 'jp' ? 'JP → EN' : 'EN → JP'}</span></div>`;
    card.className = 'card' + (flipped ? ' flipped' : '');
    if (!flipped) {
      card.innerHTML = meta + (dir === 'jp'
        ? `<div class="front"><div class="big jp">${esc(c.word)}</div><div class="hint">Meaning? · Space to flip</div></div>`
        : `<div class="front"><div class="big en">${esc(c.en)}</div><span class="pos">${esc(c.pos)}</span><div class="hint">Japanese? · Space to flip</div></div>`);
    } else {
      card.innerHTML = meta + backHTML(c);
      bindTokenHover(card);
    }
    // re-trigger fade
    card.style.animation = 'none'; void card.offsetWidth; card.style.animation = '';
  }

  function backHTML(c) {
    const ex = c.ex;
    const head = `
      <div class="word-head">
        <span class="w jp">${esc(c.word)}</span>
        <span class="r"><span class="kana jp">${esc(c.kana)}</span><span class="romaji">${esc(c.romaji)}</span></span>
      </div>
      <div class="meaning">${esc(c.en)}</div>
      <span class="pos">${esc(c.pos)}</span>`;
    let sent, aside;
    if (ex) {
      sent = `
        <div class="sentence">
          <div class="label">Example</div>
          <div class="ja ${settings.furi ? '' : 'nofuri'}">${sentenceHTML(ex)}</div>
          ${settings.rom ? `<div class="rom">${esc(sentenceRomaji(ex))}</div>` : ''}
          <div class="tr">${esc(ex.en)}</div>
          <div class="toggles">
            <button data-t="furi" class="${settings.furi ? 'on' : ''}">Furigana <kbd>F</kbd></button>
            <button data-t="rom" class="${settings.rom ? 'on' : ''}">Romaji <kbd>R</kbd></button>
            <button data-t="say">🔊 Sentence <kbd>⇧P</kbd></button>
          </div>
        </div>`;
      aside = `<aside class="aside"><h4>Words</h4><ul class="toks">${ex.tokens.map((t, i) => isPunct(t) ? '' : `
        <li class="${t.t ? 'tgt' : ''}" data-i="${i}">
          <span class="tok-w">${esc(t.w)}</span>
          <span class="tok-r">${t.r !== t.w ? esc(t.r) + ' · ' : ''}${esc(t.rm)}</span>
          <span class="tok-m">${esc(t.m)}</span>
        </li>`).join('')}</ul></aside>`;
    } else {
      sent = c.src ? `<div class="sentence"><div class="label">Example</div><div class="ja">${esc(c.src.ja)}</div><div class="tr">${esc(c.src.en)}</div></div>`
        : `<div class="sentence"><div class="noex">No example sentence yet.</div></div>`;
      aside = '<aside class="aside"></aside>';
    }
    return `<div class="back"><div>${head}${sent}</div>${aside}</div>`;
  }

  function bindTokenHover(root) {
    root.querySelectorAll('[data-i]').forEach((el) => {
      const i = el.dataset.i;
      const pair = () => root.querySelectorAll(`[data-i="${i}"]`);
      el.addEventListener('mouseenter', () => pair().forEach((p) => p.classList.add('hover')));
      el.addEventListener('mouseleave', () => pair().forEach((p) => p.classList.remove('hover')));
    });
    root.querySelectorAll('.toggles button').forEach((b) => b.addEventListener('click', (e) => {
      e.stopPropagation();
      if (b.dataset.t === 'say') return speakCurrent(true);
      toggle(b.dataset.t);
    }));
  }
  function toggle(k) { settings[k] = !settings[k]; save(); if (flipped) render(); }

  function renderDone() {
    const s = session;
    card.className = 'card';
    card.innerHTML = `<div class="done">
      <h2>Session complete</h2>
      <div class="muted">Cards #${settings.from}–${settings.to}</div>
      <div class="nums">
        <div><b>${s.total}</b><span class="muted">cards</span></div>
        <div><b style="color:var(--good)">${s.total - s.missed.length}</b><span class="muted">first try</span></div>
        <div><b style="color:var(--bad)">${s.missed.length}</b><span class="muted">missed</span></div>
      </div>
      <div class="btns">
        <button class="primary" id="againBtn">Restart <kbd>N</kbd></button>
        ${s.missed.length ? `<button id="missedBtn">Practice missed <kbd>M</kbd></button>` : ''}
      </div></div>`;
    $('#againBtn').onclick = () => startSession();
    if ($('#missedBtn')) $('#missedBtn').onclick = practiceMissed;
  }
  function practiceMissed() { if (session && session.missed.length) startSession([...session.missed]); }

  function speakCurrent(sentence) {
    if (!session || !session.queue.length) return;
    const c = byId.get(session.queue[0]);
    speak(sentence && c.ex ? sentenceText(c.ex) : c.word);
  }

  let flashT;
  function flash(msg) {
    let el = $('#flash');
    if (!el) { el = document.createElement('div'); el.id = 'flash'; el.style.cssText = 'position:fixed;bottom:24px;left:50%;transform:translateX(-50%);background:var(--fg);color:var(--bg);padding:6px 14px;border-radius:20px;font-size:13px;transition:opacity .3s'; document.body.appendChild(el); }
    el.textContent = msg; el.style.opacity = 1;
    clearTimeout(flashT); flashT = setTimeout(() => (el.style.opacity = 0), 900);
  }

  card.addEventListener('click', (e) => { if (!flipped && session && session.queue.length) flip(); });
  $('#flipBtn').onclick = flip;
  $('#goodBtn').onclick = () => grade(true);
  $('#badBtn').onclick = () => grade(false);
  $('#undoBtn').onclick = undo;
  $('#speakBtn').onclick = () => speakCurrent(false);

  // ---------- dictionary ----------
  const DICT = buildDict();
  function buildDict() {
    const map = new Map();
    for (const c of CARDS) {
      map.set(c.word + '|' + c.kana, { w: c.word, r: c.kana, rm: c.romaji, m: c.en, pos: c.pos, card: c.id, refs: [] });
    }
    for (const c of CARDS) {
      if (!c.ex) continue;
      for (const t of c.ex.tokens) {
        if (isPunct(t) || !t.m) continue;
        const k = t.w + '|' + t.r;
        let e = map.get(k);
        if (!e) map.set(k, (e = { w: t.w, r: t.r, rm: t.rm, m: t.m, refs: [] }));
        if (!e.refs.includes(c.id)) e.refs.push(c.id);
      }
    }
    const list = [...map.values()];
    for (const e of list) {
      e.hr = toHiragana(e.r);
      e.rmFlat = e.rm.replace(/['\s-]/g, '');
      e.mLow = e.m.toLowerCase();
    }
    return list;
  }

  function search(qRaw) {
    const q = qRaw.trim().toLowerCase();
    if (!q) return DICT.filter((e) => e.card).slice(0, 200);
    const latin = /^[a-z\s'\-āīūēōâîûêô]+$/.test(q);
    const hira = latin ? romajiToHiragana(q.replace(/\s+/g, '')) : toHiragana(q);
    const qFlat = q.replace(/['\s-]/g, '');
    const scored = [];
    for (const e of DICT) {
      let s = 0;
      if (e.w === q || e.hr === hira) s = 100;
      else if (latin && e.rmFlat === qFlat) s = 95;
      else if (e.w.startsWith(q) || e.hr.startsWith(hira)) s = 70;
      else if (latin && e.rmFlat.startsWith(qFlat)) s = 65;
      else if (e.w.includes(q) || (hira.length > 1 && e.hr.includes(hira))) s = 40;
      if (latin) {
        const words = e.mLow.split(/[;,()\s/]+/);
        if (words.includes(q) || e.mLow.split(/\s*;\s*/).includes(q)) s = Math.max(s, 90);
        else if (q.length > 2 && e.mLow.includes(q)) s = Math.max(s, 30);
      }
      if (s) scored.push([s + (e.card ? 5 : 0) - e.w.length * 0.1, e]);
    }
    return scored.sort((a, b) => b[0] - a[0]).slice(0, 200).map((x) => x[1]);
  }

  let results = [], sel = 0;
  function renderResults() {
    results = search($('#q').value);
    sel = Math.min(sel, Math.max(0, results.length - 1));
    $('#qCount').textContent = `${results.length}${results.length === 200 ? '+' : ''} / ${DICT.length}`;
    $('#results').innerHTML = results.map((e, i) => `
      <li data-i="${i}" class="${i === sel ? 'sel' : ''}">
        <span class="rw">${esc(e.w)}</span>
        <span><span class="rm">${esc(e.m)}</span><br><span class="rr">${esc(e.r)} · ${esc(e.rm)}</span></span>
        <span class="src">${e.card ? '#' + e.card : 'sentence'}</span>
      </li>`).join('');
    $('#results').querySelectorAll('li').forEach((li) => li.addEventListener('click', () => { sel = +li.dataset.i; markSel(); }));
    renderEntry();
  }
  function markSel() {
    $('#results').querySelectorAll('li').forEach((li) => li.classList.toggle('sel', +li.dataset.i === sel));
    $('#results').querySelector('.sel')?.scrollIntoView({ block: 'nearest' });
    renderEntry();
  }
  function renderEntry() {
    const e = results[sel];
    const box = $('#entry');
    if (!e) { box.innerHTML = ''; return; }
    const exIds = [...new Set([...(e.card ? [e.card] : []), ...e.refs])].slice(0, 6);
    const exs = exIds.map((id) => byId.get(id)).filter((c) => c.ex);
    box.innerHTML = `
      <div class="w jp">${esc(e.w)}</div>
      <div class="jp" style="font-size:18px">${esc(e.r)} <span class="muted" style="font-size:14px">${esc(e.rm)}</span></div>
      <div class="meaning">${esc(e.m)}</div>
      ${e.pos ? `<span class="pos">${esc(e.pos)}</span>` : ''}
      ${e.card ? `<div style="margin-top:12px"><button class="link" data-study="${e.card}">Study card #${e.card} →</button></div>` : ''}
      ${exs.map((c) => `<div class="ex"><div class="ja">${sentenceHTML(c.ex)}</div><div class="rom">${esc(sentenceRomaji(c.ex))}</div><div class="tr">${esc(c.ex.en)}</div></div>`).join('')}`;
    box.querySelector('[data-study]')?.addEventListener('click', (ev) => {
      const id = +ev.target.dataset.study;
      setRange(id, id); showView('study'); startSession([id]);
    });
  }
  $('#q').addEventListener('input', () => { sel = 0; renderResults(); });
  $('#q').addEventListener('keydown', (e) => {
    if (e.key === 'ArrowDown') { e.preventDefault(); sel = Math.min(results.length - 1, sel + 1); markSel(); }
    if (e.key === 'ArrowUp') { e.preventDefault(); sel = Math.max(0, sel - 1); markSel(); }
    if (e.key === 'Enter' && results[sel]) speak(results[sel].w);
  });

  // ---------- views ----------
  let view = 'study';
  function showView(v) {
    view = v;
    document.querySelectorAll('.tab').forEach((t) => t.classList.toggle('active', t.dataset.view === v));
    $('#study').classList.toggle('hidden', v !== 'study');
    $('#dict').classList.toggle('hidden', v !== 'dict');
    if (v === 'dict') { renderResults(); $('#q').focus(); $('#q').select(); }
  }
  document.querySelectorAll('.tab').forEach((t) => t.addEventListener('click', () => showView(t.dataset.view)));
  $('#helpBtn').onclick = () => $('#help').showModal();

  // ---------- keyboard ----------
  document.addEventListener('keydown', (e) => {
    if (e.ctrlKey || e.metaKey || e.altKey) {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'z' && view === 'study') { e.preventDefault(); undo(); }
      return;
    }
    const typing = /^(INPUT|SELECT|TEXTAREA)$/.test(e.target.tagName) && e.target.type !== 'checkbox' && e.target.type !== 'range';
    if (e.key === 'Escape') {
      if ($('#help').open) return;
      if (typing) e.target.blur();
      if (view === 'dict') showView('study');
      return;
    }
    if (typing) return;
    if (e.key === '/') { e.preventDefault(); showView('dict'); return; }
    if (e.key === '?') { $('#help').showModal(); return; }
    if (view !== 'study') return;
    const k = e.key.length === 1 ? e.key.toLowerCase() : e.key;
    const act = {
      ' ': flip, Enter: flip, ArrowUp: flip, ArrowDown: flip,
      ArrowRight: () => grade(true), 2: () => grade(true), l: () => grade(true),
      ArrowLeft: () => grade(false), 1: () => grade(false), h: () => grade(false),
      z: undo, Backspace: undo,
      p: () => speakCurrent(e.shiftKey),
      f: () => toggle('furi'), r: () => toggle('rom'),
      d: () => { const o = ['jp', 'en', 'mix']; setDir(o[(o.indexOf(settings.dir) + 1) % 3]); flash({ jp: 'JP → EN', en: 'EN → JP', mix: 'Mixed' }[settings.dir]); },
      n: () => startSession(), m: practiceMissed,
      '[': () => setRange(settings.from - 1, settings.to, 'from'), ']': () => setRange(settings.from + 1, settings.to, 'from'),
      '{': () => setRange(settings.from, settings.to - 1, 'to'), '}': () => setRange(settings.from, settings.to + 1, 'to'),
    }[k];
    if (act) { e.preventDefault(); if (document.activeElement?.tagName === 'BUTTON') document.activeElement.blur(); act(); }
  });

  // ---------- init ----------
  setRange(settings.from, settings.to);
  document.querySelectorAll('#dirSeg button').forEach((b) => b.classList.toggle('on', b.dataset.dir === settings.dir));
  if (!session) startSession(); else render();
})();

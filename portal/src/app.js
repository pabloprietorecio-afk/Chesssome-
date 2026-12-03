// A Chess Way · portal. Tableros de «¿Qué jugarías?» y visor de partidas históricas.
// Las posiciones, las jugadas legales y sus valoraciones vienen ya comprobadas (tools/verificar_partidas.py).
(() => {
  const DATA = JSON.parse(document.getElementById('acw-data').textContent);
  const T = DATA.t;
  const LANG = T.lang;

  // ------------------------------------------------------------ piezas: el juego «Simple» de la app (godot/sets/simple)
  const ASSETS = DATA.assets;
  const img = (p) => `${ASSETS}piezas/${p.c}${p.t}.webp`;
  const STILL = window.matchMedia('(prefers-reduced-motion: reduce)');
  const MOVE_MS = 320;
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const NAMES = T.pieces || (LANG === 'es' ? { p: 'peón', n: 'caballo', b: 'alfil', r: 'torre', q: 'dama', k: 'rey' } : { p: 'pawn', n: 'knight', b: 'bishop', r: 'rook', q: 'queen', k: 'king' });
  const COLOR = T.colors || (LANG === 'es' ? { w: 'blanco', b: 'negro' } : { w: 'white', b: 'black' });

  // Notación: en español, R D T A C.
  const ES = { K: 'R', Q: 'D', R: 'T', B: 'A', N: 'C' };
  const san = (s) => (LANG === 'es' ? s.replace(/^[KQRBN]/, (c) => ES[c]).replace(/=([QRBN])/, (m, c) => '=' + ES[c]) : s).replace('O-O-O', '0-0-0').replace('O-O', '0-0');

  const FILES = 'abcdefgh';
  function parseFen(fen) {
    const rows = fen.split(' ')[0].split('/');
    const board = {};
    rows.forEach((row, r) => {
      let f = 0;
      for (const ch of row) {
        if (/\d/.test(ch)) f += +ch;
        else { board[FILES[f] + (8 - r)] = { t: ch.toLowerCase(), c: ch === ch.toUpperCase() ? 'w' : 'b' }; f++; }
      }
    });
    return board;
  }

  // ------------------------------------------------------------ tablero
  class Board {
    // flip: el tablero se ve desde el lado de las negras. onMiss(desde, hasta): el jugador ha intentado una jugada
    // que no es legal (sirve para explicar por qué no se puede, p. ej. un enroque).
    constructor(el, { onMove, onMiss, flip = false } = {}) {
      this.el = el; this.onMove = onMove; this.onMiss = onMiss; this.flip = flip; this.sel = null; this.legal = null; this.marks = {}; this.arrow = null;
      this.el.classList.add('acw-board');
      this.el.setAttribute('role', 'grid');
      this.cells = {};
      const ranks = flip ? [1, 2, 3, 4, 5, 6, 7, 8] : [8, 7, 6, 5, 4, 3, 2, 1];
      const files = flip ? [7, 6, 5, 4, 3, 2, 1, 0] : [0, 1, 2, 3, 4, 5, 6, 7];
      for (const r of ranks) for (const f of files) {
        const sq = FILES[f] + r;
        const b = document.createElement('button');
        b.type = 'button';
        b.className = 'sq ' + ((f + r) % 2 ? 'light' : 'dark');
        b.dataset.sq = sq;
        if (f === files[0]) b.insertAdjacentHTML('beforeend', `<span class="coord rank">${r}</span>`);
        if (r === ranks[7]) b.insertAdjacentHTML('beforeend', `<span class="coord file">${FILES[f]}</span>`);
        b.addEventListener('click', () => this.tap(sq));
        this.el.appendChild(b);
        this.cells[sq] = b;
      }
      this.svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
      this.svg.setAttribute('viewBox', '0 0 800 800');
      this.svg.classList.add('arrows');
      this.el.appendChild(this.svg);
      this.layer = document.createElement('div');
      this.layer.className = 'glide';
      this.el.appendChild(this.layer);
    }
    // Columna y fila (0-7, desde arriba a la izquierda) en que se dibuja una casilla.
    xy(sq) {
      const f = FILES.indexOf(sq[0]), r = +sq[1];
      return this.flip ? [7 - f, r - 1] : [f, 8 - r];
    }
    set(fen, { last = null, legal = null } = {}) {
      this.pos = parseFen(fen); this.legal = legal; this.sel = null; this.last = last; this.arrow = null; this.draw();
    }
    // Pasa a la posición `fen` deslizando la pieza de la jugada `uci` (y la torre si es un enroque). Con `back`, la
    // jugada se deshace: la pieza vuelve de la casilla de llegada a la de salida.
    async play(uci, fen, { back = false, legal = null, last } = {}) {
      const before = this.pos;
      const from = uci.slice(0, 2), to = uci.slice(2, 4);
      const moves = back ? [[to, from]] : [[from, to]];
      const mover = before[back ? to : from];
      if (mover?.t === 'k' && Math.abs(FILES.indexOf(from[0]) - FILES.indexOf(to[0])) === 2) {
        const r = from[1], kside = to[0] === 'g';
        const rf = (kside ? 'h' : 'a') + r, rt = (kside ? 'f' : 'd') + r;
        moves.push(back ? [rt, rf] : [rf, rt]);
      }
      const gone = !back && before[to] ? { sq: to, p: before[to] } : null;
      this.set(fen, { last: last === undefined ? uci : last, legal });
      if (STILL.matches || !this.el.isConnected) return;
      await this.slide(moves, gone);
    }
    slide(moves, gone) {
      const layer = this.layer;
      const at = (sq) => this.xy(sq).map((v) => v * 100);
      const ghosts = [];
      if (gone) {
        const g = document.createElement('img');
        g.src = img(gone.p); g.className = 'ghost gone'; g.alt = '';
        const [x, y] = at(gone.sq); g.style.transform = `translate(${x}%, ${y}%)`;
        layer.appendChild(g); ghosts.push(g);
      }
      for (const [a, b] of moves) {
        const p = this.pos[b]; if (!p) continue;
        this.cells[b].querySelector('.pc')?.classList.add('hidden');
        const g = document.createElement('img');
        g.src = img(p); g.className = 'ghost'; g.alt = '';
        const [x, y] = at(a); g.style.transform = `translate(${x}%, ${y}%)`;
        layer.appendChild(g); ghosts.push(g);
        g.dataset.to = b;
      }
      return new Promise((resolve) => {
        requestAnimationFrame(() => requestAnimationFrame(() => {
          for (const g of ghosts) {
            if (g.classList.contains('gone')) { g.classList.add('out'); continue; }
            const [x, y] = at(g.dataset.to);
            g.style.transform = `translate(${x}%, ${y}%)`;
          }
          setTimeout(() => {
            for (const g of ghosts) { if (g.dataset.to) this.cells[g.dataset.to].querySelector('.pc')?.classList.remove('hidden'); g.remove(); }
            resolve();
          }, MOVE_MS + 30);
        }));
      });
    }
    draw() {
      for (const [sq, b] of Object.entries(this.cells)) {
        b.querySelector('.pc')?.remove();
        const p = this.pos[sq];
        b.classList.toggle('last', !!this.last && (this.last.slice(0, 2) === sq || this.last.slice(2, 4) === sq));
        b.classList.toggle('sel', this.sel === sq);
        const targets = this.sel && this.legal ? Object.keys(this.legal).filter((u) => u.startsWith(this.sel)).map((u) => u.slice(2, 4)) : [];
        b.classList.toggle('target', targets.includes(sq));
        b.classList.toggle('playable', !!this.legal);
        const label = p ? `${sq}, ${NAMES[p.t]} ${COLOR[p.c]}` : sq;
        b.setAttribute('aria-label', label);
        if (p) b.insertAdjacentHTML('afterbegin', `<img class="pc" src="${img(p)}" alt="" draggable="false">`);
      }
      this.svg.innerHTML = '';
      if (this.arrow) {
        const c = (sq) => this.xy(sq).map((v) => v * 100 + 50);
        const [x1, y1] = c(this.arrow.slice(0, 2)), [x2, y2] = c(this.arrow.slice(2, 4));
        const a = Math.atan2(y2 - y1, x2 - x1), ex = x2 - Math.cos(a) * 28, ey = y2 - Math.sin(a) * 28;
        const h = (d) => `${ex + Math.cos(a + d) * -34},${ey + Math.sin(a + d) * -34}`;
        this.svg.innerHTML = `<line x1="${x1}" y1="${y1}" x2="${ex}" y2="${ey}" /><polygon points="${x2},${y2} ${h(0.5)} ${h(-0.5)}" />`;
      }
    }
    tap(sq) {
      if (!this.legal) return;
      const p = this.pos[sq];
      if (this.sel && this.sel !== sq) {
        const uci = Object.keys(this.legal).find((u) => u.startsWith(this.sel + sq));
        if (uci) { this.sel = null; this.draw(); this.onMove?.(uci); return; }
        if (this.onMiss && !(p && Object.keys(this.legal).some((u) => u.startsWith(sq)))) this.onMiss(this.sel, sq);
      }
      this.sel = p && Object.keys(this.legal).some((u) => u.startsWith(sq)) ? (this.sel === sq ? null : sq) : null;
      this.draw();
    }
  }

  // ------------------------------------------------------------ un momento «¿Qué jugarías?»
  function judge(ask, uci, who) {
    const mv = ask.legal[uci];
    if (!mv) return { ok: false, text: T.fb_illegal };
    const best = ask.engine[0];
    if (mv.san === ask.played) return { ok: true, text: T.fb_played.replace('{who}', who) };
    const fill = (s) => s.replace('{mv}', san(mv.san)).replace('{n}', mv.mate);
    if (mv.mate != null && mv.mate > 0) return { ok: false, text: fill(T.fb_mate_too) };
    if (best.mate != null || (mv.cp ?? 0) >= 150) return { ok: false, text: fill(T.fb_better) };
    if ((mv.cp ?? 0) >= -50) return { ok: false, text: fill(T.fb_even) };
    return { ok: false, text: fill(T.fb_bad) };
  }

  function moment(root, game, askIndex, { onDone } = {}) {
    const ask = game.asks[askIndex];
    const ply = game.plies[ask.ply];
    const who = game.ply_owner[ask.ply];
    const boardEl = root.querySelector('.acw-board-host');
    const note = root.querySelector('.note');
    const actions = root.querySelector('.actions');
    const board = new Board(boardEl, {
      onMove: (uci) => {
        const r = judge(ask, uci, who);
        note.className = 'note ' + (r.ok ? 'good' : 'bad');
        if (r.ok) { reveal(r.text); return; }
        note.textContent = r.text;
        board.arrow = null; board.draw();
      },
    });
    const prev = ask.ply > 0 ? game.plies[ask.ply - 1].uci : null;
    let run = 0;
    const reset = () => { run++; board.set(ply.fen, { last: prev, legal: ask.legal }); note.className = 'note'; note.textContent = T.board_hint; draw(false); };
    const fenAfter = (i) => (i + 1 < game.plies.length ? game.plies[i + 1].fen : game.final_fen);
    const reveal = async (head) => {
      const me = ++run;
      note.className = 'note good';
      note.innerHTML = '';
      if (head) note.insertAdjacentHTML('beforeend', `<strong>${head}</strong> `);
      note.insertAdjacentText('beforeend', game.text.asks[String(ask.ply)]);
      draw(true);
      onDone?.();
      // La jugada y lo que sigue en la partida, hasta el siguiente momento clave o el final.
      const stop = game.asks.find((a) => a.ply > ask.ply)?.ply ?? game.plies.length;
      for (let i = ask.ply; i < stop && i < ask.ply + 5; i++) {
        if (i > ask.ply) { await wait(700); if (me !== run) return; }
        await board.play(game.plies[i].uci, fenAfter(i));
        if (me !== run) return;
      }
    };
    const draw = (solved) => {
      actions.innerHTML = '';
      const add = (label, fn, cls = '') => { const b = document.createElement('button'); b.type = 'button'; b.className = 'btn ' + cls; b.textContent = label; b.addEventListener('click', fn); actions.appendChild(b); };
      if (!solved) add(T.show, () => reveal(''), 'quiet');
      else add(T.retry, reset, 'quiet');
    };
    reset();
    return { board, reset };
  }

  // ------------------------------------------------------------ portada: la Ópera
  const hero = document.getElementById('hero-board');
  if (hero) {
    const g = DATA.games.find((x) => x.id === 'opera-1858');
    moment(hero, g, 0);
  }

  // ------------------------------------------------------------ partidas históricas
  const viewer = document.getElementById('games');
  if (viewer) {
    const tabs = viewer.querySelector('.tabs');
    const panel = viewer.querySelector('.game');
    const head = panel.querySelector('.game-head');
    const boardEl = panel.querySelector('.acw-board-host');
    const note = panel.querySelector('.note');
    const actions = panel.querySelector('.actions');
    const moves = panel.querySelector('.moves');
    let game, ply, solved, board;

    board = new Board(boardEl, {
      onMove: (uci) => {
        const ask = game.asks.find((a) => a.ply === ply);
        const r = judge(ask, uci, game.ply_owner[ply]);
        if (r.ok) { solve(r.text); return; }
        note.className = 'note bad'; note.textContent = r.text;
      },
    });

    const askAt = (p) => game.asks.find((a) => a.ply === p);
    function solve(headText) {
      solved.add(ply);
      ply += 1; show({ uci: game.plies[ply - 1].uci });
      note.className = 'note good'; note.innerHTML = '';
      if (headText) note.insertAdjacentHTML('beforeend', `<strong>${headText}</strong> `);
      note.insertAdjacentText('beforeend', game.text.asks[String(ply - 1)]);
    }
    function show(anim) {
      const ask = askAt(ply);
      const waiting = ask && !solved.has(ply);
      const fen = ply < game.plies.length ? game.plies[ply].fen : game.final_fen;
      const opts = { last: ply > 0 ? game.plies[ply - 1].uci : null, legal: waiting ? ask.legal : null };
      if (anim) board.play(anim.uci, fen, { ...opts, back: !!anim.back });
      else board.set(fen, opts);
      note.className = 'note' + (waiting ? ' ask' : '');
      note.textContent = waiting ? `${T.what || (LANG === 'es' ? '¿Qué jugarías?' : 'What would you play?')} ${T.board_hint}` : (ply === 0 ? game.text.intro : '');
      // Jugadas: hasta la actual.
      moves.innerHTML = '';
      let pair = null;
      game.plies.forEach((p, i) => {
        if (i >= ply) return;
        if (i % 2 === 0) {
          pair = document.createElement('span'); pair.className = 'pair';
          pair.insertAdjacentHTML('beforeend', `<span class="num">${i / 2 + 1}.</span>`);
          moves.appendChild(pair);
        }
        const s = document.createElement('button');
        s.type = 'button'; s.className = 'mv' + (i === ply - 1 ? ' now' : '') + (askAt(i) ? ' key' : '');
        s.textContent = san(p.san);
        s.addEventListener('click', () => { ply = i + 1; show(); });
        pair.appendChild(s);
      });
      actions.innerHTML = '';
      const add = (label, fn, dis, cls = '') => { const b = document.createElement('button'); b.type = 'button'; b.className = 'btn ' + cls; b.textContent = label; b.disabled = dis; b.addEventListener('click', fn); actions.appendChild(b); };
      add(T.start, () => { ply = 0; show(); }, ply === 0, 'quiet');
      add(T.prev, () => { ply -= 1; show({ uci: game.plies[ply].uci, back: true }); }, ply === 0, 'quiet');
      if (waiting) add(T.show, () => solve(''), false);
      else add(T.fwd, () => { ply += 1; show({ uci: game.plies[ply - 1].uci }); }, ply >= game.plies.length);
      const nextAsk = game.asks.find((x) => x.ply > ply || (x.ply === ply && !waiting && !solved.has(x.ply)));
      if (nextAsk && !waiting) add(T.jump, () => { ply = nextAsk.ply; show(); }, false, 'go');
    }
    function open(id) {
      game = DATA.games.find((x) => x.id === id);
      ply = 0; solved = new Set();
      head.innerHTML = '';
      head.insertAdjacentHTML('beforeend', `<h3></h3><p class="sub"></p>`);
      head.querySelector('h3').textContent = game.text.title;
      head.querySelector('.sub').textContent = game.text.sub;
      tabs.querySelectorAll('button').forEach((b) => b.setAttribute('aria-selected', String(b.dataset.id === id)));
      panel.querySelector('.src').innerHTML = game.sources.map((u) => `<a href="${u}" rel="noopener" target="_blank">${new URL(u).hostname.replace('en.', '')}</a>`).join(' ');
      show();
    }
    DATA.games.forEach((g) => {
      const b = document.createElement('button');
      b.type = 'button'; b.role = 'tab'; b.dataset.id = g.id;
      b.innerHTML = `<span class="y">${g.year}</span><span class="t"></span>`;
      b.querySelector('.t').textContent = g.text.title;
      b.addEventListener('click', () => open(g.id));
      tabs.appendChild(b);
    });
    open(DATA.games[0].id);
  }

  // ------------------------------------------------------------ problemas (muestra de la app, Lichess CC0) y ejercicios
  // de las páginas de reglas (posiciones de ejemplo). Un ejercicio puede, además: no tener jugada previa del rival,
  // verse desde las negras (flip), admitir varias jugadas buenas (also, con su texto), explicar una jugada legal que
  // no vale (notes) o un intento ilegal (traps), y consistir solo en comprobar que algo no se puede (paso sin jugada).
  function puzzle(root, pz) {
    const boardEl = root.querySelector('.acw-board-host');
    const note = root.querySelector('.note');
    const actions = root.querySelector('.actions');
    const tx = pz.text;
    let step, run = 0, started = false;
    const say = (cls, html) => { note.className = 'note ' + cls; note.innerHTML = html; };
    const esc = (s) => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
    const buttons = (list) => {
      actions.innerHTML = '';
      for (const [label, fn, cls] of list) { const b = document.createElement('button'); b.type = 'button'; b.className = 'btn ' + (cls || ''); b.textContent = label; b.addEventListener('click', fn); actions.appendChild(b); }
    };
    function feedback(uci) {
      const s = pz.steps[step];
      const mv = s.legal[uci];
      const fill = (t) => t.replace('{mv}', san(mv.san)).replace('{n}', Math.abs(mv.mate ?? 0));
      if (s.notes && s.notes[uci]) return s.notes[uci];
      if (mv.stale) return fill(T.pz_stale);
      if (tx.no) return tx.no;
      if (mv.mate != null && mv.mate < 0) return fill(T.pz_mated);
      if (mv.mate != null && mv.mate > 0) return fill(T.pz_mate_too);
      if ((mv.cp ?? 0) >= 150) return fill(T.pz_better);
      if ((mv.cp ?? 0) >= -80) return fill(T.pz_even);
      return fill(T.pz_bad);
    }
    // Una jugada buena: se mueve, se explica y, si toca, contesta el rival.
    async function good(head, lead) {
      const me = ++run;
      const s = pz.steps[step];
      const last = step === pz.steps.length - 1;
      board.legal = null;
      say('good', `${head ? `<strong>${esc(head)}</strong> ` : ''}${lead ? esc(lead) + ' ' : ''}${esc(tx.steps[step])}`);
      buttons([]);
      // Primero la jugada del jugador, sola; después, la respuesta del rival.
      if (s.uci) { await board.play(s.uci, s.after); if (me !== run) return; }
      if (last && !s.reply) { buttons([[T.retry, reset, 'quiet']]); return; }
      await wait(650);
      if (me !== run) return;
      if (last) {   // la respuesta del rival cierra el ejercicio (por ejemplo, captura y el rey queda ahogado)
        await board.play(s.reply.uci, s.reply.after);
        if (me !== run) return;
        buttons([[T.retry, reset, 'quiet']]);
        return;
      }
      step += 1;
      await board.play(s.reply.uci, pz.steps[step].fen, { legal: pz.steps[step].legal });
      if (me !== run) return;
      note.insertAdjacentHTML('beforeend', ` ${esc(replyTx.replace('{mv}', san(s.reply.san)))} ${esc(T.pz_again)}`);
      buttons([[T.show, () => good(''), 'quiet'], [T.retry, reset, 'quiet']]);
    }
    // Otra jugada que también da mate en el acto (solo en el último paso): vale igual que la de la solución.
    async function other(uci) {
      const s = pz.steps[step], a = s.also[uci];
      // Si no es el último paso, se da por buena y el ejercicio sigue por la jugada principal.
      if (step < pz.steps.length - 1) { good(T.pz_ok, `${a.text || ''} ${(T.pz_main || '').replace('{mv}', san(s.san))}`.trim()); return; }
      const me = ++run;
      board.legal = null;
      say('good', `<strong>${esc(T.pz_done)}</strong> ${esc(a.text || (T.pz_also || '{mv}').replace('{mv}', san(a.san).replace('#', '')))}`);
      buttons([]);
      await board.play(uci, a.after);
      if (me !== run) return;
      buttons([[T.retry, reset, 'quiet']]);
    }
    const replyTx = pz.solver === 'b' ? T.pz_reply_w || T.pz_reply : T.pz_reply;
    const board = new Board(boardEl, {
      flip: !!pz.flip,
      onMiss: (from, to) => {
        const s = pz.steps[step];
        const t = s.traps && s.traps[from + to];
        if (!t) return;
        // Si el ejercicio era justo comprobar que eso no se puede, con la explicación queda resuelto.
        if (!s.uci) { run++; board.legal = null; say('ask', esc(t)); buttons([[T.retry, reset, 'quiet']]); } else say('bad', esc(t));
      },
      onMove: (uci) => {
        const s = pz.steps[step];
        if (uci === s.uci) {
          good(step === pz.steps.length - 1 ? T.pz_done : T.pz_ok);
          return;
        }
        if (s.also && s.also[uci]) { other(uci); return; }
        say('bad', esc(feedback(uci)));
      },
    });
    async function reset() {
      const me = ++run;
      step = 0;
      const hint = ` <span class="hint">${esc(T.board_hint)}</span>`;
      buttons([[T.show, () => good(''), 'quiet']]);
      if (!pz.pre) { board.set(pz.start, { last: null, legal: pz.steps[0].legal }); say('', esc(tx.q) + hint); return; }
      board.set(pz.pre.fen, { last: null });
      say('', esc(tx.q));
      await wait(started ? 250 : 600); started = true;
      if (me !== run) return;
      await board.play(pz.pre.uci, pz.start, { legal: pz.steps[0].legal });
      if (me !== run) return;
      note.insertAdjacentHTML('beforeend', hint);
    }
    // La jugada previa del rival se ve al llegar al problema, no al cargar la página.
    board.set(pz.pre ? pz.pre.fen : pz.start, { last: null });
    say('', esc(tx.q));
    if (!pz.pre) { reset(); return; }   // sin jugada previa no hay nada que esperar a enseñar
    const io = new IntersectionObserver((es) => { if (es.some((e) => e.isIntersecting)) { io.disconnect(); reset(); } }, { threshold: 0.5 });
    io.observe(boardEl);
  }
  // ------------------------------------------------------------ tableros de las lecciones (reglas y mates famosos)
  const tools = (root) => {
    const note = root.querySelector('.note'), actions = root.querySelector('.actions');
    const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
    return {
      esc,
      say: (cls, html) => { note.className = 'note ' + cls; note.innerHTML = html; },
      buttons: (list) => {
        actions.innerHTML = '';
        for (const [label, fn, cls, off] of list) { const b = document.createElement('button'); b.type = 'button'; b.className = 'btn ' + (cls || ''); b.textContent = label; b.disabled = !!off; b.addEventListener('click', fn); actions.appendChild(b); }
      },
    };
  };
  // Una secuencia de jugadas que se recorre adelante y atrás, con una frase por jugada.
  function stepper(root, st) {
    const { esc, say, buttons } = tools(root);
    const board = new Board(root.querySelector('.acw-board-host'), { flip: !!st.flip });
    const n = st.plies.length;
    let i = 0;   // jugadas ya hechas
    const fen = (k) => (k === 0 ? st.start : st.plies[k - 1].after);
    const last = (k) => (k > 0 ? st.plies[k - 1].uci : null);
    function show(how) {
      if (how === 'fwd') board.play(st.plies[i - 1].uci, fen(i));
      else if (how === 'back') board.play(st.plies[i].uci, fen(i), { back: true, last: last(i) });
      else board.set(fen(i), { last: last(i) });
      if (i === 0) say('', esc(st.text.intro));
      else { const p = st.plies[i - 1]; say(i === n && st.end ? 'good' : 'ask', `<strong>${esc(p.n)} ${esc(san(p.san))}</strong> ${esc(st.text.plies[i - 1])}`); }
      buttons([[T.start, () => { i = 0; show(); }, 'quiet', i === 0], [T.prev, () => { i -= 1; show('back'); }, 'quiet', i === 0],
        [T.fwd, () => { i += 1; show('fwd'); }, '', i === n]]);
    }
    show();
  }
  // Una pieza y las casillas a las que puede ir. Sola en el tablero (lone) se pasea: cada jugada enseña las nuevas
  // casillas. En una posición fija solo se prueba una jugada y se vuelve atrás.
  function explorer(root, ex) {
    const { esc, say, buttons } = tools(root);
    const tx = ex.text;
    if (ex.lone) {
      const sym = ex.piece.toUpperCase();
      const place = (sq) => {
        const f = FILES.indexOf(sq[0]), r = +sq[1];
        const rows = [];
        for (let y = 8; y >= 1; y--) rows.push(y === r ? (f || '') + sym + (7 - f || '') : '8');
        return rows.join('/');
      };
      const legal = (sq) => { const o = {}, t = ex.moves[sq]; for (let k = 0; k < t.length; k += 2) o[sq + t.slice(k, k + 2)] = {}; return o; };
      const board = new Board(root.querySelector('.acw-board-host'), { onMove: (uci) => put(uci.slice(2, 4), uci) });
      const put = async (sq, uci) => {
        const l = legal(sq);
        if (uci) await board.play(uci, place(sq), { legal: l, last: null }); else board.set(place(sq), { legal: l });
        board.sel = sq; board.draw();
        say('', `${esc(tx.note)} <span class="hint">${esc(T.ex_from.replace('{sq}', sq).replace('{n}', ex.moves[sq].length / 2))}</span>`);
      };
      put(ex.start);
      return;
    }
    const legal = {};
    for (const m of Object.values(ex.moves)) legal[m.uci] = { san: m.san };
    const board = new Board(root.querySelector('.acw-board-host'), {
      flip: !!ex.flip,
      onMove: async (uci) => {
        const to = Object.keys(ex.moves).find((k) => ex.moves[k].uci === uci), m = ex.moves[to];
        board.legal = null;
        say('good', `<strong>${esc(san(m.san))}</strong> ${esc((tx.to && tx.to[to]) || '')}`);
        buttons([[T.ex_back, start, 'quiet']]);
        await board.play(uci, m.after);
      },
    });
    function start() { board.set(ex.fen, { legal }); board.sel = ex.sel; board.draw(); say('', esc(tx.note)); buttons([]); }
    start();
  }
  document.querySelectorAll('.puzzle').forEach((el) => {
    const kind = el.dataset.kind;
    if (!kind) { puzzle(el, DATA.puzzles.find((p) => p.id === el.dataset.id)); return; }
    const d = DATA.boards.find((b) => b.id === el.dataset.id);
    if (kind === 'drill') puzzle(el, d);
    else if (kind === 'stepper') stepper(el, d);
    else if (kind === 'explorer') explorer(el, d);
    else new Board(el.querySelector('.acw-board-host'), { flip: !!d.flip }).set(d.fen);
  });
  // Menú desplegable en el móvil.
  const top = document.querySelector('.top');
  const btn = document.querySelector('.menu-btn');
  if (top && btn) {
    const set = (open) => { top.classList.toggle('open', open); btn.setAttribute('aria-expanded', String(open)); };
    btn.addEventListener('click', () => set(!top.classList.contains('open')));
    top.querySelectorAll('nav a').forEach((a) => a.addEventListener('click', () => set(false)));
    document.addEventListener('keydown', (e) => { if (e.key === 'Escape') set(false); });
  }
})();

/* Tutor IA video: language buttons swap the narrated video and its subtitles */
(function () {
  var fig = document.querySelector('.tutor-video');
  if (!fig) return;
  var video = fig.querySelector('video');
  var base = fig.getAttribute('data-base');
  var buttons = fig.querySelectorAll('[data-lang]');
  function file(code) { return code === 'es' ? 'tutor-ia.mp4' : 'tutor-ia.' + code + '.mp4'; }
  function choose(btn) {
    var code = btn.getAttribute('data-lang');
    if (code === fig.getAttribute('data-lang')) return;
    var t = video.currentTime || 0, playing = !video.paused && !video.ended;
    var old = video.querySelector('track');
    var showing = old && old.track && old.track.mode === 'showing';
    if (old) old.remove();
    var tr = document.createElement('track');
    tr.kind = 'subtitles'; tr.srclang = code; tr.label = btn.textContent;
    tr.src = base + 'tutor-ia.' + code + '.vtt';
    video.appendChild(tr);
    if (showing) tr.track.mode = 'showing';
    video.src = base + file(code);
    if (t > 0) {
      video.preload = 'auto';
      video.addEventListener('loadedmetadata', function once() {
        video.removeEventListener('loadedmetadata', once);
        try { video.currentTime = t; } catch (e) {}
      });
    }
    if (playing) { var pr = video.play(); if (pr && pr.catch) pr.catch(function () {}); }
    else if (t > 0) video.load();
    fig.setAttribute('data-lang', code);
    for (var i = 0; i < buttons.length; i++) buttons[i].setAttribute('aria-pressed', buttons[i] === btn ? 'true' : 'false');
  }
  for (var i = 0; i < buttons.length; i++) buttons[i].addEventListener('click', function () { choose(this); });
})();

/* Hero "watch" button: scroll to the tutor video and start it */
(function () {
  var btn = document.querySelector('[data-play]');
  var video = document.querySelector('#tutor video');
  if (!btn || !video) return;
  btn.addEventListener('click', function () {
    var pr = video.play(); if (pr && pr.catch) pr.catch(function () {});
  });
})();

/* Elección de idioma: la primera visita (sin elección guardada) abre el selector, con el idioma del navegador
   marcado; el botón 🌐 de la cabecera lo abre cuando se quiera. La elección se guarda en este navegador. */
(function () {
  var LANGS = [['es', 'Español'], ['en', 'English'], ['fr', 'Français'], ['it', 'Italiano'], ['pt', 'Português'],
    ['de', 'Deutsch'], ['ru', 'Русский'], ['ja', '日本語'], ['hi', 'हिन्दी'], ['id', 'Bahasa Indonesia']];
  var KEY = 'acw-lang';
  var data = document.getElementById('acw-data');
  if (!data) return;
  var T = JSON.parse(data.textContent).t;
  var here = T.lang;
  function get() { try { return localStorage.getItem(KEY); } catch (e) { return null; } }
  function set(v) { try { localStorage.setItem(KEY, v); } catch (e) {} }
  function href(code) { return code === 'es' ? '/' : '/' + code + '/'; }
  function guess() {
    var list = navigator.languages || [navigator.language || ''];
    for (var i = 0; i < list.length; i++) {
      var c = String(list[i]).slice(0, 2).toLowerCase();
      for (var j = 0; j < LANGS.length; j++) if (LANGS[j][0] === c) return c;
    }
    return here;
  }
  var dlg = null, last = null;
  function close(keep) {
    if (!dlg) return;
    if (keep) set(here);
    dlg.remove(); dlg = null;
    document.removeEventListener('keydown', onKey);
    if (last) last.focus();
  }
  function onKey(e) { if (e.key === 'Escape') close(true); }
  function open(first) {
    if (dlg) return;
    last = document.activeElement;
    var mark = first ? guess() : here;
    dlg = document.createElement('div');
    dlg.className = 'lang-dlg';
    dlg.setAttribute('role', 'dialog'); dlg.setAttribute('aria-modal', 'true'); dlg.setAttribute('aria-labelledby', 'lang-dlg-h');
    var box = document.createElement('div'); box.className = 'lang-box';
    var h = document.createElement('h2'); h.id = 'lang-dlg-h'; h.textContent = '🌐 ' + (T.choose || 'Choose your language');
    var x = document.createElement('button'); x.type = 'button'; x.className = 'lang-x'; x.setAttribute('aria-label', '×'); x.textContent = '×';
    x.addEventListener('click', function () { close(true); });
    var grid = document.createElement('div'); grid.className = 'lang-grid';
    var focus = null;
    LANGS.forEach(function (l) {
      var a = document.createElement('a');
      a.href = href(l[0]); a.lang = l[0]; a.hreflang = l[0]; a.textContent = l[1];
      if (l[0] === mark) { a.className = 'on'; focus = a; }
      if (l[0] === here) a.setAttribute('aria-current', 'page');
      a.addEventListener('click', function (e) {
        set(l[0]);
        if (l[0] === here) { e.preventDefault(); close(false); }
      });
      grid.appendChild(a);
    });
    box.appendChild(x); box.appendChild(h); box.appendChild(grid); dlg.appendChild(box);
    dlg.addEventListener('click', function (e) { if (e.target === dlg) close(true); });
    document.addEventListener('keydown', onKey);
    document.body.appendChild(dlg);
    (focus || grid.firstChild).focus();
  }
  var pick = document.querySelectorAll('[data-lang-pick]');
  for (var i = 0; i < pick.length; i++) pick[i].addEventListener('click', function () { open(false); });
  // Primera visita: solo si no hay elección guardada y no viene un robot. Y solo en las portadas (las páginas con el
  // botón 🌐): en las páginas de contenido (temas tácticos) el selector tapaba el artículo al llegar desde un buscador
  // y sus opciones llevaban a la portada, no a la misma página en otro idioma.
  if (pick.length && !get() && !/bot|crawl|spider|lighthouse/i.test(navigator.userAgent)) open(true);
})();

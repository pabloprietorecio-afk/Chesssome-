// A Chess Way · portal. Tableros de «¿Qué jugarías?» y visor de partidas históricas.
// Las posiciones, las jugadas legales y sus valoraciones vienen ya comprobadas (tools/verificar_partidas.py).
(() => {
  const DATA = JSON.parse(document.getElementById('acw-data').textContent);
  const T = DATA.t;
  const LANG = T.lang;

  // ------------------------------------------------------------ piezas (diseño propio, src/ui/pieces.tsx)
  const INK = { w: { f: '#fbf7ee', s: '#2b2540', d: '#2b2540' }, b: { f: '#2f2a3d', s: '#120f1c', d: '#d8d0e8' } };
  const base = (k) => `<path d="M27 76h46a3 3 0 0 1 3 3v6a3 3 0 0 1-3 3H27a3 3 0 0 1-3-3v-6a3 3 0 0 1 3-3z" fill="${k.f}" stroke="${k.s}" stroke-width="3"/>`;
  const P = (d, k, w = 3) => `<path d="${d}" fill="${k.f}" stroke="${k.s}" stroke-width="${w}" stroke-linejoin="round"/>`;
  const L = (d, k, w = 2.5) => `<path d="${d}" fill="none" stroke="${k.d}" stroke-width="${w}" stroke-linecap="round"/>`;
  const C = (x, y, r, k, w = 3) => `<circle cx="${x}" cy="${y}" r="${r}" fill="${k.f}" stroke="${k.s}" stroke-width="${w}"/>`;
  const SHAPES = {
    p: (k) => P('M41 52h18c-1 9 2 16 9 24H32c7-8 10-15 9-24z', k) + P('M37 52c0-4 6-7 13-7s13 3 13 7z', k) + C(50, 33, 11.5, k) + base(k),
    r: (k) => P('M30 18h9v7h6v-7h10v7h6v-7h9v20H30z', k) + P('M35 38h30l-3 30H38z', k) + P('M31 68h38v8H31z', k) + L('M38 46h24', k) + base(k),
    n: (k) => P('M69 76H31c1-9 6-15 14-21l4-4c-4 0-9 1-13 4-4 3-9 2-11-2-2-5 1-9 6-13 6-5 9-11 11-18l2-8 6 6c9-1 18 3 23 12 7 12 6 30-4 44z', k)
      + `<circle cx="43" cy="33" r="2.8" fill="${k.d}"/>` + L('M57 26c6 6 9 15 8 26', k) + L('M27 46l4-1', k) + base(k),
    b: (k) => C(50, 14, 4.5, k) + P('M50 19c11 9 15 21 9 32H41c-6-11-2-23 9-32z', k) + L('M55 28l-9 11', k) + P('M40 51h20v6H40z', k) + P('M42 57h16c0 8 3 14 9 19H33c6-5 9-11 9-19z', k) + base(k),
    q: (k) => P('M32 64L25 34l11 15 3-23 9 21 2-25 2 25 9-21 3 23 11-15-7 30z', k) + [[25, 32], [39, 24], [50, 19], [61, 24], [75, 32]].map(([x, y]) => C(x, y, 4, k, 2.5)).join('')
      + P('M32 64h36l2 12H30z', k) + L('M35 70h30', k) + base(k),
    k: (k) => P('M47 7h6v7h7v6h-7v8h-6v-8h-7v-6h7z', k, 2.5) + P('M50 30c-14 0-24 6-22 16 1 6 5 11 8 18h28c3-7 7-12 8-18 2-10-8-16-22-16z', k) + L('M50 31v32', k) + P('M36 64h28l3 12H33z', k) + base(k),
  };
  const NAMES = LANG === 'es' ? { p: 'peón', n: 'caballo', b: 'alfil', r: 'torre', q: 'dama', k: 'rey' } : { p: 'pawn', n: 'knight', b: 'bishop', r: 'rook', q: 'queen', k: 'king' };
  const COLOR = LANG === 'es' ? { w: 'blanco', b: 'negro' } : { w: 'white', b: 'black' };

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
    constructor(el, { onMove } = {}) {
      this.el = el; this.onMove = onMove; this.sel = null; this.legal = null; this.marks = {}; this.arrow = null;
      this.el.classList.add('acw-board');
      this.el.setAttribute('role', 'grid');
      this.cells = {};
      for (let r = 8; r >= 1; r--) for (let f = 0; f < 8; f++) {
        const sq = FILES[f] + r;
        const b = document.createElement('button');
        b.type = 'button';
        b.className = 'sq ' + ((f + r) % 2 ? 'light' : 'dark');
        b.dataset.sq = sq;
        if (f === 0) b.insertAdjacentHTML('beforeend', `<span class="coord rank">${r}</span>`);
        if (r === 1) b.insertAdjacentHTML('beforeend', `<span class="coord file">${FILES[f]}</span>`);
        b.addEventListener('click', () => this.tap(sq));
        this.el.appendChild(b);
        this.cells[sq] = b;
      }
      this.svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
      this.svg.setAttribute('viewBox', '0 0 800 800');
      this.svg.classList.add('arrows');
      this.el.appendChild(this.svg);
    }
    set(fen, { last = null, legal = null } = {}) {
      this.pos = parseFen(fen); this.legal = legal; this.sel = null; this.last = last; this.arrow = null; this.draw();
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
        if (p) b.insertAdjacentHTML('afterbegin', `<svg class="pc" viewBox="0 0 100 100" aria-hidden="true">${SHAPES[p.t](INK[p.c])}</svg>`);
      }
      this.svg.innerHTML = '';
      if (this.arrow) {
        const c = (sq) => [FILES.indexOf(sq[0]) * 100 + 50, (8 - +sq[1]) * 100 + 50];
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
    const reset = () => { board.set(ply.fen, { last: prev, legal: ask.legal }); note.className = 'note'; note.textContent = T.board_hint; draw(false); };
    const reveal = (head) => {
      board.set(ply.fen, { last: prev });
      board.arrow = ply.uci; board.draw();
      note.className = 'note good';
      note.innerHTML = '';
      if (head) note.insertAdjacentHTML('beforeend', `<strong>${head}</strong> `);
      note.insertAdjacentText('beforeend', game.text.asks[String(ask.ply)]);
      draw(true);
      onDone?.();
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
      ply += 1; show();
      board.arrow = game.plies[ply - 1].uci; board.draw();
      note.className = 'note good'; note.innerHTML = '';
      if (headText) note.insertAdjacentHTML('beforeend', `<strong>${headText}</strong> `);
      note.insertAdjacentText('beforeend', game.text.asks[String(ply - 1)]);
    }
    function show() {
      const ask = askAt(ply);
      const waiting = ask && !solved.has(ply);
      const fen = ply < game.plies.length ? game.plies[ply].fen : game.final_fen;
      board.set(fen, { last: ply > 0 ? game.plies[ply - 1].uci : null, legal: waiting ? ask.legal : null });
      note.className = 'note' + (waiting ? ' ask' : '');
      note.textContent = waiting ? `${LANG === 'es' ? '¿Qué jugarías?' : 'What would you play?'} ${T.board_hint}` : (ply === 0 ? game.text.intro : '');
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
      add(T.prev, () => { ply -= 1; show(); }, ply === 0, 'quiet');
      if (waiting) add(T.show, () => solve(''), false);
      else add(T.fwd, () => { ply += 1; show(); }, ply >= game.plies.length);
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
})();

// Prueba de las reglas de la base de datos (firebase/database.rules.json) contra el emulador de Firebase.
// Uso (desde firebase/test): npm ci && npx firebase emulators:exec --only database --project demo-chess "node --test"
// Lo lanza el CI (trabajo «Reglas de Firebase»): las reglas solo se publican si esto pasa.
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { ref, set, update, get, remove, push, serverTimestamp, query, orderByValue, orderByChild, startAt, endAt, limitToFirst } from 'firebase/database';

import { cleanChat } from '../../chat-worker/src/chat-cleanup.js';

let env;
const db = (uid) => env.authenticatedContext(uid).database();
const ts = () => serverTimestamp();

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-chess',
    database: { rules: readFileSync(new URL('../database.rules.json', import.meta.url), 'utf8'), host: '127.0.0.1', port: 9000 },
  });
});

after(async () => {
  await env.cleanup();
});

/** Partida g de A (creador) con B dentro y, si `listo`, ya empezada. */
async function game(g, rhythm = '5+3', listo = true) {
  await assertSucceeds(update(ref(db('a'), 'partidas/' + g), { creador: 'a', ritmo: rhythm }));
  await assertSucceeds(update(ref(db('b'), 'partidas/' + g), { rival: 'b', unidoEn: ts() }));
  if (listo) await assertSucceeds(set(ref(db('a'), `partidas/${g}/listo`), ts()));
}

test('espera: abrir un espacio con un ritmo válido', async () => {
  await env.clearDatabase();
  await assertSucceeds(update(ref(db('a'), 'espera/g1'), { creador: 'a', latido: ts(), ritmo: '5+3' }));
  await assertSucceeds(update(ref(db('a'), 'espera/g2'), { creador: 'a', latido: ts(), ritmo: '0+0' }));
  await assertSucceeds(update(ref(db('a'), 'espera/g3'), { creador: 'a', latido: ts(), ritmo: '180+60' }));
  // War Chess: los mismos ritmos con una «w» delante (espacios aparte).
  await assertSucceeds(update(ref(db('a'), 'espera/w1'), { creador: 'a', latido: ts(), ritmo: 'w5+3' }));
  await assertSucceeds(update(ref(db('a'), 'espera/w2'), { creador: 'a', latido: ts(), ritmo: 'w0+0' }));
  for (const bad of ['0+3', '181+0', '5+61', '05+3', '5', 'x', 'ww5+3', 'W5+3', 'x5+3', 'w', 'w0+3', '5+3w']) {
    await assertFails(update(ref(db('a'), 'espera/m' + bad.replace(/\W/g, '')), { creador: 'a', latido: ts(), ritmo: bad }));
  }
  await assertFails(update(ref(db('a'), 'espera/g4'), { creador: 'b', latido: ts(), ritmo: '5+3' }));
  await assertFails(update(ref(db('b'), 'espera/g1'), { latido: ts() }));
  await assertSucceeds(update(ref(db('a'), 'espera/g1'), { latido: ts() }));
  await assertSucceeds(get(ref(db('b'), 'espera')));
  // Bloqueados: solo los pone el creador.
  await assertSucceeds(set(ref(db('a'), 'espera/g1/no/c'), true));
  await assertFails(set(ref(db('b'), 'espera/g1/no/x'), true));
  // Abrir con jugadores bloqueados (un usuario lo vio fallar, «código 200/401», 16 nov): la app antigua manda la
  // lista entera en el mismo PATCH; la nueva, por rutas. Las dos valen, solo para el creador y solo con «true».
  await assertSucceeds(update(ref(db('a'), 'espera/g5'), { creador: 'a', latido: ts(), ritmo: '5+3', no: { c: true, d: true } }));
  await assertSucceeds(update(ref(db('a'), 'espera/g6'), { creador: 'a', latido: ts(), ritmo: '5+3', 'no/c': true, 'no/d': true }));
  await assertFails(update(ref(db('b'), 'espera/g7'), { creador: 'a', latido: ts(), ritmo: '5+3', no: { c: true } }));
  await assertFails(update(ref(db('a'), 'espera/g8'), { creador: 'a', latido: ts(), ritmo: '5+3', no: { c: 'x' } }));
  await assertFails(update(ref(db('b'), 'espera/g5'), { no: { b: true } }));
  await assertFails(set(ref(db('b'), 'espera/g5/no'), null));
  await assertFails(remove(ref(db('b'), 'espera/g1')));
  await assertSucceeds(remove(ref(db('a'), 'espera/g1')));
});

test('partidas: ritmo del creador, una sola vez', async () => {
  await env.clearDatabase();
  await assertSucceeds(update(ref(db('a'), 'partidas/p1'), { creador: 'a', ritmo: '10+5' }));
  await assertFails(set(ref(db('a'), 'partidas/p1/ritmo'), '5+3'));
  // War Chess: el blindaje se apunta como una jugada de la casilla a sí misma («g1g1»).
  await game('pw', 'w10+5');
  await assertSucceeds(set(ref(db('a'), 'partidas/pw/jugadas/0'), 'g1g1'));
  await assertFails(update(ref(db('a'), 'partidas/p9'), { creador: 'a', ritmo: 'w10+5x' }));
  await assertFails(update(ref(db('b'), 'partidas/p2'), { creador: 'a', ritmo: '5+3' }));
  await assertFails(update(ref(db('a'), 'partidas/p3'), { creador: 'a', ritmo: '0+5' }));
});

test('unirse: solo uno, y la partida empieza con «listo» del creador', async () => {
  await env.clearDatabase();
  await game('p1', '5+3', false);
  await assertFails(update(ref(db('c'), 'partidas/p1'), { rival: 'c', unidoEn: ts() }));
  // Antes de «listo» no se juega.
  await assertFails(set(ref(db('b'), 'partidas/p1/jugadas/0'), 'e2e4'));
  await assertFails(set(ref(db('b'), 'partidas/p1/listo'), ts()));
  await assertFails(set(ref(db('a'), 'partidas/p1/listo'), 12345));
  await assertSucceeds(set(ref(db('a'), 'partidas/p1/listo'), ts()));
  await assertFails(set(ref(db('a'), 'partidas/p1/listo'), ts()));
  await assertSucceeds(set(ref(db('a'), 'partidas/p1/jugadas/0'), 'e2e4'));
  await assertFails(set(ref(db('c'), 'partidas/p1/jugadas/1'), 'e7e5'));
});

test('app antigua (sin ritmo ni «listo»): sigue pudiendo jugar', async () => {
  await env.clearDatabase();
  await assertSucceeds(update(ref(db('a'), 'abiertas/v1'), { creador: 'a', latido: ts() }));
  await assertSucceeds(set(ref(db('a'), 'partidas/v1/creador'), 'a'));
  await assertFails(set(ref(db('a'), 'partidas/v1/jugadas/0'), 'e2e4'));
  await assertSucceeds(update(ref(db('b'), 'partidas/v1'), { rival: 'b', unidoEn: ts() }));
  await assertSucceeds(set(ref(db('a'), 'partidas/v1/jugadas/0'), 'e2e4'));
  await assertSucceeds(set(ref(db('b'), 'partidas/v1/jugadas/1'), 'e7e5'));
  await assertSucceeds(push(ref(db('b'), 'partidas/v1/gestos'), { de: 'b', g: 'saludo', t: ts() }));
  await assertSucceeds(remove(ref(db('a'), 'abiertas/v1')));
  await assertSucceeds(remove(ref(db('b'), 'partidas/v1')));
});

test('reloj: pulsaciones con la hora del servidor, tras su jugada', async () => {
  await env.clearDatabase();
  await game('p1');
  await assertSucceeds(set(ref(db('a'), 'partidas/p1/jugadas/0'), 'e2e4'));
  await assertFails(set(ref(db('a'), 'partidas/p1/pulsos/0'), 123));
  await assertSucceeds(set(ref(db('a'), 'partidas/p1/pulsos/0'), ts()));
  await assertFails(set(ref(db('a'), 'partidas/p1/pulsos/0'), ts()));
  // Pulsar sin jugada: no.
  await assertFails(set(ref(db('b'), 'partidas/p1/pulsos/1'), ts()));
  // Jugada y pulsación a la vez (pulsado automático).
  await assertSucceeds(update(ref(db('b'), 'partidas/p1'), { 'jugadas/1': 'e7e5', 'pulsos/1': ts() }));
  const snap = await get(ref(db('a'), 'partidas/p1/pulsos'));
  assert.equal(Object.keys(snap.val()).length, 2);
});

test('fin por tiempo: lo apunta uno y después no se juega', async () => {
  await env.clearDatabase();
  await game('p1');
  await assertSucceeds(set(ref(db('a'), 'partidas/p1/jugadas/0'), 'e2e4'));
  await assertFails(set(ref(db('c'), 'partidas/p1/fin'), { tipo: 'tiempo', pierde: 1, de: 'c', t: ts() }));
  await assertFails(set(ref(db('b'), 'partidas/p1/fin'), { tipo: 'tiempo', pierde: 2, de: 'b', t: ts() }));
  await assertFails(set(ref(db('b'), 'partidas/p1/fin'), { tipo: 'tiempo', pierde: 0, de: 'a', t: ts() }));
  await assertSucceeds(set(ref(db('b'), 'partidas/p1/fin'), { tipo: 'tiempo', pierde: 0, de: 'b', t: ts() }));
  await assertFails(set(ref(db('a'), 'partidas/p1/fin'), { tipo: 'tiempo', pierde: 1, de: 'a', t: ts() }));
  await assertFails(set(ref(db('b'), 'partidas/p1/jugadas/1'), 'e7e5'));
  await assertFails(set(ref(db('a'), 'partidas/p1/pulsos/0'), ts()));
  // Al terminar, cualquiera de los dos la borra.
  await assertSucceeds(remove(ref(db('b'), 'partidas/p1')));
});

test('«Sigo aquí», fin por abandono y gesto «¡Tu tiempo!»', async () => {
  await env.clearDatabase();
  await game('p1', '0+0');
  await assertSucceeds(set(ref(db('a'), 'partidas/p1/jugadas/0'), 'e2e4'));
  // «Sigo aquí»: cada uno el suyo, con la hora del servidor, y nadie de fuera.
  await assertSucceeds(set(ref(db('b'), 'partidas/p1/sigo/b'), ts()));
  await assertSucceeds(set(ref(db('b'), 'partidas/p1/sigo/b'), ts()));
  await assertFails(set(ref(db('b'), 'partidas/p1/sigo/a'), ts()));
  await assertFails(set(ref(db('b'), 'partidas/p1/sigo/b'), 123));
  await assertFails(set(ref(db('c'), 'partidas/p1/sigo/c'), ts()));
  // Gesto nuevo.
  await assertSucceeds(push(ref(db('a'), 'partidas/p1/gestos'), { de: 'a', g: 'tiempo', t: ts() }));
  await assertFails(push(ref(db('a'), 'partidas/p1/gestos'), { de: 'a', g: 'prisa', t: ts() }));
  await assertSucceeds(push(ref(db('a'), 'partidas/p1/gestos'), { de: 'a', g: 'pregunta', t: ts() }));
  // A gana por abandono de B; después, ni jugadas ni «sigo».
  await assertFails(set(ref(db('a'), 'partidas/p1/fin'), { tipo: 'otro', pierde: 1, de: 'a', t: ts() }));
  await assertSucceeds(set(ref(db('a'), 'partidas/p1/fin'), { tipo: 'abandono', pierde: 1, de: 'a', t: ts() }));
  await assertFails(set(ref(db('b'), 'partidas/p1/jugadas/1'), 'e7e5'));
  await assertFails(set(ref(db('b'), 'partidas/p1/sigo/b'), ts()));
  await assertSucceeds(remove(ref(db('a'), 'partidas/p1')));
});

test('denuncias: se escriben, no se leen', async () => {
  await env.clearDatabase();
  await assertSucceeds(push(ref(db('a'), 'denuncias'), { de: 'a', contra: 'b', nombre: 'Pepe', partida: 'p1', motivo: 'trampas', t: ts() }));
  await assertFails(push(ref(db('a'), 'denuncias'), { de: 'b', contra: 'c', motivo: 'trampas', t: ts() }));
  await assertFails(push(ref(db('a'), 'denuncias'), { de: 'a', contra: 'b', motivo: 'insultos', t: ts() }));
  await assertFails(push(ref(db('a'), 'denuncias'), { de: 'a', contra: 'b', motivo: 'otro', t: ts(), extra: 1 }));
  await assertFails(get(ref(db('a'), 'denuncias')));
  await assertFails(get(ref(db('a'), 'vetados')));
});

test('vetados: no pueden abrir ni unirse', async () => {
  await env.clearDatabase();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await set(ref(ctx.database(), 'vetados/c'), true);
  });
  await assertFails(update(ref(db('c'), 'espera/v1'), { creador: 'c', latido: ts(), ritmo: '5+3' }));
  await assertFails(update(ref(db('c'), 'partidas/v1'), { creador: 'c', ritmo: '5+3' }));
  await assertSucceeds(update(ref(db('a'), 'partidas/v2'), { creador: 'a', ritmo: '5+3' }));
  await assertFails(update(ref(db('c'), 'partidas/v2'), { rival: 'c', unidoEn: ts() }));
  await assertSucceeds(update(ref(db('b'), 'partidas/v2'), { rival: 'b', unidoEn: ts() }));
});

test('invitación online: los dos jugadores confirman antes de arrancar el reloj', async () => {
  await env.clearDatabase();
  const base = 'partidas/lista';
  const at = (u, s = '') => ref(db(u), base + (s ? '/' + s : ''));
  await assertSucceeds(update(at('a'), { creador: 'a', ritmo: '5+3', confirmacion: true }));
  await assertFails(set(at('b', 'confirmarRival'), true));
  await assertSucceeds(update(at('b'), { rival: 'b', unidoEn: ts(), confirmarRival: true }));
  await assertFails(set(at('a', 'listo'), ts()));
  await assertFails(set(at('a', 'confirmados/b'), true));
  await assertFails(set(at('c', 'confirmados/c'), true));
  await assertSucceeds(set(at('a', 'confirmados/a'), true));
  await assertFails(set(at('a', 'listo'), ts()));
  await assertSucceeds(set(at('b', 'confirmados/b'), true));
  await assertFails(set(at('b', 'listo'), ts()));
  await assertSucceeds(set(at('a', 'listo'), ts()));
  assert.equal((await get(at('b', 'listo'))).exists(), true);
});

test('la invitación caducada no se puede aceptar ni iniciar', async () => {
  const base = 'partidas/caducada';
  await env.withSecurityRulesDisabled(async (admin) => {
    await set(ref(admin.database(), base), {
      creador: 'a', rival: 'b', confirmacion: true, confirmarRival: true,
      unidoEn: Date.now() - 36000, confirmados: {a: true, b: true},
    });
    await set(ref(admin.database(), 'partidas/caducada2'), {
      creador: 'a', rival: 'b', confirmacion: true, confirmarRival: true,
      unidoEn: Date.now() - 31000,
    });
  });
  await assertFails(set(ref(db('a'), base + '/listo'), ts()));
  await assertFails(set(ref(db('b'), 'partidas/caducada2/confirmados/b'), true));
  await assertSucceeds(remove(ref(db('a'), base)));
});

test('un rival de versión anterior entra por la ruta anterior sin impedir jugar', async () => {
  const base = 'partidas/anterior';
  await assertSucceeds(update(ref(db('a'), base), { creador: 'a', ritmo: '5+3', confirmacion: true }));
  await assertSucceeds(update(ref(db('b'), base), { rival: 'b', unidoEn: ts() }));
  await assertSucceeds(set(ref(db('a'), base + '/listo'), ts()));
  await assertFails(set(ref(db('b'), base + '/confirmarRival'), true));
});

test('ELO: autorización mutua, turno auténtico, rendición propia y evidencia persistente', async () => {
  await env.clearDatabase();
  const path='partidas/ranked';
  await assertFails(update(ref(db('a'),path),{creador:'a',ritmo:'w5+3',ratedHost:true}));
  await assertSucceeds(update(ref(db('a'),path),{creador:'a',ritmo:'5+3',ratedHost:true}));
  await assertFails(set(ref(db('c'),path+'/ratedGuest'),true));
  await assertSucceeds(update(ref(db('b'),path),{rival:'b',unidoEn:ts(),ratedGuest:true}));
  await assertSucceeds(set(ref(db('a'),path+'/listo'),ts()));
  await assertFails(get(ref(db('c'),path)));
  const doc=(await get(ref(db('a'),path))).val();
  const [white,black]=doc.unidoEn%2===0?['a','b']:['b','a'];
  await assertFails(set(ref(db(black),path+'/jugadas/0'),'e2e4'));
  await assertSucceeds(update(ref(db(white),path),{'jugadas/0':'e2e4','pulsos/0':ts()}));
  await assertFails(set(ref(db(white),path+'/jugadas/1'),'e7e5'));
  await assertSucceeds(update(ref(db(black),path),{'jugadas/1':'e7e5','pulsos/1':ts()}));
  await assertFails(set(ref(db(white),path+'/fin'),{tipo:'rendicion',pierde:1,de:white,t:ts()}));
  await assertFails(set(ref(db(black),path+'/fin'),{tipo:'abandono',pierde:1,de:black,t:ts()}));
  await assertSucceeds(set(ref(db(white),path+'/claims/'+white),{tipo:'tiempo',pierde:1,de:white,t:ts()}));
  await assertFails(set(ref(db(black),path+'/claims/'+white),{tipo:'tiempo',pierde:0,de:black,t:ts()}));
  // An unverified claim does not lock the board.
  await assertSucceeds(update(ref(db(white),path),{'jugadas/2':'g1f3','pulsos/2':ts()}));
  await assertSucceeds(set(ref(db(black),path+'/fin'),{tipo:'rendicion',pierde:1,de:black,t:ts()}));
  await assertFails(remove(ref(db(white),path)));
  await assertFails(remove(ref(db(black),path+'/ratedGuest')));
  await assertFails(remove(ref(db(white),path+'/jugadas/0')));
  await assertFails(set(ref(db(white),path+'/fin'),{tipo:'rendicion',pierde:0,de:white,t:ts()}));
  // Older clients can still join and leave a new client's room without a rated result.
  await assertSucceeds(update(ref(db('a'),'partidas/compatible'),{creador:'a',ritmo:'5+3',ratedHost:true}));
  await assertSucceeds(update(ref(db('b'),'partidas/compatible'),{rival:'b',unidoEn:ts()}));
  await assertSucceeds(set(ref(db('a'),'partidas/compatible/listo'),ts()));
  await assertSucceeds(remove(ref(db('b'),'partidas/compatible')));
});

test('chat: mutual consent, participants only, bounded immutable text and voice', async () => {
  await env.clearDatabase();
  await game('chat1', '0+0');
  const msg={kind:'text',body:'Hola',t:ts()};
  const path='chatPartidas/chat1/a/m00';
  const started = (await get(ref(db('a'),'partidas/chat1/listo'))).val();
  const index = 'chatExpiry/chat1';
  await assertFails(set(ref(db('a'),index),started));
  await env.withSecurityRulesDisabled(async c => set(ref(c.database(),'chatMaintenance'),Date.now()));
  await assertFails(set(ref(db('c'),index),started));
  await assertFails(set(ref(db('a'),index),started+1));
  await assertSucceeds(set(ref(db('a'),index),started));
  await assertFails(remove(ref(db('a'),index)));
  await assertSucceeds(set(ref(db('b'),index),started));
  await assertFails(set(ref(db('a'),path),msg));
  await assertFails(set(ref(db('c'),'partidas/chat1/chatConsent/c'),true));
  await assertSucceeds(set(ref(db('a'),'partidas/chat1/chatConsent/a'),true));
  await assertFails(set(ref(db('a'),path),msg));
  await assertSucceeds(set(ref(db('b'),'partidas/chat1/chatConsent/b'),true));
  await assertSucceeds(set(ref(db('a'),path),msg));
  await assertSucceeds(get(ref(db('b'),'chatPartidas/chat1/a')));
  const saved = (await get(ref(db('b'),path))).val();
  const report={game:'chat1',de:'b',against:'a',slot:'m00',kind:'text',body:saved.body,messageTime:saved.t,t:ts()};
  const reportPath='chatReports/chat1_b_m00';
  await assertFails(set(ref(db('c'),reportPath),report));
  await assertFails(set(ref(db('b'),reportPath),{...report,body:'forged'}));
  await assertSucceeds(set(ref(db('b'),reportPath),report));
  await assertFails(set(ref(db('b'),reportPath),report));
  await assertFails(get(ref(db('a'),reportPath)));
  for (const body of ['IDIOTA!', 'hola, imbécil', 'https://example.com','1234 5678','@name','hola\nidiota','hola\ttexto'])
    await assertFails(set(ref(db('a'),'chatPartidas/chat1/a/m01'),{...msg,body}));
  await assertSucceeds(set(ref(db('a'),'chatPartidas/chat1/a/m01'),{...msg,body:'Computadora, buena partida'}));
  await assertFails(get(ref(db('c'),'chatPartidas/chat1/a')));
  await assertFails(set(ref(db('b'),'chatPartidas/chat1/a/m01'),msg));
  await assertFails(set(ref(db('a'),path),{...msg,body:'overwrite'}));
  await assertFails(set(ref(db('a'),'chatPartidas/chat1/a/m60'),msg));
  await assertFails(set(ref(db('a'),'chatPartidas/chat1/a/m02'),{...msg,body:'x'.repeat(241)}));
  await assertSucceeds(set(ref(db('b'),'chatPartidas/chat1/b/m00'),{kind:'voice',body:'A'.repeat(6400),t:ts()}));
  await assertFails(set(ref(db('a'),'chatPartidas/chat1/a/m02'),{kind:'voice',body:'!'.repeat(6400),t:ts()}));
  await assertFails(set(ref(db('a'),'chatPartidas/chat1/a/m02'),{kind:'voice',body:'A'.repeat(128004),t:ts()}));
  await env.withSecurityRulesDisabled(async c => set(ref(c.database(),'chatSuspended/a'),true));
  await assertFails(set(ref(db('b'),'chatPartidas/chat1/b/m01'),msg));
  await env.withSecurityRulesDisabled(async c => remove(ref(c.database(),'chatSuspended/a')));
  await env.withSecurityRulesDisabled(async c => set(ref(c.database(),'chatMaintenance'),Date.now()-901000));
  await assertFails(set(ref(db('b'),'chatPartidas/chat1/b/m01'),msg));
  await assertSucceeds(set(ref(db('b'),'partidas/chat1/chatConsent/b'),false));
  await assertFails(get(ref(db('a'),'chatPartidas/chat1/b')));
  await assertFails(set(ref(db('a'),'chatPartidas/chat1/a/m01'),msg));
});

test('chat cleanup: dedicated identity can only query and atomically delete expired chat records', async () => {
  await env.clearDatabase();
  const now=Date.now()-10000, day=86400000;
  await env.withSecurityRulesDisabled(async c => {
    await set(ref(c.database()), {chatCleanupPrincipal:'cleaner', chatExpiry:{old:now-day,fresh:now-day+60000},
      chatPartidas:{old:{a:{m00:{body:'voice'}}},fresh:{b:{m00:{body:'text'}}}},
      chatReports:{old:{t:now-30*day},fresh:{t:now-1}},
      partidas:{other:{creador:'a'}}, espera:{sample:{creador:'b'}}});
  });
  const d=db('cleaner'), other=db('attacker');
  const q=(p,order,cutoff,limit=50)=>query(ref(d,p),order,startAt(0),endAt(cutoff),limitToFirst(limit));
  await assertSucceeds(set(ref(d,'chatCleanupCutoffs'),{rooms:now-day,reports:now-30*day}));
  assert.deepEqual((await assertSucceeds(get(q('chatExpiry',orderByValue(),now-day)))).val(),{old:now-day});
  assert.deepEqual((await assertSucceeds(get(q('chatReports',orderByChild('t'),now-30*day)))).val(),{old:{t:now-30*day}});
  await assertFails(get(ref(d,'partidas/other')));
  await assertFails(get(ref(d,'espera')));
  await assertFails(set(ref(d,'espera/new/creador'),'cleaner'));
  await assertFails(get(ref(d,'chatPartidas/old')));
  await assertFails(get(ref(d,'chatReports')));
  await assertFails(get(q('chatReports',orderByChild('t'),now)));
  await assertFails(get(q('chatExpiry',orderByValue(),now-day,51)));
  await assertFails(get(query(ref(other,'chatExpiry'),orderByValue(),startAt(0),endAt(now-day),limitToFirst(50))));
  await assertFails(get(ref(other,'chatCleanupPrincipal')));
  await assertFails(set(ref(other,'chatCleanupPrincipal'),'attacker'));
  await assertFails(set(ref(d,'chatCleanupPrincipal'),'attacker'));
  await assertFails(set(ref(other,'chatMaintenance'),ts()));
  await assertFails(set(ref(d,'chatMaintenance'),now+day));
  await assertFails(set(ref(d,'chatCleanupCutoffs'),{rooms:now,reports:now}));
  await assertFails(set(ref(other,'chatCleanupCutoffs'),{rooms:now-day,reports:now-30*day}));
  await assertFails(remove(ref(d,'chatExpiry/old')));
  await assertFails(remove(ref(d,'chatPartidas/old')));
  await assertFails(update(ref(d),{'chatExpiry/fresh':null,'chatPartidas/fresh':null}));
  await assertFails(remove(ref(d,'chatReports/fresh')));
  await assertFails(set(ref(d,'chatExpiry/new'),now-day));
  await assertFails(set(ref(d,'chatReports/new'),{t:now-30*day}));
  const adapter=async(path,method,body,qry)=>{
    if(method==='GET') return (await get(query(ref(d,path),JSON.parse(qry.get('orderBy'))==='$value'?orderByValue():orderByChild('t'),startAt(Number(qry.get('startAt'))),endAt(Number(qry.get('endAt'))),limitToFirst(Number(qry.get('limitToFirst')))))).val();
    if(method==='PATCH') return update(ref(d),body);
    if(method==='PUT') return set(ref(d,path),body);
  };
  assert.deepEqual(await cleanChat(adapter,now),{rooms:1,reports:1});
  await env.withSecurityRulesDisabled(async c => {
    const a=c.database();
    for(const p of ['chatPartidas/old','chatExpiry/old','chatReports/old']) assert.equal((await get(ref(a,p))).exists(),false);
    for(const p of ['chatPartidas/fresh','chatExpiry/fresh','chatReports/fresh','partidas/other','espera/sample']) assert.equal((await get(ref(a,p))).exists(),true);
    assert.ok((await get(ref(a,'chatMaintenance'))).val() >= now);
  });
});


test('retired cleanup identity cannot regain normal player permissions or perform cleanup', async () => {
  await env.clearDatabase();
  const now=Date.now()-10000, day=86400000;
  await env.withSecurityRulesDisabled(async c => set(ref(c.database()), {
    chatCleanupPrincipal:'new-cleaner',chatCleanupRetired:{'old-cleaner':true},
    espera:{sample:{creador:'b'}},partidas:{sample:{creador:'a'}},chatExpiry:{old:now-day}
  }));
  const old=db('old-cleaner'), current=db('new-cleaner');
  for(const path of ['espera','partidas/sample','chatMaintenance']) await assertFails(get(ref(old,path)));
  await assertFails(set(ref(old,'espera/new/creador'),'old-cleaner'));
  await assertFails(set(ref(old,'chatMaintenance'),ts()));
  await assertFails(set(ref(old,'chatCleanupCutoffs'),{rooms:now-day,reports:now-30*day}));
  await assertFails(remove(ref(old,'chatCleanupRetired/old-cleaner')));
  await assertSucceeds(set(ref(current,'chatCleanupCutoffs'),{rooms:now-day,reports:now-30*day}));
  await assertSucceeds(set(ref(current,'chatMaintenance'),ts()));
  await assertSucceeds(get(ref(db('a'),'espera')));
});

test('revancha: sala privada nueva, solo el rival elegido puede leer y entrar', async () => {
  await env.clearDatabase();
  const g = '20270101-190000-abc123';
  const previous = '20270101-185500-def456';
  const path = 'partidas/' + g;
  await assertSucceeds(update(ref(db('a'), path), { creador: 'a', ritmo: '5+3', confirmacion: true, soloRival: 'b', revanchaDe: previous }));
  await assertSucceeds(update(ref(db('a'), 'espera/' + g), { creador: 'a', ritmo: '5+3', latido: ts(), privada: true }));
  await assertFails(get(ref(db('c'), path)));
  await assertSucceeds(get(ref(db('b'), path)));
  await assertFails(update(ref(db('c'), path), { rival: 'c', unidoEn: ts(), confirmarRival: true }));
  await assertFails(set(ref(db('a'), path + '/soloRival'), 'c'));
  await assertFails(set(ref(db('a'), path + '/revanchaDe'), '20270101-185000-abc123'));
  await assertFails(update(ref(db('a'), 'partidas/bad'), { creador: 'a', ritmo: '5+3', soloRival: 'b' }));
  await assertFails(update(ref(db('c'), 'espera/fake'), { creador: 'c', ritmo: '5+3', latido: ts(), privada: true }));
  await assertSucceeds(update(ref(db('b'), path), { rival: 'b', unidoEn: ts(), confirmarRival: true }));
  await assertSucceeds(set(ref(db('a'), path + '/confirmados/a'), true));
  await assertSucceeds(set(ref(db('b'), path + '/confirmados/b'), true));
  await assertSucceeds(set(ref(db('a'), path + '/listo'), ts()));
  await assertFails(get(ref(db('c'), path)));
});

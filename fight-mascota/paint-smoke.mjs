import assert from 'node:assert/strict';
const url='https://fight-mascota-ilustrador.pablo-prieto-recio.workers.dev/beta';
const origin='https://appassets.androidplatform.net';
const preflight=await fetch(url,{method:'OPTIONS',headers:{origin}});
assert.equal(preflight.status,204);assert.equal(preflight.headers.get('access-control-allow-origin'),origin);
const unsigned=await fetch(url,{method:'POST',headers:{origin,'content-type':'application/json'},body:'{}'});
assert.equal(unsigned.status,403);

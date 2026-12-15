import assert from 'node:assert/strict';
import {writeFile} from 'node:fs/promises';
import {illustratePaintedForTest} from './worker.mjs';
const env={ANTHROPIC_API_KEY:process.env.ANTHROPIC_API_KEY,AI:{
 async run(model,{multipart}){
  const res=await fetch('https://api.cloudflare.com/client/v4/accounts/'+process.env.CF_ACCOUNT+'/ai/run/'+model,{
   method:'POST',headers:{Authorization:'Bearer '+process.env.CF_WORKER_TOKEN,'content-type':multipart.contentType},body:multipart.body,duplex:'half'});
  if(!res.ok)throw Error('Workers AI REST '+res.status+' '+(await res.text()).slice(0,200));
  const parsed=await res.json();return parsed.result||parsed;
 }
}};
const prompt='Una osita de tormenta de color ciruela con grandes ojos miel, orejas redondas, una nube turquesa por cola y una marca blanca de estrella en la nariz';
const baby=await illustratePaintedForTest({prompt},env);assert.equal(baby.status,200);const art=await baby.json();
assert.ok(art.image.length>10000&&art.personality.trait);
await writeFile('/tmp/fight-generated.jpg',Buffer.from(art.image.split(',')[1],'base64'));
console.log('Cría pintada generada con personalidad.');

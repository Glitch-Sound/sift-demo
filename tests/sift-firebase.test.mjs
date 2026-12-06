import {readFileSync} from 'node:fs';
import test from 'node:test';
import assert from 'node:assert/strict';

const code = readFileSync(new URL('../telemetry/sift_firebase.js',import.meta.url),'utf8');
const bridge = new Function(code+';return globalThis.__SIFT_DEMO_METRICS__;')();
const config = {schema:1,enabled:true,firebase:{projectId:'phase-web-telemetry',appId:'1:1234:web:acdc',apiKey:'demo-local-fixture-123456789'},appCheck:{provider:'recaptcha-enterprise',siteKey:'local-fixture-site'},security:{appCheckEnforced:true,rulesReady:true,sparkOnly:true}};

function fixture(path='/sift-demo/', row=()=>{}, debug=()=>false) {
  let calls=0;
  const origin='https://glitch-sound.github.io';
  const location=new URL(origin+path);
  const apis = {
    'firebase-app.js': {initializeApp:()=>({}),deleteApp:async()=>{}},
    'firebase-auth.js': {initializeAuth:(_,opts)=>{assert.equal(opts.persistence,'memory');return {}},signInAnonymously:async()=>{},inMemoryPersistence:'memory'},
    'firebase-app-check.js': {initializeAppCheck:()=>({}),getToken:async()=>{},ReCaptchaEnterpriseProvider:class {}},
    'firebase-firestore-lite.js': {getFirestore:()=>({}),collection:(_,collection)=>collection,serverTimestamp:()=>'<server timestamp>',addDoc:async(col,body)=>row(col,body)}
  };
  return {bridge:bridge.create({location,debug,
    fetchConfig:async(url,options)=>{calls++;assert.equal(options.credentials,'omit');return {ok:true,json:async()=>config}},
    importModule:async(name)=>apis[name]}),queries:()=>calls};
}

test('only five events, only fields event and timestamp, once per load', async()=>{
  const writes=[];
  const f=fixture('/sift-demo/',(...row)=>writes.push(row));
  assert.equal(f.queries(),0);
  for (const ev of ['launch','launch','block_1_clear','block_2_clear','block_3_clear','block_4_clear','uid','save']) f.bridge.send(ev);
  await f.bridge.send('invalid');
  assert.equal(f.queries(),1);
  assert.deepEqual(writes,['launch','block_1_clear','block_2_clear','block_3_clear','block_4_clear'].map(event=>['sift_demo_events',{event,recorded_at:'<server timestamp>'}]));
});
test('no network outside SIFT Pages, and never in App Check debug mode', async()=>{
  for(const f of [fixture('/phase/'),fixture('/sift-demo-else/'),fixture('/sift-demo/',()=>assert.fail(),()=>true)]) {
    await f.bridge.send('launch');
    assert.equal(f.queries(),0);
  }
});
test('network errors are nonfatal and writes are not retried', async()=>{
  let writes=0;
  const f=fixture('/sift-demo/',()=>{writes++;throw Error('offline')});
  await f.bridge.send('launch');
  await f.bridge.send('launch');
  await f.bridge.send('block_1_clear');
  assert.equal(writes,2);
});

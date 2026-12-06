// Shared Firebase project; SIFT uses a separate collection and no persistent client identity.
globalThis.__SIFT_DEMO_METRICS__ ??= (() => {
  'use strict';
  const origin = 'https://glitch-sound.github.io';
  const project = 'phase-web-telemetry';
  const configUrl = 'https://phase-web-telemetry-default-rtdb.asia-southeast1.firebasedatabase.app/phaseWebConfig.json';
  const sdk = 'https://www.gstatic.com/firebasejs/13.4.0/';
  const events = new Set(['launch','block_1_clear','block_2_clear','block_3_clear','block_4_clear']);
  function create({location=globalThis.location, fetchConfig=globalThis.fetch, importModule=name=>import(sdk+name), debug=()=>globalThis.FIREBASE_APPCHECK_DEBUG_TOKEN}={}) {
    let connection, work = Promise.resolve(), sent=new Set();
    const eligible = location?.origin === origin && /^\/sift-demo(?:\/|$)/.test(location.pathname);
    async function initialize() {
      if (debug()) throw Error('Debug attestation disabled');
      const response = await fetchConfig(configUrl,{credentials:'omit',cache:'no-store',redirect:'error',referrerPolicy:'no-referrer',signal:AbortSignal.timeout(10000)});
      if (!response.ok) throw Error('Configuration unavailable');
      const config = await response.json();
      if (config?.schema !== 1 || config.enabled !== true || config.firebase?.projectId !== project ||
          !/^1:[0-9]+:web:[A-Za-z0-9]+$/.test(config.firebase.appId) || !/^[A-Za-z0-9_-]{20,128}$/.test(config.firebase.apiKey) ||
          config.appCheck?.provider !== 'recaptcha-enterprise' || !/^[A-Za-z0-9_-]{10,128}$/.test(config.appCheck.siteKey) ||
          !['appCheckEnforced','rulesReady','sparkOnly'].every(key=>config.security?.[key] === true)) throw Error('Invalid configuration');
      const [appSdk,authSdk,checkSdk,storeSdk] = await Promise.all(['firebase-app.js','firebase-auth.js','firebase-app-check.js','firebase-firestore-lite.js'].map(importModule));
      const app = appSdk.initializeApp({projectId:project,apiKey:config.firebase.apiKey,appId:config.firebase.appId},'sift-demo-metrics');
      try {
        const check = checkSdk.initializeAppCheck(app,{provider:new checkSdk.ReCaptchaEnterpriseProvider(config.appCheck.siteKey),isTokenAutoRefreshEnabled:false});
        await checkSdk.getToken(check);
        const auth = authSdk.initializeAuth(app,{persistence:authSdk.inMemoryPersistence});
        await authSdk.signInAnonymously(auth);
        return {storeSdk,db:storeSdk.getFirestore(app)};
      } catch (error) {
        await appSdk.deleteApp(app).catch(()=>{});
        throw error;
      }
    }
    return {
      send(event) {
        if (!eligible || !events.has(event) || sent.has(event)) return work;
        sent.add(event);
        work=work.then(async()=>{
          const {storeSdk,db}=await (connection ??= initialize());
          await storeSdk.addDoc(storeSdk.collection(db,'sift_demo_events'),{event,recorded_at:storeSdk.serverTimestamp()});
        }).catch(()=>{}); // Metrics must never interrupt play or retry a potentially successful write.
        return work;
      }
    };
  }
  return Object.freeze({...create(),create});
})();

'use strict';
(() => {
let client,allowed=()=>false,reg=null,key=null,busy=false,registered=false,installEvent=null;
const $=id=>document.getElementById(id);
const standalone=()=>window.matchMedia('(display-mode: standalone)').matches||navigator.standalone===true;
const ios=()=>/iPad|iPhone|iPod/.test(navigator.userAgent)||(navigator.platform==='MacIntel'&&navigator.maxTouchPoints>1);
const capable=()=>isSecureContext&&'serviceWorker' in navigator&&'PushManager' in window&&'Notification' in window;
const say=text=>{if($('push-status'))$('push-status').textContent=text;};
function draw(){if(!$('push-enable'))return;
 $('push-enable').disabled=busy||!allowed()||!reg||!key||registered;
 $('push-disable').disabled=busy||!allowed()||!reg;
 $('push-test').disabled=busy||!allowed()||!registered;
 $('push-install').hidden=!installEvent||standalone();
}
window.addEventListener('beforeinstallprompt',e=>{e.preventDefault();installEvent=e;draw();});
window.addEventListener('appinstalled',()=>{installEvent=null;draw();});
async function call(body){
 if(!allowed())throw Error('Sign in first.');
 const {data,error}=await client.auth.getSession();if(error||!data.session)throw Error('Sign in first.');
 const response=await fetch('https://csvfdarcrivtswmcqqpb.supabase.co/functions/v1/careerhub-push',{method:'POST',headers:{'Content-Type':'application/json','apikey':'sb_publishable_MtIVXuOiId5eivEtStCc2Q_nQjGUJ47','Authorization':'Bearer '+data.session.access_token},body:JSON.stringify(body),cache:'no-store',signal:AbortSignal.timeout(25000)});
 const result=await response.json();if(!response.ok)throw Error(result.error||'Push service unavailable.');return result;
}
function decode(s){return Uint8Array.from(atob(s.replace(/-/g,'+').replace(/_/g,'/')+'='.repeat((4-s.length%4)%4)),c=>c.charCodeAt(0));}
async function status(){
 if(!reg||!allowed())return;
 const s=await reg.pushManager.getSubscription();registered=false;
 if(s){const r=await call({action:'status',endpoint:s.endpoint});registered=r.registered===true;}
 if(Notification.permission==='denied')say('Notifications are blocked. Enable them in your device or browser settings.');
 else if(registered)say('This device is registered. Send a test to all registered devices.');
 else say('Device notifications are off. Select Enable on this device.');
}
async function prepare(){
 if(busy||!allowed())return;busy=true;draw();
 try{
 if(ios()&&!standalone()){say('On iPhone, add GCC Career Hub to your Home Screen from Safari, then open that app to enable push.');return;}
 if(!capable()){say('Web Push is unavailable in this browser. Use a supported browser or Home Screen web app.');return;}
 say('Preparing device notifications…');
 await navigator.serviceWorker.register('./sw.js',{scope:'./',updateViaCache:'none'});
 reg=await Promise.race([navigator.serviceWorker.ready,new Promise((_,reject)=>setTimeout(()=>reject(Error('Service worker not ready. Reload the app.')),12000))]);
 const r=await call({action:'key'});key=decode(r.publicKey);
 await status();
 }catch(e){say('Setup failed: '+e.message);}finally{busy=false;draw();}
}
async function enable(){
 if(busy||!allowed()||!reg||!key)return;busy=true;draw();
 try{
 // Permission requested from the explicit button gesture, never on page load.
 const permission=Notification.permission==='granted'?'granted':await Notification.requestPermission();
 if(permission!=='granted'){say('Permission was not granted. Check your device settings.');return;}
 let s=await reg.pushManager.getSubscription();
 if(s&&s.options.applicationServerKey){const old=new Uint8Array(s.options.applicationServerKey);if(old.length!==key.length||old.some((v,i)=>v!==key[i])){await s.unsubscribe();s=null;}}
 if(!s)s=await reg.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:key});
 await call({action:'register',subscription:s.toJSON()});registered=true;say('This device is registered. You can send a test now.');
 }catch(e){registered=false;say('Enable failed: '+e.message+' You may need to tap Enable again after granting permission.');}finally{busy=false;draw();}
}
async function disable(){
 if(busy||!reg||!allowed())return;busy=true;draw();
 try{const s=await reg.pushManager.getSubscription();if(s){await call({action:'remove',endpoint:s.endpoint});await s.unsubscribe();}registered=false;say('Device notifications disabled.');}catch(e){say('Disable failed: '+e.message);}finally{busy=false;draw();}
}
async function test(){
 if(busy||!registered||!allowed())return;busy=true;draw();say('Sending a test to registered devices…');
 try{const r=await call({action:'test'});say('Push service accepted '+r.accepted+' of '+r.total+' devices. Failed: '+r.failed+'. Expired: '+r.expired+'. Check actual device notifications.');if(!r.historySaved)say($('push-status').textContent+' In-app history could not be saved.');}catch(e){say('Test failed: '+e.message);}finally{busy=false;draw();}
}
window.startCareerPush=function(db,check){
 client=db;allowed=check;
 $('push-enable').onclick=enable;$('push-disable').onclick=disable;$('push-test').onclick=test;$('push-retry').onclick=prepare;
 $('push-install').onclick=async()=>{if(installEvent){const e=installEvent;installEvent=null;await e.prompt();draw();}};
 navigator.serviceWorker?.addEventListener('message',e=>{if(e.data?.type==='open-notifications'&&allowed()&&$('notification-panel').hidden)$('notification-toggle').click();});
 if(new URLSearchParams(location.search).get('notifications')==='1'&&$('notification-panel').hidden)$('notification-toggle').click();
 prepare();
};
window.stopCareerPush=async function(){
 if(!reg)return;try{const s=await reg.pushManager.getSubscription();if(!s)return;try{await call({action:'remove',endpoint:s.endpoint});}finally{await s.unsubscribe();}}catch{}registered=false;draw();
};
})();
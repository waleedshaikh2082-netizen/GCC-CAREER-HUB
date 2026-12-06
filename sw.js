'use strict';
// No fetch handler: never cache authenticated pages, records, or recovery links.
self.addEventListener('install',e=>e.waitUntil(self.skipWaiting()));
self.addEventListener('activate',e=>e.waitUntil(self.clients.claim()));
self.addEventListener('push',e=>{
 let payload={};try{payload=e.data?.json()||{}}catch{}
 const title=payload.title==='Ali AI — Test notification'?payload.title:'GCC Career Hub';
 e.waitUntil(self.registration.showNotification(title,{body:title==='Ali AI — Test notification'?'GCC Career Hub device notification test. Open the app to view your workspace.':'A new workspace update is available.',icon:new URL('icon-192.png',self.registration.scope).href,data:{url:new URL('./?notifications=1',self.registration.scope).href}}));
});
self.addEventListener('notificationclick',e=>{
 e.notification.close();
 e.waitUntil((async()=>{const target=new URL('./?notifications=1',self.registration.scope).href;const windows=await self.clients.matchAll({type:'window',includeUncontrolled:true});for(const w of windows){if(w.url.startsWith(self.registration.scope)&&!w.url.includes('reset.html')&&!w.url.includes('login.html')){await w.focus();w.postMessage({type:'open-notifications'});return;}}await self.clients.openWindow(target);})());
});
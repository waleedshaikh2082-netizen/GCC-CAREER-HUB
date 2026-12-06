'use strict';
// No fetch handler: never cache authenticated pages, records, or recovery links.
self.addEventListener('install',e=>e.waitUntil(self.skipWaiting()));
self.addEventListener('activate',e=>e.waitUntil(self.clients.claim()));
self.addEventListener('push',e=>{
 let payload={};try{payload=e.data?.json()||{}}catch{}
 const messages={update:['GCC Career Hub — Update available','A new version of the app is available. Open GCC Career Hub to update.'],development:['Ali AI — Website change','A completed development change is recorded in your notification centre.'],vacancies:['Ali AI — New vacancies','New vacancies have been added to your workspace.'],search_error:['Ali AI — Search alert','A job search needs attention. Open the notification centre.'],system:['GCC Career Hub','A new workspace notification is available.']};
 const pair=payload.title==='Ali AI — Test notification'?['Ali AI — Test notification','GCC Career Hub device notification test. Open the app to view your workspace.']:Object.hasOwn(messages,payload.event)?messages[payload.event]:messages.system;
 const options={body:pair[1],icon:new URL('icon-192.png',self.registration.scope).href,data:{url:new URL('./?notifications=1',self.registration.scope).href}};
 if(typeof payload.id==='string'&&/^[a-f0-9-]{36}$/.test(payload.id))options.tag='careerhub-'+payload.id;
 e.waitUntil(self.registration.showNotification(pair[0],options));
});
self.addEventListener('notificationclick',e=>{
 e.notification.close();
 e.waitUntil((async()=>{const target=new URL('./?notifications=1',self.registration.scope).href;const windows=await self.clients.matchAll({type:'window',includeUncontrolled:true});for(const w of windows){if(w.url.startsWith(self.registration.scope)&&!w.url.includes('reset.html')&&!w.url.includes('login.html')){await w.focus();w.postMessage({type:'open-notifications'});return;}}await self.clients.openWindow(target);})());
});
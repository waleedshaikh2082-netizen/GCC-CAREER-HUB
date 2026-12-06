import {createClient} from "npm:@supabase/supabase-js@2.89.0";
import webpush from "npm:web-push@3.6.7";
const admin=createClient(Deno.env.get("SUPABASE_URL")!,Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,{auth:{persistSession:false,autoRefreshToken:false}});
const reply=(status:number,body:unknown)=>new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});
function validEndpoint(value:string){try{const u=new URL(value),h=u.hostname.toLowerCase();return u.protocol==="https:"&&!u.username&&!u.password&&!u.port&&!u.hash&&(h==="fcm.googleapis.com"||h==="updates.push.services.mozilla.com"||h.endsWith(".push.apple.com")||h.endsWith(".notify.windows.com")||h.endsWith(".push.services.mozilla.com"));}catch{return false}}
Deno.serve(async req=>{
 if(req.method!=="POST")return reply(405,{error:"Method not allowed"});
 const token=req.headers.get("X-CareerHub-Dispatch");if(!token||!/^[a-f0-9]{64}$/.test(token))return reply(401,{error:"Unauthorized"});
 const {data:rows,error}=await admin.rpc("claim_push_deliveries",{p_token:token});
 if(error)return reply(error.code==="42501"?403:500,{error:"Dispatch unavailable"});
 if(!rows?.length)return reply(200,{processed:0});
 const k=webpush.generateVAPIDKeys();
 const {data:keys,error:ke}=await admin.rpc("push_keypair",{candidate_public:k.publicKey,candidate_private:k.privateKey});
 if(ke||!keys?.[0])return reply(500,{error:"Key unavailable"});
 const key=keys[0];
 const results=await Promise.all(rows.map(async (r:any)=>{
 let status=0;
 try{
 if(!validEndpoint(r.endpoint))throw Error("Invalid endpoint");
 const event=r.dedupe_key.endsWith(":update-available")?"update":r.dedupe_key.startsWith("release:")?"development":r.kind==="new_vacancies"?"vacancies":r.kind==="search_error"?"search_error":"system";
 const payload=JSON.stringify({event,id:r.notification_id});
 const details=webpush.generateRequestDetails({endpoint:r.endpoint,keys:{p256dh:r.p256dh,auth:r.auth_secret}},payload,{TTL:3600,urgency:"high",vapidDetails:{subject:"https://waleedshaikh2082-netizen.github.io/GCC-CAREER-HUB/",publicKey:key.public_key,privateKey:key.private_key}});
 const response=await fetch(details.endpoint,{method:details.method,headers:details.headers as HeadersInit,body:details.body as Uint8Array,redirect:"error",signal:AbortSignal.timeout(12000)});
 status=response.status;
 }catch{}
 const accepted=status>=200&&status<300,expired=status===404||status===410,permanent=status>=400&&status<500&&status!==429&&status!==408;
 const result=accepted?"accepted":expired?"expired":permanent||r.attempts>=4?"failed":"pending";
 const {error:updateError}=await admin.from("push_delivery_queue").update({status:result,last_status:status||null,accepted_at:accepted?new Date().toISOString():null,next_attempt_at:new Date(Date.now()+Math.pow(2,r.attempts)*60000).toISOString()}).eq("notification_id",r.notification_id).eq("device_id",r.device_id).eq("attempts",r.attempts).eq("status","sending");
 return updateError?"write_error":result;
 }));
 return reply(200,{processed:results.length,accepted:results.filter(x=>x==="accepted").length,failed:results.filter(x=>x==="failed").length,expired:results.filter(x=>x==="expired").length,pending:results.filter(x=>x==="pending").length,write_errors:results.filter(x=>x==="write_error").length});
});
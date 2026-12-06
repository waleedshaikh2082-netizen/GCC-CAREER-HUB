import {createClient} from "npm:@supabase/supabase-js@2.89.0";
import webpush from "npm:web-push@3.6.7";

const origin="https://waleedshaikh2082-netizen.github.io";
const cors={"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"authorization, apikey, content-type, x-client-info","Access-Control-Allow-Methods":"POST, OPTIONS","Cache-Control":"no-store","Content-Type":"application/json","Vary":"Origin"};
const reply=(status:number,data:unknown)=>new Response(JSON.stringify(data),{status,headers:cors});
const url=Deno.env.get("SUPABASE_URL")!;
const anon=Deno.env.get("SUPABASE_ANON_KEY")!;
const service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const options={auth:{persistSession:false,autoRefreshToken:false}};
const admin=createClient(url,service,options);
function validEndpoint(value:unknown):value is string {
 if(typeof value!=="string"||value.length>4096)return false;
 try{const u=new URL(value),h=u.hostname.toLowerCase();
 return u.protocol==="https:"&&!u.username&&!u.password&&!u.port&&!u.hash&&(
 h==="fcm.googleapis.com"||h==="updates.push.services.mozilla.com"||h.endsWith(".push.apple.com")||h.endsWith(".notify.windows.com")||h.endsWith(".push.services.mozilla.com"));
 }catch{return false}
}
async function keypair(){
 const k=webpush.generateVAPIDKeys();
 const {data,error}=await admin.rpc("push_keypair",{candidate_public:k.publicKey,candidate_private:k.privateKey});
 if(error||!data?.[0])throw Error("Push key unavailable");
 return data[0] as {public_key:string,private_key:string};
}
Deno.serve(async (req)=>{
 if(req.method==="OPTIONS")return new Response(null,{status:204,headers:cors});
 if(req.method!=="POST")return reply(405,{error:"Method not allowed"});
 if(req.headers.get("Origin")&&req.headers.get("Origin")!==origin)return reply(403,{error:"Origin not allowed"});
 const bearer=req.headers.get("Authorization")||"";
 if(!bearer.startsWith("Bearer "))return reply(401,{error:"Sign in required"});
 try{
 const caller=createClient(url,anon,{...options,global:{headers:{Authorization:bearer}}});
 const {data:userData,error:userError}=await caller.auth.getUser(bearer.slice(7));
 if(userError||!userData.user)return reply(401,{error:"Sign in required"});
 const {data:allowed,error:accessError}=await caller.rpc("has_workspace_access");
 if(accessError||allowed!==true)return reply(403,{error:"Workspace access denied"});
 const owner=userData.user.id;
 const raw=await req.text();if(raw.length>12000)return reply(413,{error:"Request too large"});
 let b;try{b=JSON.parse(raw)}catch{return reply(400,{error:"Invalid request"})}
 if(!b||typeof b!=="object")return reply(400,{error:"Invalid request"});
 if(b.action==="key"){const k=await keypair();return reply(200,{publicKey:k.public_key});}
 if(b.action==="status"||b.action==="remove"){
  if(!validEndpoint(b.endpoint))return reply(400,{error:"Unsupported push endpoint"});
  if(b.action==="remove"){const {error}=await admin.from("push_devices").delete().eq("owner_id",owner).eq("endpoint",b.endpoint);if(error)throw error;return reply(200,{removed:true});}
  const {data,error}=await admin.from("push_devices").select("device_id").eq("owner_id",owner).eq("endpoint",b.endpoint).maybeSingle();if(error)throw error;return reply(200,{registered:!!data});
 }
 if(b.action==="register"){
  const s=b.subscription;if(!validEndpoint(s?.endpoint)||typeof s?.keys?.p256dh!=="string"||typeof s?.keys?.auth!=="string"||!/^B[A-Za-z0-9_-]{86}$/.test(s.keys.p256dh)||!/^[A-Za-z0-9_-]{22}$/.test(s.keys.auth))return reply(400,{error:"Unsupported subscription"});
  const {data:existing,error:ee}=await admin.from("push_devices").select("owner_id").eq("endpoint",s.endpoint).maybeSingle();if(ee)throw ee;if(existing&&existing.owner_id!==owner)return reply(409,{error:"Subscription belongs to another account"});
  const {count,error:ce}=await admin.from("push_devices").select("device_id",{count:"exact",head:true}).eq("owner_id",owner);if(ce)throw ce;if(!existing&&(count??0)>=10)return reply(409,{error:"Device limit reached"});
  const {error}=await admin.from("push_devices").upsert({owner_id:owner,endpoint:s.endpoint,p256dh:s.keys.p256dh,auth_secret:s.keys.auth,updated_at:new Date().toISOString()},{onConflict:"endpoint"});if(error)throw error;return reply(200,{registered:true});
 }
 if(b.action==="test"){
  const {data:devices,error:de}=await admin.from("push_devices").select("device_id,endpoint,p256dh,auth_secret").eq("owner_id",owner).limit(10);if(de)throw de;if(!devices?.length)return reply(409,{error:"Enable notifications on a device first"});
  const {data:claimed,error:le}=await admin.rpc("claim_push_test",{p_owner:owner});if(le)throw le;if(!claimed)return reply(429,{error:"A test was sent recently. Try again after one minute."});
  const k=await keypair();
  const payload=JSON.stringify({title:"Ali AI — Test notification",body:"GCC Career Hub device notification test. Open the app to view your workspace."});
  const results=await Promise.all(devices.map(async d=>{
   if(!validEndpoint(d.endpoint))return "failed";
   try{
    const request=webpush.generateRequestDetails({endpoint:d.endpoint,keys:{p256dh:d.p256dh,auth:d.auth_secret}},payload,{TTL:120,urgency:"high",vapidDetails:{subject:origin+"/GCC-CAREER-HUB/",publicKey:k.public_key,privateKey:k.private_key}});
    const response=await fetch(request.endpoint,{method:request.method,headers:request.headers as HeadersInit,body:request.body as Uint8Array,redirect:"error",signal:AbortSignal.timeout(12000)});
    if(response.status===404||response.status===410){await admin.from("push_devices").delete().eq("device_id",d.device_id).eq("owner_id",owner);return "expired";}
    return response.ok?"accepted":"failed";
   }catch{return "failed"}
  }));
  const accepted=results.filter(r=>r==="accepted").length,expired=results.filter(r=>r==="expired").length,failed=results.length-accepted-expired;
  const {error:historyError}=await admin.from("notifications").insert({kind:"system",title:"Ali AI — Device push test",body:"Push service accepted "+accepted+" of "+results.length+" registered devices. Acceptance is not a delivery receipt. Failed: "+failed+". Expired: "+expired+".",dedupe_key:"push-test:"+crypto.randomUUID()});
  return reply(200,{accepted,failed,expired,total:results.length,historySaved:!historyError});
 }
 return reply(400,{error:"Unknown action"});
 }catch{return reply(500,{error:"Push service unavailable. Try again later."});}
});
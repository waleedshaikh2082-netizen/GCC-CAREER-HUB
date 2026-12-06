import {createClient} from "npm:@supabase/supabase-js@2.89.0";
import {createRemoteJWKSet,jwtVerify} from "npm:jose@5.9.6";
const keys=createRemoteJWKSet(new URL("https://token.actions.githubusercontent.com/.well-known/jwks"));
const admin=createClient(Deno.env.get("SUPABASE_URL")!,Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,{auth:{persistSession:false,autoRefreshToken:false}});
const reply=(status:number,body:unknown)=>new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});
Deno.serve(async req=>{
 if(req.method!=="POST")return reply(405,{error:"Method not allowed"});
 const bearer=req.headers.get("authorization");if(!bearer?.startsWith("Bearer ")||bearer.length>16000)return reply(401,{error:"Unauthorized"});
 let claims;
 try{({payload:claims}=await jwtVerify(bearer.slice(7),keys,{issuer:"https://token.actions.githubusercontent.com",audience:"careerhub-commit-notifier",algorithms:["RS256"],maxTokenAge:"10m"}));}catch{return reply(401,{error:"Unauthorized"});}
 if(String(claims.repository_id)!=="1485784881"||claims.repository!=="waleedshaikh2082-netizen/GCC-CAREER-HUB"||claims.ref!=="refs/heads/main"||claims.event_name!=="push"||claims.workflow_ref!=="waleedshaikh2082-netizen/GCC-CAREER-HUB/.github/workflows/change-notify.yml@refs/heads/main"||typeof claims.sha!=="string"||!/^[a-f0-9]{40}$/.test(claims.sha))return reply(403,{error:"Unexpected workflow"});
 let subject="A new main-branch commit was recorded.";
 try{const raw=await req.text();if(raw.length>4000)return reply(413,{error:"Too large"});const b=JSON.parse(raw);if(typeof b.subject==="string")subject=b.subject.split("\n")[0].slice(0,240);}catch{}
 const {data,error}=await admin.rpc("record_careerhub_commit",{p_sha:claims.sha,p_subject:subject});
 if(error)return reply(500,{error:"Unable to record event"});
 return reply(200,{recorded:data===true});
});
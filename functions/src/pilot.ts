// Codebase independiente para dos móviles. No se exporta desde index.ts.
import { createHash, randomUUID } from "node:crypto";
import { defineSecret } from "firebase-functions/params";
import { onRequest } from "firebase-functions/v2/https";
import { onTaskDispatched } from "firebase-functions/v2/tasks";
import { getFunctions } from "firebase-admin/functions";
import { Timestamp } from "firebase-admin/firestore";
import { RoomServiceClient } from "livekit-server-sdk";
import { db, REGION } from "./firebase";
import { initialCall, stepCall, publicCall, expireCall, CallState, CallInput } from "./callFlow";
import { makeCallToken } from "./calls";

const config = defineSecret("ATTRA_PILOT_CONFIG");
const opts = {region:REGION,secrets:[config],maxInstances:3,timeoutSeconds:40};
const seats = ["1","2"];
const rooms = db.collection("attraPilotPrivate");
const sha = (s:string) => createHash("sha256").update(s).digest("hex");
type Keys = {run:string,until:number,passes:string[],url:string,key:string,secret:string};
type Entry = {state:CallState, devices:Record<string,string>, closed?:boolean, incidents?:{from:string,reason:string,at:number}[]};
type Input = CallInput & {seat:string,pass?:string,device:string,reason?:string};
type End = {check?:boolean,run:string, room:string, deadline:number, cancel?:boolean, purge?:boolean};
const reasons = ["Acoso o amenazas","Identidad falsa","Posible menor de edad","Contenido sexual no solicitado","Otro comportamiento inapropiado"];
const valid = (s:unknown):s is string => typeof s === "string" && /^[a-f0-9]{64}$/.test(s);
function credentials(): Keys {
  const keys = JSON.parse(config.value()) as Keys;
  if (!valid(keys.run)|| !Array.isArray(keys.passes)||keys.passes.length!==2 ||
      !keys.passes.every(valid)||keys.passes[0]===keys.passes[1]||
      !Number.isSafeInteger(keys.until)|| !keys.key||!keys.secret||
      !/^wss:\/\/[a-z\d.-]+(:\d+)?$/i.test(keys.url))
    throw new Error("Configuración del piloto incompleta.");
  return keys;
}
async function schedule(payload:End){
  const q=getFunctions().taskQueue<End>("locations/"+REGION+"/functions/attraPilotClose");
  try{
    await q.enqueue(payload,{id:payload.room+"-"+payload.deadline,scheduleTime:new Date(payload.deadline)});
  }catch(err){
    if((err as {code?:string}).code!=="functions/task-already-exists")
      throw Object.assign(new Error("queue"),{code:"unavailable"});
  }
}
async function stopRoom(keys:Keys,room:string) {
  const api=new RoomServiceClient(keys.url.replace(/^wss:/,"https:"),keys.key,keys.secret);
  try { await api.deleteRoom(room); }
  catch(e) {
    const err=e as {status?:number,code?:string};
    if(err.status!==404&&err.code!=="not_found")throw new Error("Cierre pendiente.");
  }
}
function deny():never {
  throw Object.assign(new Error("denied"),{code:"permission-denied"});
}

// Cada invitación se consume solo en el primer dispositivo. La segunda visita
// exige la misma clave de sesión, aunque alguien copie el QR ya usado.
export async function pilot(input:Input, keys:Keys, jobs={schedule,stopRoom}){
  if(!input||!seats.includes(input.seat)||!valid(input.device)||Date.now()>=keys.until)deny();
  const uid=input.seat;
  const device=sha(input.device);
  const ref=rooms.doc(keys.run);
  const name="attra-"+randomUUID();
  const op=input.action;
  const result=await db.runTransaction(async tx=>{
    const snap=await tx.get(ref);
    const now=Date.now();
    const data=(snap.data() as Entry|undefined)??{state:initialCall(seats,keys.run),devices:{}};
    if(now>=keys.until || data.closed)deny();
    if(op==="claim"){
      if(!valid(input.pass)||sha(input.pass)!==keys.passes[Number(uid)-1])deny();
      if(data.devices[uid] && data.devices[uid]!==device)deny();
      if(data.devices[uid==="1"?"2":"1"]===device)deny();
      if (!snap.exists) {
        // Si no se puede programar la limpieza no se activa la prueba.
        await jobs.schedule({run:keys.run,room:"pilot-"+keys.run,deadline:keys.until,purge:true});
      }
      data.devices[uid]=device;
    }else if(data.devices[uid]!==device)deny();
    const before=data.state;
    const safety=["block","unmatch","report"].includes(op);
    if(safety){
      if(op==="report"){
        if(!reasons.includes(input.reason??""))deny();
        data.incidents=[{from:uid,reason:input.reason!,at:now}];
      }
      data.closed=true;
      data.state={...initialCall(seats,keys.run),phase:"closed"};
    }else if(op!=="claim"){
      if(op==="propose" && input.at && input.at+180000>keys.until)
        throw Object.assign(new Error("expiry"),{code:"deadline-exceeded"});
      data.state=stepCall(before,uid,input,now,name);
    }
    const after=data.state;
    if(after.phase==="active"&&after.endsAt!==before.endsAt){
      if(after.endsAt>keys.until)throw Object.assign(new Error("expiry"),{code:"deadline-exceeded"});
      await jobs.schedule({run:keys.run,room:after.room,deadline:after.endsAt});
    }
    const closing=before.phase==="active"&&after.phase!=="active"&&op!=="read";
    if(op!=="read")tx.set(ref,{...data,expiresAt:Timestamp.fromMillis(keys.until)});
    return {after,now,close:closing?before.room:"",paired:Object.keys(data.devices).length===2};
  });
  const {after,now,close,paired}=result;
  if(close){
    // La tarea original sigue vigente. La segunda limpieza cubre tokens ya emitidos.
    await Promise.allSettled([jobs.stopRoom(keys,close),jobs.schedule({run:keys.run,room:close,deadline:Date.now()+32000,cancel:true})]);
  }
  if(op==="token")return {url:keys.url,token:await makeCallToken(after,uid,keys.key,keys.secret,Date.now())};
  return {...publicCall(after,uid,now),paired,until:keys.until};
}

// Solo el instalador conoce simultáneamente los dos pases. No se consumen
// los QR hasta que Firestore, LiveKit y una tarea real hayan respondido.
export async function health(data:{passes?:string[]},keys:Keys){
  if(Date.now()>=keys.until || !Array.isArray(data.passes)||data.passes.length!==2||
    !data.passes.every((v,i)=>valid(v)&&sha(v)===keys.passes[i]))deny();
  const ref = rooms.doc("check-"+keys.run);
  if((await ref.get()).exists){
    await ref.delete();
    return {ready:true};
  }
  const check="check-"+keys.run;
  const api=new RoomServiceClient(keys.url.replace(/^wss:/,"https:"),keys.key,keys.secret);
  await api.listRooms([check]);
  const deadline=keys.until-7200000;
  await schedule({run:keys.run,room:check,deadline,check:true});
  return {ready:false};
}

export const attraPilot = onRequest({...opts,cors:false},async(req,res)=>{
  res.set("Cache-Control","private, no-store");
  if(req.method!=="POST"||!req.is("application/json")||req.rawBody.length>2048){
    res.status(400).json({error:"invalid-argument"});return;
  }
  try{
    res.json(req.body?.action==="probe"?await health(req.body,credentials()):await pilot(req.body,credentials()));
  }catch(e){
    const code=(e as {code?:string}).code;
    const status:Record<string,number>={"permission-denied":403,"failed-precondition":409,
      "invalid-argument":400,"resource-exhausted":429,"unavailable":503,"deadline-exceeded":410};
    const safe=code&&Object.hasOwnProperty.call(status,code)?code:"unavailable";
    res.status(status[safe]).json({error:safe});
  }
});

// El lanzador toma el número del proyecto de Firebase ya autenticado. La
// cola y el destino Gen 2 admiten solo la identidad de ejecución del piloto.
const projectNumber=process.env.ATTRA_PILOT_PROJECT_NUMBER??"";
const invoker=/^[1-9][0-9]{4,19}$/.test(projectNumber)
  ? projectNumber+"-compute@developer.gserviceaccount.com" : "private";
export const attraPilotClose=onTaskDispatched<End>({...opts,invoker,
  retryConfig:{maxAttempts:8,minBackoffSeconds:2,maxBackoffSeconds:60}},async req=>{
  const {run,room,deadline,cancel,purge}=req.data;
  if(req.data.check&&valid(run)&&room==="check-"+run&&Number.isSafeInteger(deadline)){
    await rooms.doc(room).set({expiresAt:Timestamp.fromMillis(Date.now()+3600000)});
    return;
  }
  if(purge && valid(run) && room==="pilot-"+run && Number.isSafeInteger(deadline)){
    if(Date.now()<deadline)throw new Error("Limpieza anticipada.");
    const ref=rooms.doc(run);
    await db.runTransaction(async tx=>{
      const snap=await tx.get(ref);
      if(!snap.exists)return;
      const expires=snap.get("expiresAt") as Timestamp;
      if(expires.toMillis()!==deadline)return;
      tx.delete(ref);
    });
    return;
  }
  if(!valid(run)||!/^attra-[0-9a-f-]{36}$/.test(room)||!Number.isSafeInteger(deadline))return;
  if(Date.now()<deadline)throw new Error("Cierre anticipado.");
  const ref=rooms.doc(run);
  const stop=await db.runTransaction(async tx=>{
    const snap=await tx.get(ref);
    const state=snap.get("state") as CallState|undefined;
    if(!state||state.room!==room||state.phase!=="active")return true;
    const next=expireCall(state,Date.now());
    if(next.phase==="active")return false;
    tx.update(ref,{state:next});
    return true;
  });
  if(stop)await stopRoom(credentials(),room);
  if(cancel && !stop)throw new Error("Cierre pendiente.");
});

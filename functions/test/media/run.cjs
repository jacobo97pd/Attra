// Ejecutar con run.sh. Todo el tráfico se queda en el equipo de pruebas.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const http = require("node:http");
const https = require("node:https");
const path = require("node:path");
const { randomUUID } = require("node:crypto");
const { spawn } = require("node:child_process");
const { once } = require("node:events");
const { createInterface } = require("node:readline");
const { getFunctions } = require("firebase-admin/functions");
const { RoomServiceClient } = require("livekit-server-sdk");
assert.equal(process.env.FIRESTORE_EMULATOR_HOST, "127.0.0.1:18137");
assert.equal(process.env.GCLOUD_PROJECT, "demo-attra");
assert.equal(process.env.LIVEKIT_URL, "wss://127.0.0.1:17443");
const { db } = require("../../lib/firebase");
const { attraCall, attraCallStopped, attraCloseRoom } = require("../../lib/calls");
const { Timestamp } = require("firebase-admin/firestore");
const tasks = [];
// Solo la entrega de tareas y de eventos se controla desde el test.
getFunctions().taskQueue = (name) => {
  assert(["locations/europe-west1/functions/attraCloseRoom","locations/europe-west1/functions/attraPilotClose"].includes(name));
  return {enqueue:async(data, opts)=>{
    assert.equal(opts.scheduleTime.getTime(),data.deadline);
    tasks.push(data);
  }};
};
const api = new RoomServiceClient("http://127.0.0.1:17880",
  process.env.LIVEKIT_API_KEY, process.env.LIVEKIT_API_SECRET);
const proxy = https.createServer({
  key:fs.readFileSync(process.env.TEST_KEY_FILE),
  cert:fs.readFileSync(process.env.NODE_EXTRA_CA_CERTS)
},(req,res)=>{
  const post=http.request({hostname:"127.0.0.1",port:17880,path:req.url,headers:req.headers,method:req.method},
    (reply)=>{res.writeHead(reply.statusCode,reply.headers);reply.pipe(res)});
  post.on("error",()=>{res.writeHead(502);res.end()});
  req.pipe(post);
});
const {attraPilot,attraPilotClose}=require("../../lib/pilot");
const {createHash,randomBytes}=require("node:crypto");
const express=require("express");
const web=express();
web.use(express.json({verify:(req,res,b)=>{req.rawBody=b;}}));
web.post("/api/llamada",attraPilot);
const random=()=>randomBytes(32).toString("hex");
async function openPilot(port){
  const passes=[random(),random()], devices=[random(),random()], run=random();
  process.env.ATTRA_PILOT_CONFIG=JSON.stringify({
    run,until:Date.now()+7200000,passes:passes.map(v=>createHash("sha256").update(v).digest("hex")),
    url:process.env.LIVEKIT_URL,key:process.env.LIVEKIT_API_KEY,secret:process.env.LIVEKIT_API_SECRET
  });
  const post=async data=>{
    const r=await fetch("http://127.0.0.1:"+port+"/api/llamada",{method:"POST",
      headers:{"Content-Type":"application/json"},body:JSON.stringify(data)});
    const result=await r.json();
    if(!r.ok)throw Object.assign(new Error("HTTP "+r.status),{code:result.error});
    return result;
  };
  await assert.rejects(post({action:"probe",passes:[random(),passes[1]]}),{code:"permission-denied"});
  assert.equal((await post({action:"probe",passes})).ready,false);
  await attraPilotClose.run({data:tasks.find(t=>t.run===run&&t.check)});
  assert.equal((await post({action:"probe",passes})).ready,true);
  const call=(seat,action,version=1,extra={})=>post({seat,device:devices[Number(seat)-1],action,version,...extra});
  for(const seat of ["1","2"])await call(seat,"claim",0,{pass:passes[Number(seat)-1]});
  await assert.rejects(call("1","claim",0,{device:random(),pass:passes[0]}),{code:"permission-denied"});
  assert.equal((await call("1","read")).paired,true);
  console.log("Piloto HTTP · Sonda de sala, cola local, dos accesos y protección de invitaciones OK");
  return {call,ref:db.doc("attraPilotPrivate/"+run),a:"1",b:"2",run};
}
async function normal(){

  const id = randomUUID();
  const a = "a"+id, b="b"+id;
  const matchId = a+"_"+b;
  const call = (uid,action,version=1,extra={})=>attraCall.run({auth:{uid},data:{action,matchId,version,...extra}});
  const ref = db.doc("attraCalls/"+matchId);
  const batch = db.batch();
  for (const uid of [a,b]) batch.set(db.doc("users/"+uid),{
    onboardingCompleted:true,profileCompleted:true,birthDate:"1994-09-11"
  });
  batch.set(db.doc("matches/"+matchId), {users:[a,b],createdAt:Timestamp.now(),status:"active"});
  await batch.commit();
  return {call,ref,a,b,matchId};
}
async function exercise(video,port) {
  const {call,ref,a,b,matchId,run}=port?await openPilot(port):await normal();
  assert.equal((await call(a,"propose",0,{video,at:0})).phase,"offered");
  assert.equal((await call(b,"accept")).phase,"accepted");
  await assert.rejects(call(a,"token"),{code:"failed-precondition"});
  assert.equal((await call(a,"join")).phase,"accepted");
  const active = await call(b,"join");
  assert.equal(active.endsAt-active.now,180000);
  const tokens = (await Promise.all([a,b].map(uid=>call(uid,"token")))).map(x=>x.token);
  const proc=spawn(process.env.ATTRA_PYTHON||"python3",[path.join(__dirname,"rtc.py")],{stdio:["pipe","pipe","inherit"],
    env:{PATH:process.env.PATH,PYTHONPATH:process.env.PYTHONPATH,HOME:process.env.HOME,NO_PROXY:"localhost,127.0.0.1"}});
  const exit=once(proc,"exit");
  const lines=createInterface({input:proc.stdout})[Symbol.asyncIterator]();
  proc.stdin.end(JSON.stringify({video,tokens})+"\n");
  try{
    const first = await lines.next();
    assert(!first.done,"Fallo de medios");
    const stats=JSON.parse(first.value);
    console.log(video?"VÍDEO":"VOZ",stats);
    const before = await ref.get();
    const room=before.get(port?"state.room":"room");
    assert.equal((await api.listParticipants(room)).length,2);
    assert.equal((await call(a,"extend")).endsAt,active.endsAt);
    const more=await call(b,"extend");
    assert.equal(more.endsAt,active.endsAt+180000);
    assert.equal(tasks.filter(t=>t.room===room).length,2);
    // El vencimiento anterior no puede colgar una llamada ampliada.
    if(port)await attraPilotClose.run({data:{run,room,deadline:Date.now()-1}});
    else await attraCloseRoom.run({data:{matchId,room,deadline:Date.now()-1}});
    assert.equal((await api.listParticipants(room)).length,2);
    const extended=await ref.get();
    assert.equal((await call(a,"leave")).phase,"decision");
    if(!port)await attraCallStopped.run({params:{matchId},data:{before:extended,after:await ref.get()}});
    assert.equal((await lines.next()).value,"CLOSED");
    assert.equal((await exit)[0],0);
    assert.equal((await api.listRooms([room])).length,0);
    assert.equal((await call(a,"voteYes")).phase,"decision");
    assert.equal((await call(b,"read")).voted,false);
    assert.equal((await call(b,video?"voteNo":"voteYes")).phase,video?"closed":"continued");
    console.log("OK · 2 participantes, prórroga, cierre remoto y decisión");
  } finally { if(proc.exitCode===null) proc.kill(); }
}
(async()=>{
  proxy.listen(17443,"127.0.0.1");await once(proxy,"listening");
  const server=web.listen(0,"127.0.0.1");await once(server,"listening");
  try{
    await exercise(false);await exercise(true);
    await exercise(false,server.address().port);await exercise(true,server.address().port);
  }finally {server.close();proxy.close();await db.terminate()}
})().catch(err=>{console.error(err.message,err.stack?.split("\n").slice(1,4));process.exitCode=1;});

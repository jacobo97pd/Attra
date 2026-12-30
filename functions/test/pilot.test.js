const assert = require("node:assert/strict");
const { test } = require("node:test");
const { randomBytes, createHash } = require("node:crypto");
const { TokenVerifier } = require("livekit-server-sdk");
const { pilot, attraPilotClose } = require("../lib/pilot");
const { db } = require("../lib/firebase");

const skip = !/^(127\.0\.0\.1|localhost):[0-9]+$/.test(process.env.FIRESTORE_EMULATOR_HOST||"") || !/^demo-/.test(process.env.GCLOUD_PROJECT||"");
const rand=()=>randomBytes(32).toString("hex");
const hash=v=>createHash("sha256").update(v).digest("hex");
function setup(){
  const invitations=[rand(),rand()];
  const keys={run:rand(),until:Date.now()+7200000,key:"local",secret:rand(),url:"wss://localhost",passes:invitations.map(hash)};
  const devices=[rand(),rand()];
  const jobs={tasks:[],closed:[],async schedule(task){this.tasks.push(task)},async stopRoom(_,name){this.closed.push(name)}};
  const send=(seat,action,extra={})=>pilot({seat:String(seat),action,device:devices[seat-1],version:1,
    ...(action==="claim"?{pass:invitations[seat-1]}:{}),...extra},keys,jobs);
  const ref=db.doc("attraPilotPrivate/"+keys.run);
  return {keys,invitations,devices,jobs,send,ref};
}
const denied={code:"permission-denied"};
test("piloto privado: invitaciones únicas, sin enumerar participantes ni aceptar suplantaciones",{skip},async()=>{
  const {keys,devices,invitations,jobs,ref,send}=setup();
  await assert.rejects(send(1,"read"),denied);
  await assert.rejects(send(1,"claim",{pass:invitations[1]}),denied);
  await assert.rejects(send(3,"claim"),denied);
  assert.equal((await send(1,"claim")).paired,false);
  assert.equal((await send(1,"claim")).paired,false);
  await assert.rejects(send(1,"claim",{device:rand()}),denied);
  await assert.rejects(send(2,"claim",{device:devices[0]}),denied);
  assert.equal((await send(2,"claim")).paired,true);
  assert.equal(jobs.tasks.length,1);
  assert(jobs.tasks[0].purge);
  const values=JSON.stringify((await ref.get()).data());
  for(const secret of [...devices,...invitations,keys.secret])assert(!values.includes(secret));
  keys.until=Date.now()-1;
  await assert.rejects(send(2,"read"),denied);
  const data={...jobs.tasks[0],deadline:keys.until};
  await attraPilotClose.run({data});
  assert.equal((await ref.get()).exists,true);
  await ref.update({expiresAt:new Date(keys.until)});
  await attraPilotClose.run({data});
  assert.equal((await ref.get()).exists,false);
});
test("piloto privado: fallo de cola impide la apertura y la entrada, invitación con dos consentimientos, voz, voto y cierre",{skip},async()=>{
  const {keys,jobs,ref,send}=setup();
  const schedule=jobs.schedule;
  jobs.schedule=async()=>{throw new Error("offline")};
  await assert.rejects(send(1,"claim"),/offline/);
  assert.equal((await ref.get()).exists,false);
  jobs.schedule=schedule;
  for(const i of [1,2])await send(i,"claim");
  await send(1,"propose",{version:0,video:false,at:0});
  await assert.rejects(send(1,"accept"),{code:"failed-precondition"});
  await send(2,"accept");
  await send(1,"join");
  jobs.schedule=async()=>{throw new Error("offline")};
  await assert.rejects(send(2,"join"),/offline/);
  await assert.rejects(send(1,"token"),{code:"failed-precondition"});
  jobs.schedule=schedule;
  const active=await send(2,"join");
  assert.equal(active.endsAt-active.now,180000);
  for(const i of [1,2]){
    const ticket=await send(i,"token");
    const claims=await new TokenVerifier(keys.key,keys.secret).verify(ticket.token);
    assert.deepEqual(claims.video.canPublishSources,["microphone"]);
    assert.equal(claims.sub,"persona-"+(i-1));
  }
  assert.equal((await send(1,"extend")).endsAt,active.endsAt);
  assert.equal((await send(2,"extend")).endsAt,active.endsAt+180000);
  const result=await send(1,"leave");
  assert.equal(jobs.closed.length,1);
  assert.equal(result.phase,"decision");
  await send(1,"voteYes");
  const reply=await send(2,"read");
  assert.equal(reply.voted,false);
  assert(!("votes" in reply));
  assert.equal((await send(2,"voteNo")).phase,"closed");
  await assert.rejects(send(1,"propose",{video:true,at:0}),{code:"failed-precondition"});
});
test("piloto privado: el bloqueo o denuncia cancela el acceso de ambos y detiene la sala",{skip},async()=>{
  for(const action of ["block","report","unmatch"]){
    const {jobs,send,ref}=setup();
    await send(1,"claim");await send(2,"claim");
    await send(2,"propose",{version:0,video:true,at:0});
    await send(1,"accept");await send(1,"join");await send(2,"join");
    await assert.rejects(send(1,"report",{reason:"texto libre"}),denied);
    await send(1,action,{reason:"Identidad falsa"});
    assert.equal(jobs.closed.length,1);
    assert.equal((await ref.get()).get("closed"),true);
    await assert.rejects(send(1,"claim"),denied);
    await assert.rejects(send(2,"token"),denied);
  }
});

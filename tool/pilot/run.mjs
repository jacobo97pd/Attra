import {spawnSync,spawn} from "node:child_process";
import {createHash, randomBytes} from "node:crypto";
import {createServer} from "node:http";
import {existsSync, readFileSync, writeFileSync} from "node:fs";
import {fileURLToPath} from "node:url";
import {setTimeout as delay} from "node:timers/promises";
import {input,password,confirm} from "@inquirer/prompts";
import QRCode from "qrcode";

process.chdir(fileURLToPath(new URL(".", import.meta.url)));
const project="attra-database";
const cli="node_modules/firebase-tools/lib/bin/firebase.js";
const random=()=>randomBytes(32).toString("hex");
const hash=v=>createHash("sha256").update(v).digest("hex");
const command=(args,opts={})=>spawnSync(process.execPath,[cli,...args],{
  shell:false,encoding:"utf8",stdio:"inherit",...opts
});
function run(args){
  if(command(args).status!==0)throw new Error("Operación de Firebase sin completar. Revisa el aviso anterior.");
}
function json(args){
  const r=command([...args,"--json"],{stdio:"pipe"});
  if(r.status!==0)throw new Error("No se pudo completar "+args[0]+". Comprueba tu acceso y el proyecto.");
  return JSON.parse(r.stdout).result;
}
function checkFiles(){
  const cfg=JSON.parse(readFileSync("firebase.json","utf8"));
  if(cfg.functions.length!==1||cfg.functions[0].codebase!=="attra-mobile-pilot"||
      cfg.hosting.public!=="www"||cfg.firestore||cfg.storage||
      cfg.hosting.rewrites[0].function.functionId!=="attraPilot")
    throw new Error("La configuración no corresponde al piloto privado.");
  for(const name of ["www/index.html","www/main.dart.js","server/index.js","server/lib/pilot.js",cli]){
    if(!existsSync(name))throw new Error("Falta "+name+". Extrae el ZIP completo.");
  }
  if(existsSync("server/.env")||existsSync("server/.env."+project))
    throw new Error("Este piloto no requiere archivos .env.");
}
async function present(base,passes,until){
  const path="/"+random();
  const images=await Promise.all(passes.map((pass,i)=>QRCode.toDataURL(base+"/#"+(i+1)+"."+pass,
    {width:380,margin:4,errorCorrectionLevel:"M"})));
  const html=`<!doctype html><html lang="es"><meta charset="utf-8"><title>Attra · Prueba privada</title>
  <style>body{background:#100f18;color:white;font:18px system-ui;margin:0;padding:4vh 5vw;text-align:center}h1{font-size:44px;margin:10px 0}b{color:#b4a1ff}p{line-height:1.55}section{display:flex;justify-content:center;flex-wrap:wrap;gap:4vw}figure{margin:0}img{width:min(38vw,43vh,380px);border-radius:20px;display:block;margin:auto}h2{font-size:23px}</style>
  <h1>attra<b>.</b></h1><p>Escanea un QR distinto con la cámara de cada iPhone. Abre Safari y pulsa «Emparejar este iPhone».<br>
  <b>Caducan a las ${new Date(until).toLocaleTimeString("es-ES",{hour:"2-digit",minute:"2-digit"})}</b> según el reloj del equipo.</p>
  <section>${images.map((img,i)=>`<figure><img alt="Invitación privada ${i+1}" src="${img}"><h2>iPhone ${i+1}</h2></figure>`).join("")}</section>
  <p>Cuando aparezca «emparejados», propón una llamada en el iPhone 1. Acéptala en el iPhone 2. Entrad los dos.<br>Para probar vídeo después, elegid «Quiero repetir» los dos. Usad auriculares si estáis cerca.</p>
  <p><b>Solo para los dos participantes.</b> No compartas capturas de estos códigos.</p></html>`;
  const server=createServer((req,res)=>{
    if(req.url!==path||req.method!=="GET"||req.headers.host!=="127.0.0.1:"+server.address().port){
      res.writeHead(404);res.end();return;
    }
    res.writeHead(200,{"Cache-Control":"no-store","Content-Type":"text/html; charset=utf-8",
      "Referrer-Policy":"no-referrer","Content-Security-Policy":"default-src 'none'; img-src data:; style-src 'unsafe-inline'; frame-ancestors 'none'"});
    res.end(html);
  });
  server.listen(0,"127.0.0.1",()=>{
    const address="http://127.0.0.1:"+server.address().port+path;
    console.log("Abre esta dirección solo en este equipo para ver los QR.\n"+address);
    const [bin,...args]=process.platform==="win32"?["rundll32.exe","url.dll,FileProtocolHandler",address]:
      [process.platform==="darwin"?"open":"xdg-open",address];
    const browser=spawn(bin,args,{detached:true,stdio:"ignore"});
    browser.on("error",()=>{});browser.unref();
    console.log("Ctrl+C cierra el visor de QR. La prueba en los móviles caduca automáticamente.");
    setTimeout(()=>server.close(),Math.max(1,until-Date.now())).unref();
  });
}

async function start(){
  checkFiles();
  if(process.argv.includes("--check")){
    const link=await QRCode.toDataURL("https://example.invalid/#1."+random());
    if(!link.startsWith("data:image/png"))throw new Error("Fallo al crear el QR");
    run(["--version"]);console.log("Paquete de piloto correcto. No se ha desplegado nada.");return;
  }
  console.log("\nAttra · Prueba entre dos móviles · Firebase "+project);
  console.log("Utiliza una clave exclusiva de prueba de LiveKit Cloud. No se modificarán los perfiles ni el sitio principal.");
  if(!json(["login:list"])?.length)run(["login"]);
  const selected=json(["projects:list"])?.find(x=>x.projectId===project);
  if(!selected)throw new Error("La cuenta de Firebase no tiene acceso al proyecto "+project+".");
  const projectNumber=String(selected.projectNumber);
  if(!/^[1-9][0-9]{4,19}$/.test(projectNumber))throw new Error("No se pudo identificar la cuenta de ejecución de Firebase.");
  const databases=json(["firestore:databases:list","--project",project]);
  if(!JSON.stringify(databases??[]).includes("/databases/attra-database"))
    throw new Error("No se encuentra la base de datos attra-database. Comprueba los permisos y el nombre.");
  const url=(await input({message:"URL de LiveKit Cloud (wss://…livekit.cloud)",validate:v=>
    /^wss:\/\/[a-z\d-]+\.livekit\.cloud\/?$/i.test(v.trim())||"Usa la URL wss del proyecto de LiveKit Cloud."})).trim().replace(/\/$/,"");
  const key=(await password({message:"API key del piloto",mask:"•"})).trim();
  const secret=(await password({message:"API secret del piloto",mask:"•"})).trim();
  if(!key||secret.length<20)throw new Error("Falta una credencial válida.");
  console.log("El instalador autorizará a "+projectNumber+"-compute@developer.gserviceaccount.com en la cola y la función de cierre del piloto.");
  console.log("La página de acceso será pública y temporal. Cada invitación privada se vincula a una pestaña de Safari. Las funciones y el secreto persistirán.");
  if(!await confirm({message:"¿Desplegar las dos funciones del piloto, crear su secreto y abrir un canal temporal de dos horas en "+project+"? Los proveedores pueden cobrar por uso. Si ya hay otro piloto, se sustituirá.",default:false}))return;
  // El número público del proyecto permite limitar el acceso al cierre. Ninguna clave va en este archivo.
  writeFileSync("server/index.js", '"use strict";\nprocess.env.ATTRA_PILOT_PROJECT_NUMBER="'+projectNumber+'";\nconst {attraPilot,attraPilotClose}=require("./lib/pilot");\nmodule.exports={attraPilot,attraPilotClose};\n');
  const passes=[random(),random()];
  const until=Date.now()+7200000;
  const cfg={run:random(),until,passes:passes.map(hash),url,key,secret};
  const scope=["--project",project,"--config","firebase.json"];
  console.log("Configurando el secreto privado de Functions…");
  const result=command(["functions:secrets:set","ATTRA_PILOT_CONFIG","--data-file","-","--non-interactive",...scope],
    {input:JSON.stringify(cfg),stdio:"pipe"});
  // El CLI puede pedir purgar versiones antiguas tras crear una nueva. La
  // actualización se limita al piloto y no borra versiones de otros servicios.
  if(result.status!==0&&!/Created a new secret version .*ATTRA_PILOT_CONFIG\/versions\/\d+/.test(result.stdout))
    throw new Error("No se pudo configurar Secret Manager. Revisa facturación y permisos. No envíes credenciales ni registros por chat.");
  run(["deploy","--only","functions:attra-mobile-pilot:attraPilot,functions:attra-mobile-pilot:attraPilotClose",...scope]);
  const deployed=json(["hosting:channel:deploy","attra-llamadas","--expires","2h","--no-authorized-domains",...scope]);
  const base=Object.values(deployed||{})[0]?.url?.replace(/\/$/,"");
  if(!/^https:\/\/[a-z0-9-]+\.web\.app$/i.test(base))throw new Error("Firebase no devolvió el canal HTTPS de prueba.");
  console.log("Comprobando Firestore, LiveKit y el cierre remoto de las salas…");
  for(let n=0;n<16;n++){
    if(n)await delay(4000);
    const r=await fetch(base+"/api/llamada",{method:"POST",headers:{"content-type":"application/json"},
      redirect:"error",body:JSON.stringify({action:"probe",passes}),signal:AbortSignal.timeout(45000)});
    if(r.ok&&(await r.json()).ready){
      if(until<Date.now()+180000)throw new Error("Queda poco tiempo de prueba. Vuelve a abrir el asistente.");
      console.log("Prueba lista. Los enlaces no activan por sí solos la cámara ni el micrófono.");
      return present(base,passes,until);
    }
    if(!r.ok&&n>=2)throw new Error("La comprobación del servidor falló ("+r.status+"). Revisa el acceso a LiveKit, la base y los permisos de Cloud Tasks.");
  }
  throw new Error("No llegó la tarea de control. Revisa el destino privado de attraPilotClose y su identidad de invocación.");
}
start().catch(e=>{console.error(e.name==="ExitPromptError"?"Cancelado.":e.message);process.exitCode=1;});

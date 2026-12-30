// Ejecutar después de compilar el cliente específico y las funciones.
import {cpSync, existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync} from "node:fs";
import {fileURLToPath} from "node:url";
process.chdir(fileURLToPath(new URL(".", import.meta.url)));
const read = p => readFileSync(p, "utf8");
const out = "../../build/pilot-web";
const f = "../../functions";
if (!existsSync(out + "/main.dart.js") || !existsSync(f + "/lib/pilot.js")) throw Error("Falta compilar el piloto.");
for (const name of ["www", "server"]) {
  if (existsSync(name) && readdirSync(name).length) throw Error("Mueve la carpeta "+name+" antes de volver a empaquetar.");
}
mkdirSync("server/lib", {recursive:true});
for (const name of ["pilot","calls","common","ids","callFlow","profileCards","firebase"]) {
  cpSync(f + "/lib/" + name + ".js","server/lib/" + name + ".js");
}
const manifest = JSON.parse(read(f + "/package.json"));
delete manifest.scripts;
manifest.description = "Attra · Piloto de voz y vídeo";
manifest.main = "index.js";
writeFileSync("server/package.json", JSON.stringify(manifest,null,2)+"\n");
cpSync(f + "/package-lock.json","server/package-lock.json");
writeFileSync("server/index.js", '"use strict";\nconst {attraPilot,attraPilotClose}=require("./lib/pilot");\nmodule.exports={attraPilot,attraPilotClose};\n');
for(const name of ["flutter.js","flutter_bootstrap.js","flutter_service_worker.js","main.dart.js","version.json","icons","favicon.png","manifest.json",
 "assets/AssetManifest.bin","assets/AssetManifest.bin.json","assets/FontManifest.json","assets/NOTICES","assets/assets/mercurio","assets/assets/fonts","assets/fonts","assets/packages/cupertino_icons","assets/shaders",
 "canvaskit/canvaskit.js","canvaskit/canvaskit.wasm","canvaskit/chromium/canvaskit.js","canvaskit/chromium/canvaskit.wasm"]){
  cpSync(out+"/"+name,"www/"+name,{recursive:true});
}
writeFileSync("www/index.html",read(out+"/index.html").replace("<html>",'<html lang="es">').replace("<title>attra</title>",
  '<title>Attra · Llamada privada</title>\n  <meta name="referrer" content="no-referrer">\n  <meta name="robots" content="noindex,nofollow">'));
console.log("Piloto empaquetado. Ejecuta node run.mjs --check tras instalar dependencias.");

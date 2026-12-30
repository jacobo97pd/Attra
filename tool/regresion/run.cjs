'use strict';
// Laboratorio desechable local de Attra 1.0.94. Node 24, sin npm ni credenciales.
const fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const {spawnSync}=require('node:child_process');
const root=path.resolve(process.argv[2]||'.');
const project=path.join(root,'functions');
const input=path.join(project,'test','fakeFirestore.js');
if(!fs.existsSync(input)||!fs.existsSync(path.join(project,'src','datePlans.ts'))){
 console.error('Uso: node run.cjs "/ruta/a/Attra"  (carpeta con functions/ y pubspec.yaml)');process.exit(2);
}
if(Number(process.versions.node.split('.')[0])<24){console.error('Usa Node 24 para esta prueba.');process.exit(2)}
const wd=fs.mkdtempSync(path.join(os.tmpdir(),'attra-qa-'));
function run(args){
 const env={...process.env};
 for(const k of Object.keys(env))if(/^(NODE_OPTIONS|NODE_PATH|GOOGLE_APPLICATION_CREDENTIALS|FIREBASE_CONFIG|FIRESTORE_EMULATOR_HOST)$/i.test(k))delete env[k];
 const result=spawnSync(process.execPath,args,{cwd:wd,stdio:'inherit',env});
 if(result.error)throw result.error;
 return result.status??2;
}
try{
 for(const d of ['src','test','lib'])fs.mkdirSync(path.join(wd,d));
 for(const f of fs.readdirSync(path.join(project,'src')).filter(x=>x.endsWith('.ts')))
   fs.copyFileSync(path.join(project,'src',f),path.join(wd,'src',f));
 for(const f of ['offline.cjs','transpile.cjs','auditoria.test.js'])
   fs.copyFileSync(path.join(__dirname,f),path.join(wd,f.endsWith('.js')?'test':'',f));
 let fake=fs.readFileSync(input,'utf8');
 const start='if (op === "array-contains")';
 if(!fake.includes('op === "in"')){
   if(!fake.includes(start))throw Error('Versión incompatible del simulador fakeFirestore');
   fake=fake.replace(start,'if (op === "in") return value.includes(v);\n      '+start);
 }
 fs.writeFileSync(path.join(wd,'test','fakeFirestore.js'),fake);
 process.exitCode=run(['transpile.cjs'])||run(['--require','./offline.cjs','--test','--test-reporter=spec','test/auditoria.test.js']);
}finally{fs.rmSync(wd,{recursive:true,force:true})}

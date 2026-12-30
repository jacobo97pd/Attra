const {stripTypeScriptTypes}=require("node:module"),fs=require('fs');
for (const name of fs.readdirSync('src').filter(x=>x.endsWith('.ts'))){
let code=stripTypeScriptTypes(fs.readFileSync('src/'+name,'utf8'),{mode:'transform'});
let vars=[];
code=code.replace(/import\s*\{([^}]+)\}\s*from\s*["']([^"']+)['"];?/g,(_,v,s)=>'const {' +v.replace(/\s+as\s+/g,': ')+'}=require("'+s+'");')
.replace(/export\s*\{([^}]+)\}\s*from\s*["']([^"']+)['"];?/g,(_,v,s)=>v.split(',').map(t=>t.trim()).filter(Boolean).map(t=>'exports.'+t+'=require("'+s+'").'+t+';').join('\n'))
.replace(/export\s*\{\s*\};?/g,'')
.replace(/export ((?:async )?(?:const|let|var|function|class)) (\w+)/g,(_,k,v)=>{vars.push(v);return k+' '+v});
fs.writeFileSync('lib/'+name.replace('.ts','.js'),code+'\nObject.assign(exports,{'+vars.join(',')+'});');
}

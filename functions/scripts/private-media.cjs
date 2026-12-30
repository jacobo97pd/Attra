'use strict';
// Auditoría por defecto. No escribe salvo con proyecto y confirmación explícitos.
// Revoca enlaces de objetos antiguos. No imprime identificadores, URLs ni mensajes.
const { initializeApp } = require('firebase-admin/app');
const { getStorage } = require('firebase-admin/storage');
const { getFirestore, FieldPath } = require('firebase-admin/firestore');

async function main() {
  const projectId = process.env.ATTRA_PROJECT;
  const bucketName = process.env.ATTRA_BUCKET;
  const apply = process.argv.includes('--apply');
  if (!projectId || !bucketName || ![projectId+'.firebasestorage.app',projectId+'.appspot.com'].includes(bucketName)) {
    throw Error('Define ATTRA_PROJECT y ATTRA_BUCKET para el mismo proyecto.');
  }
  if (apply && process.env.CONFIRM_PROJECT !== projectId) throw Error('Falta CONFIRM_PROJECT.');
  const app = initializeApp({projectId,storageBucket:bucketName});
  const db = getFirestore(app,'attra-database');
  const bucket = getStorage(app).bucket();
  const report = {apply, examined:0, persisted:0, tokens:0, absent:0, invalid:0, changed:0};
  const query = db.collectionGroup('messages').orderBy(FieldPath.documentId()).limit(100);
  let page = await query.get();
  while (!page.empty) {
    for (const msg of page.docs) {
      const match = /^chats\/([^/]+)\/messages\/[^/]+$/.exec(msg.ref.path);
      if (!match) continue;
      const data = msg.data();
      const folder = ({image:'images', voice_note:'voice', bomb_image:'bombs'})[data.type];
      if (!folder || !data.media) continue;
      report.examined++;
      const path=data.media.storagePath;
      const prefix='chats/'+match[1]+'/'+folder+'/'+data.senderId+'/';
      if (typeof path!=='string' || !path.startsWith(prefix) ||
          !path.slice(prefix.length) || path.slice(prefix.length).includes('/')) {
        report.invalid++;continue;
      }
      const fields=['media.downloadUrl','media.thumbnailUrl','mediaUrl'].filter(
        key=>key==='mediaUrl'?data.mediaUrl:data.media[key.split('.')[1]]);
      if(fields.length)report.persisted++;
      const object=bucket.file(path);
      let token=false;
      try {
        const [meta]=await object.getMetadata();
        token=!!meta.metadata?.firebaseStorageDownloadTokens;
        if(token){
          report.tokens++;
          if(apply)await object.setMetadata({metadata:{firebaseStorageDownloadTokens:null}},
            {ifMetagenerationMatch:meta.metageneration});
        }
      } catch(e) {if(Number(e.code)===404)report.absent++;else throw e}
      if(apply && fields.length) await msg.ref.update(Object.fromEntries(fields.map(k=>[k,null])),
        {lastUpdateTime:msg.updateTime});
      if(apply && (token||fields.length))report.changed++;
    }
    page=await query.startAfter(page.docs.at(-1)).get();
  }
  console.log(JSON.stringify(report));
  if(report.invalid)process.exitCode=2;
}
main().catch(e=>{console.error('Migración interrumpida',e.code||'configuración o permisos');process.exitCode=1});


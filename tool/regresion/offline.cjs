const moduleApi=require("node:module"), orig=moduleApi._load;
const forbidden=()=>{throw new Error('OFFLINE_UNSUPPORTED')};
global.fetch=forbidden;
class Timestamp{
 constructor(seconds,nanoseconds=0){if(seconds< -62135596800 || seconds>253402300799)throw Error('range');Object.assign(this,{seconds,nanoseconds})}
 static fromMillis(n){return new Timestamp(Math.floor(n/1000),Math.floor((n-Math.floor(n/1000)*1000)*1e6))}
 static fromDate(d){return this.fromMillis(d.getTime())}
 static now(){return this.fromMillis(Date.now())}
 toMillis(){return this.seconds*1000+this.nanoseconds/1e6}
 toDate(){return new Date(this.toMillis())}
}
let seq=0;
class Ref{constructor(path){this.path=path;this.id=path.split('/').at(-1)}}
class DocumentReference extends Ref{
 get parent(){return new CollectionReference(this.path.split('/').slice(0,-1).join('/'))}
 collection(n){return new CollectionReference(this.path+'/'+n)}
 get(){forbidden()} set(){forbidden()} update(){forbidden()} delete(){forbidden()} create(){forbidden()}
}
class Query extends Ref{where(){forbidden()}orderBy(){forbidden()}get(){forbidden()}}
class CollectionReference extends Query{
 get parent(){return this.path.includes('/')?new DocumentReference(this.path.split('/').slice(0,-1).join('/')):null}
 doc(n){return new DocumentReference(this.path+'/'+(n||'auto'+(++seq)))}add(){forbidden()}
}
const db={collection:n=>new CollectionReference(n),doc:n=>new DocumentReference(n),runTransaction:forbidden,batch:forbidden,getAll:forbidden};
const FieldValue=Object.fromEntries(['increment','serverTimestamp','arrayUnion','arrayRemove','delete'].map(k=>[k,(...args)=>({_methodName:'FieldValue.'+k,args})]));
class HttpsError extends Error{constructor(code,msg,details){super(msg);Object.assign(this,{code,details})}}
const wrap=(...args)=>{const f=args.at(-1);f.run=f;return f};
const stub={initializeApp:()=>({}),getFirestore:()=>db,Timestamp,FieldValue,FieldPath:{documentId:()=>'__name__'},DocumentReference,CollectionReference,Query,HttpsError,getMessaging:()=>({sendEachForMulticast:async(data)=>{globalThis.testOutbox.push(data);return {responses:data.tokens.map(()=>({success:true}))}}}),getStorage:forbidden,GoogleAuth:class {},setGlobalOptions:()=>{},...Object.fromEntries(['onDocumentCreated','onDocumentDeleted','onDocumentWritten','onSchedule','onCall','onRequest','onMessagePublished'].map(k=>[k,wrap]))};
moduleApi._load=function(path,...a){if(path.startsWith("firebase-")||path==="google-auth-library")return stub;return orig.call(this,path,...a)};

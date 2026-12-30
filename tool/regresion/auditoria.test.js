/**
 * Pruebas de contrato propuestas para Attra 1.0.94.
 * Las aserciones expresan el resultado deseado. Usar solo en el laboratorio local incluido.
 * Todos los identificadores, usuarios y datos son ficticios.
 */
const {test,afterEach,mock}=require('node:test');
const assert=require('node:assert/strict');
const {Timestamp}=require('firebase-admin/firestore');
const {installFakeFirestore}=require('./fakeFirestore');
const {sendAttra}=require('../lib/attras');
const {sendLike,passProfile}=require('../lib/likes');
const {replyToStory}=require('../lib/stories');
const {publicDocsFor}=require('../lib/discovery');
const {createDatePlanProposal,generateDatePlanSuggestions,voteDatePlan}=require('../lib/datePlans');
const {commonCategories}=require('../lib/datePlanRules');
const {respondCheckIn,sendSafeDateAlert,stopLiveLocation,safeDateLiveLocationSweep}=require('../lib/safedate');
const {onMessageCreated}=require('../lib/notifications');
const {sendMessage,markMessagesAsRead}=require('../lib/chat');
afterEach(()=>mock.restoreAll());
const stamp=(delta)=>Timestamp.fromMillis(Date.now()+delta);
const call=(fn,data,uid='a')=>fn.run({auth:{uid},data});
const profile={onboardingCompleted:true,profileCompleted:true,profile:{displayName:'Ana',birthDate:Timestamp.fromDate(new Date('1991-04-04T12:00Z'))}};
const flags={date_plans_enabled:true,feature_safedate_enabled:true,feature_safedate_discreet_alert_enabled:true,feature_safedate_checkins_enabled:true};
const pair={users:['a','b'],status:'active',matchId:'a_b'};
const plan={ownerUserId:'a',status:'active',trustedContactIds:['c']};
function setup(extra={}){
 globalThis.testOutbox=[];
 return installFakeFirestore(mock,{'users/a':profile,'users/b':{...profile,profile:{...profile.profile,displayName:'Bea'}},'config/featureFlags':flags,'attraWallets/a':{balance:3},'safeDatePlans/p':plan,...extra});
}
const chat={'chats/a_b':pair,'matches/a_b':pair};
const create={chatId:'a_b',options:[{title:'Paseo el sábado'}]};
const story={ownerUid:'b',status:'active',expiresAt:stamp(60000)};
function expense(docs){return [...docs.keys()].some(k=>k.startsWith('attraLedger/'))}
test('C01 · control: un Attra a un perfil real deja un solo apunte si se reintenta',async()=>{
 const {docs}=setup();
 await call(sendAttra,{toUid:'b'});await call(sendAttra,{toUid:'b'});
 assert.equal([...docs.keys()].filter(k=>k.startsWith('attraLedger/')).length,1);
});
test('C02 · control: la ficha privada por relación omite la posición',()=>{
 const {card}=publicDocsFor('a',{...profile,location:{latitude:10.12,longitude:10.11}},false);
 assert.ok(card);assert.equal(card.geo,undefined);
});
test('C03 · control: dos propuestas vigentes mantienen el límite',async()=>{
 const d={status:'pending',expiresAt:stamp(60000)};
 setup({...chat,'matches/a_b/datePlans/u':d,'matches/a_b/datePlans/v':d});
 await assert.rejects(call(createDatePlanProposal,create),{code:'resource-exhausted'});
});
test('C04 · control: una respuesta a una historia con like mutuo vigente sí crea match',async()=>{
 setup({'stories/s':story,'likes/b_a':{fromUid:'b',toUid:'a',status:'active'}});
 assert.equal((await call(replyToStory,{storyId:'s',text:'Hola'})).outcome,'matched');
});
test('R01 · un perfil de demostración no consume saldo',async()=>{
 const {docs}=setup({'seed_profiles/demo':{isBot:true}});
 try {await call(sendAttra,{toUid:'demo'})}catch(e){assert.ok(['failed-precondition','not-found','permission-denied'].includes(e.code))}
 assert.equal(expense(docs),false,'Se registró gasto de Attra para una ficha ficticia');
});
test('R02 · una selfie pendiente no se anuncia como verificada',()=>{
 const {listing}=publicDocsFor('a',{...profile,verification:{liveSelfiePublicPhotoUrl:'https://example.invalid/selfie.jpg',liveSelfieVerified:false}},false);
 assert.ok(listing);assert.notEqual(listing.verified,true);
});
test('R03 · un rasgo oculto y reservado a filtros no se entrega en la ficha de descubrimiento',()=>{
 const {listing}=publicDocsFor('a',{...profile,profile:{...profile.profile,religion:'valor_de_prueba'},profileVisibility:{fields:{religion:{visibleInProfile:false,useForFilters:true,useForMatching:false}}}},false);
 assert.ok(listing);assert.equal(JSON.stringify(listing).includes('valor_de_prueba'),false);
});
test('R04 · no usar ubicación para recomendar y ocultar posición excluye geo de la ficha de descubrimiento',()=>{
 const {listing}=publicDocsFor('a',{...profile,location:{latitude:10.123,longitude:11.456},settings:{'location.useForMatching':false,'location.showOnProfile':false,'privacy.showDistance':false}},false);
 assert.ok(listing);assert.equal(listing.geo,undefined);
});
test('R05 · el opt-out de mensajes impide que se solicite un push',async()=>{
 const {docs}=setup({...chat,'users/b':{...profile,settings:{'notifications.messagesPush':false},fcmTokens:['token-local-no-utilizable']}});
 await onMessageCreated.run({params:{chatId:'a_b'},data:{data:()=>({senderId:'a',receiverId:'b',text:'Solo pruebas',type:'text'})}});
 assert.ok([...docs.keys()].some(k=>k.startsWith('notifications/b/items/')));
 assert.equal(globalThis.testOutbox.length,0);
});
test('R06 · dos propuestas caducadas dejan crear una manual',async()=>{
 const d={users:['a','b'],status:'pending',expiresAt:stamp(-60000)};
 setup({...chat,'matches/a_b/datePlans/u':d,'matches/a_b/datePlans/v':d});
 assert.ok((await call(createDatePlanProposal,create)).planId);
});
test('R07 · dos propuestas caducadas dejan generar alternativas',async()=>{
 const d={users:['a','b'],status:'pending',expiresAt:stamp(-60000)};
 setup({...chat,'matches/a_b/datePlans/u':d,'matches/a_b/datePlans/v':d});
 assert.ok((await call(generateDatePlanSuggestions,{chatId:'a_b'})).planId);
});
test('R08 · pedir un paseo por el monte no implica querer café por la sílaba «te»',()=>{
 assert.equal(commonCategories([],[],['Un paseo por el monte']).includes('cafe'),false);
});
test('R09 · un like cancelado no cuenta como reciprocidad en historias',async()=>{
 const {docs}=setup({'stories/s':story,'likes/b_a':{fromUid:'b',toUid:'a',status:'active'}});
 await call(passProfile,{toUid:'b'});
 assert.equal(docs.get('likes/b_a').status,'cancelled');
 await call(replyToStory,{storyId:'s',text:'Hola'});
 assert.equal(docs.has('matches/a_b'),false);
});
test('R10 · una historia caducada y pendiente de limpieza no genera gasto',async()=>{
 const {docs}=setup({'stories/s':{...story,expiresAt:stamp(-60000)}});
 try{await call(replyToStory,{storyId:'s',text:'Hola',asAttra:true})}catch(e){assert.ok(['failed-precondition','not-found'].includes(e.code))}
 assert.equal(expense(docs),false);
});
test('R11 · posponer un control programa un nuevo aviso futuro',async()=>{
 const key='safeDatePlans/p/checkIns/x';
 const {docs}=setup({[key]:{ownerUserId:'a',status:'missed',dueAt:stamp(-3600000),reminderCount:2}});
 await call(respondCheckIn,{planId:'p',checkInId:'x',response:'remind_later'});
 const d=docs.get(key);assert.ok((d.nextReminderAt??d.dueAt).toMillis()>Date.now(),'El control sigue vencido');
});
test('R12 · desactivar SafeDate permite detener una ubicación anterior',async()=>{
 const key='safeDateLiveLocations/p';
 const {docs}=setup({'config/featureFlags':{feature_safedate_enabled:false},[key]:{ownerUserId:'a',expiresAt:stamp(60000)}});
 await call(stopLiveLocation,{planId:'p'});
 assert.equal(docs.has(key),false);
});
test('R13 · el barrido de ubicaciones caducadas sigue activo al desactivar SafeDate',async()=>{
 const key='safeDateLiveLocations/p';
 const {docs}=setup({'config/featureFlags':{feature_safedate_enabled:false},[key]:{ownerUserId:'a',expiresAt:stamp(-60000)}});
 await safeDateLiveLocationSweep.run({});
 assert.equal(docs.has(key),false);
});
test('R14 · una alerta sin entrega devuelve al móvil un estado explícito de no entrega',async()=>{
 const {docs}=setup();
 const result=await call(sendSafeDateAlert,{planId:'p',type:'silent_alert'});
 const d=docs.get('safeDatePlans/p/alerts/'+result.alertId);
 assert.ok(d);if(d.outboundDelivered!==true)assert.equal(result.outboundDelivered,false);
});
test('R15 · un mensaje posterior a confirmar un plan respeta el progreso del match',async()=>{
 const {docs}=setup({...chat,'chats/a_b':{...pair,journeyStatus:'conversation_active',realMessageCount:8},'matches/a_b/datePlans/q':{users:['a','b'],options:[{id:'uno'}],status:'pending',expiresAt:stamp(60000)}});
 for(const uid of ['a','b'])await call(voteDatePlan,{chatId:'a_b',planId:'q',voteType:'like',optionId:'uno'},uid);
 assert.equal(docs.get('matches/a_b').journeyStatus,'date_accepted');
 await call(sendMessage,{chatId:'a_b',text:'Hasta el sábado'});
 assert.equal(docs.get('matches/a_b').journeyStatus,'date_accepted');
});
test('R16 · con confirmaciones apagadas se limpia el contador sin publicar leído',async()=>{
 const key='chats/a_b/messages/m';
 const {docs}=setup({...chat,'users/a':{...profile,settings:{'privacy.readReceipts':false}},[key]:{receiverId:'a',senderId:'b',status:'sent'}});
 await call(markMessagesAsRead,{chatId:'a_b'});
 assert.notEqual(docs.get(key).status,'read');
});

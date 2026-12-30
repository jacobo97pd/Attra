"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const {preferenceRank, buildDiscoveryDoc} = require("../lib/discovery.js");
const {retiredMedia} = require("../lib/retireProfileMedia.js");
const {moderateComment} = require("../lib/moderation.js");
const {wantsPush} = require("../lib/notifications.js");

test("El detalle opcional ordena y no excluye", () => {
  const want = {eyes:"green", hair:"brown", tattoos:"some"};
  const user = {appearance:{eyeColor:"green",hairColor:"brown"}};
  assert.equal(preferenceRank(user, want, new Set()), 2);
  assert.equal(preferenceRank({}, want, new Set()), 0);
  assert.equal(preferenceRank(user, want, new Set(["tattoos"])), null);
  assert.equal(preferenceRank(user, want, new Set(["eyes"])), 1);
});
test("Cada campo respeta el permiso de filtro, incluso si es visible", () => {
  const user = {appearance:{hairColor:"brown"},profileVisibility:{fields:{hair:{visibleInProfile:true,useForFilters:false}}}};
  assert.equal(preferenceRank(user, {hair:"brown"}, new Set(["hair"])), null);
  assert.equal(preferenceRank(user, {hair:"brown"}, new Set()), 0);
});
test("Preferencias sensibles requieren consentimiento y se pueden revocar", () => {
  const fields={};
  const user={profileVisibility:{fields}, profile:{religion:"catholic"}, lifestyle:{religion:"catholic"}};
  const rank=()=>preferenceRank(user,{religion:"catholic"},new Set(["religion"]));
  assert.equal(rank(),null);
  fields.religion={visibleInProfile:false,useForFilters:true};
  assert.equal(rank(),0);
  fields.religion.useForFilters=false;
  assert.equal(rank(),null);
});
test("La aprobación de una foto no verifica su sustituta", () => {
  const u={onboardingCompleted:true,profileCompleted:true,profile:{displayName:"Ana",gender:"female",age:28},
    verification:{liveSelfiePublicPhotoUrl:"old"}, identityReview:{status:"approved",photoUrl:"old"}};
  assert.equal(buildDiscoveryDoc("ana",u,false).verified,true);
  u.verification.liveSelfiePublicPhotoUrl="new";
  assert.notEqual(buildDiscoveryDoc("ana",u,false).verified,true);
});
test("La limpieza no toca rutas ajenas, activas, ni repetidas", () => {
  const path="users/a/public/additional/p.jpg", voice="users/a/public/intro/a.m4a";
  const before={photos:[path,path,"users/b/public/additional/x","users/a/private/x"].map(storagePath=>({storagePath})),profile:{introAudio:{storagePath:voice}}};
  assert.deepEqual(retiredMedia("a",before,{photos:[{storagePath:path}]}),[voice]);
  assert.deepEqual(retiredMedia("a",before,before),[]);
});
test("El silencio nocturno considera el horario de verano e invierno de Madrid", () => {
  const s={"notifications.quietHours":true};
  assert.equal(wantsPush("new_message",s,new Date("2026-07-01T20:30:00Z")),false);
  assert.equal(wantsPush("new_message",s,new Date("2026-12-01T20:30:00Z")),true);
  assert.equal(wantsPush("come_back",{}),false);
  assert.equal(wantsPush("safedate_checkin",s,new Date("2026-12-01T23:30:00Z")),true);
});
test("El filtro básico distingue una amenaza de una invitación a tomar café", () => {
  assert.equal(moderateComment("¡TE VOY A MATAR!").status,"rejected");
  assert.equal(moderateComment("¿Nos tomamos un café?").status,"approved");
});

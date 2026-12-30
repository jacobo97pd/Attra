"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const {
  initialCall,
  stepCall,
  expireCall,
  publicCall,
} = require("../lib/callFlow.js");
const { makeCallToken, attraCall } = require("../lib/calls.js");
const { TokenVerifier } = require("livekit-server-sdk");
const { db } = require("../lib/firebase.js");
const { pilotWeek } = require("../lib/attras.js");
const { Timestamp } = require("firebase-admin/firestore");
const {
  sendMessage,
  sendMediaMessage,
  replyToStory,
  startChatGame,
} = require("../lib/retiredChat.js");
const now = Date.now();
const step = (s, action, uid = "a", time = now, args = {}) =>
  stepCall(
    s,
    uid,
    { action, version: s.version, ...args },
    time,
    "room" + s.version,
  );
const initial = initialCall(["a", "b"], "one");
const offered = step(initial, "propose", "a", now, { at: 0, video: false });
const accepted = step(offered, "accept", "b");
const active = step(step(accepted, "join"), "join", "b");
test("Requiere pertenencia, propuesta válida y consentimiento de la otra persona", () => {
  assert.throws(() => step(initial, "read", "x"));
  assert.throws(() =>
    step(initial, "propose", "a", now, { at: now - 600000, video: true }),
  );
  assert.throws(() => step(initial, "propose", "a", now, { at: 0 }));
  assert.throws(() => step(offered, "accept"));
  assert.throws(() => step(offered, "join", "b"));
  assert.throws(() => step(accepted, "token"));
  assert.equal(step(offered, "decline", "b").phase, "idle");
  assert.equal(step(accepted, "cancel").phase, "idle");
  assert.equal(step(initial, "read"), initial);
});
test("Una contrapropuesta invalida la aceptación anterior y respeta el horario", () => {
  const proposal = step(offered, "propose", "b", now, {
    at: now + 3600000,
    video: true,
  });
  assert.equal(proposal.version, 2);
  assert.throws(() => step(proposal, "accept", "a", now, { version: 1 }));
  const scheduled = step(proposal, "accept");
  assert.throws(() => step(scheduled, "join"));
  assert.equal(step(scheduled, "join", "b", scheduled.at).phase, "accepted");
  assert.equal(expireCall(scheduled, scheduled.at + 600000).phase, "idle");
});
test("La espera caduca y el reloj arranca solo con dos confirmaciones recientes", () => {
  const waiting = step(accepted, "join");
  assert.equal(step(waiting, "join"), waiting);
  assert.throws(() => step(waiting, "token"));
  assert.deepEqual(step(waiting, "join", "b", now + 91000).ready, ["b"]);
  assert.equal(active.endsAt, now + 180000);
  assert.equal(expireCall(active, active.endsAt).phase, "decision");
  assert.throws(() => step(active, "token", "a", active.endsAt));
});
test("Prórroga recíproca sin créditos por pulsar dos veces", () => {
  const once = step(active, "extend");
  assert.equal(step(once, "extend"), once);
  assert.equal(once.endsAt, active.endsAt);
  const extended = step(once, "extend", "b");
  assert.equal(extended.endsAt, now + 360000);
  assert.equal(expireCall(extended, active.endsAt).phase, "active");
  assert.deepEqual(extended.extensions, []);
});
test("Decisión privada sin revelar la primera respuesta", () => {
  const end = step(active, "leave", "b");
  const no = step(end, "voteNo");
  const yes = step(end, "voteYes");
  assert.deepEqual(publicCall(no, "b", now), publicCall(yes, "b", now));
  assert.equal(publicCall(no, "a", now).voted, true);
  assert.equal(publicCall(no, "b", now).voted, false);
  assert.throws(() => step(yes, "voteYes"));
  assert.equal(step(no, "voteYes", "b").phase, "closed");
  assert.equal(step(yes, "voteYes", "b").phase, "continued");
  assert.throws(() => step(end, "token"));
  assert.equal(expireCall(end, now + 7 * 86400000).phase, "closed");
});
test("No se pueden emitir tokens ni propuestas ilimitados", () => {
  let s = active;
  for (let i = 0; i < 12; i++) s = step(s, "token");
  assert.throws(() => step(s, "token"));
  s = initial;
  for (let i = 0; i < 12; i++)
    s = step(step(s, "propose", "a", now, { at: 0, video: true }), "cancel");
  assert.throws(() => step(s, "propose", "a", now, { at: 0, video: true }));
});
test("LiveKit permite solo micrófono en voz y añade cámara en vídeo, sin datos ni grabación", async () => {
  const key = "local-test",
    secret = "test-only-secret-do-not-use-in-live-service";
  for (const video of [false, true]) {
    const token = await makeCallToken(
      { ...active, video },
      "a",
      key,
      secret,
      now,
    );
    const claims = await new TokenVerifier(key, secret).verify(token);
    assert.deepEqual(
      claims.video.canPublishSources,
      video ? ["microphone", "camera"] : ["microphone"],
    );
    assert.equal(claims.video.room, active.room);
    assert.equal(claims.video.canPublishData, false);
    assert.equal(claims.video.roomRecord, false);
    assert.equal(claims.sub, "persona-0");
    assert.ok(claims.exp <= Math.ceil(now / 1000) + 26);
  }
  await assert.rejects(makeCallToken(accepted, "a", key, secret, now));
  await assert.rejects(makeCallToken(active, "x", key, secret, now));
});
test("Los clientes antiguos no pueden enviar mensajes", async () => {
  for (const endpoint of [
    sendMessage,
    sendMediaMessage,
    replyToStory,
    startChatGame,
  ])
    await assert.rejects(endpoint.run({ auth: { uid: "a" }, data: {} }), {
      code: "failed-precondition",
    });
});
test("El cambio de semana ocurre a las 00:00 UTC del lunes", () => {
  assert.equal(pilotWeek(new Date("2027-01-03T23:59:59Z")), "20261228");
  assert.equal(pilotWeek(new Date("2027-01-04T00:00:00Z")), "20270104");
});
test("El callable rechaza usuarios ajenos, bloqueados o menores, sin escrituras de consulta", async (t) => {
  const auth = { uid: "a" },
    data = { action: "read", matchId: "a_b" };
  await assert.rejects(attraCall.run({ data }), { code: "unauthenticated" });
  const docs = {
    "matches/a_b": {
      users: ["a", "b"],
      status: "active",
      createdAt: Timestamp.fromMillis(now),
    },
  };
  for (const uid of ["a", "b"])
    docs["users/" + uid] = {
      profileCompleted: true,
      onboardingCompleted: true,
      birthDate: "1995-01-01",
    };
  const snap = (r) => ({
    id: r.id,
    exists: !!docs[r.path],
    get: (k) => docs[r.path]?.[k],
    data: () => docs[r.path],
  });
  const tx = {
    getAll: async (...refs) => refs.map(snap),
    set: () => assert.fail("Lectura con escritura"),
  };
  t.mock.method(db, "runTransaction", async (cb) => cb(tx));
  const read = () => attraCall.run({ auth, data });
  assert.equal((await read()).phase, "idle");
  await assert.rejects(attraCall.run({ auth: { uid: "x" }, data }), {
    code: "permission-denied",
  });
  docs["blocks/b_a"] = {};
  await assert.rejects(read(), { code: "permission-denied" });
  delete docs["blocks/b_a"];
  docs["users/b"].birthDate = new Date().toISOString();
  await assert.rejects(read(), { code: "permission-denied" });
});
test("Un límite común de 25 likes no descuenta swipes aunque ya haya saldo y plan", async (t) => {
  const { installFakeFirestore } = require("./fakeFirestore.js");
  const { dailyUsageKey } = require("../lib/common.js");
  const { sendLike } = require("../lib/likes.js");
  const { docs } = installFakeFirestore(t.mock, {
    "users/a": { wallet: { swipes: 5 } },
    "users/b": {},
    "userEntitlements/a": { tier: "pro", isLifetime: true },
    ["users/a/usage/likes_" + dailyUsageKey()]: { count: 25 },
  });
  const result = await sendLike.run({
    auth: { uid: "a" },
    data: { toUid: "b" },
  });
  assert.equal(result.outcome, "limit_reached");
  assert.equal(docs.get("users/a").wallet.swipes, 5);
  assert.equal(docs.has("likes/a_b"), false);
});
test("Super Like semanal sin monedero ni mensajes, reintento idempotente", async (t) => {
  const { installFakeFirestore } = require("./fakeFirestore.js");
  const { sendAttra } = require("../lib/attras.js");
  const { docs } = installFakeFirestore(t.mock, {
    "users/a": {},
    "users/b": {},
    "users/c": {},
    "userEntitlements/a": { tier: "pro", isLifetime: true },
    "attraWallets/a": { balance: 4 },
  });
  const send = (toUid) =>
    sendAttra.run({ auth: { uid: "a" }, data: { toUid, commentText: "Hola" } });
  assert.equal((await send("b")).outcome, "liked");
  assert.equal(docs.get("likes/a_b").commentText, null);
  assert.equal(docs.get("likes/a_b").senderTier, "free");
  assert.equal((await send("b")).outcome, "already_liked");
  assert.equal((await send("c")).outcome, "insufficient_attras");
  assert.equal(docs.get("attraWallets/a").balance, 4);
  assert.equal(docs.has("likes/a_c"), false);
});

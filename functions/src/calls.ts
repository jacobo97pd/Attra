import { randomUUID } from "node:crypto";
import { getFunctions } from "firebase-admin/functions";
import {
  DocumentSnapshot,
  Timestamp,
  Transaction,
} from "firebase-admin/firestore";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { onTaskDispatched } from "firebase-functions/v2/tasks";
import { defineSecret, defineString } from "firebase-functions/params";
import {
  AccessToken,
  RoomServiceClient,
  TrackSource,
} from "livekit-server-sdk";
import { db, REGION } from "./firebase";
import { col, requireAuthUid, requireStringArg } from "./common";
import { directedId, pairId } from "./ids";
import { cardBlocker } from "./profileCards";
import {
  CallState,
  CallInput,
  stepCall,
  initialCall,
  publicCall,
  expireCall,
} from "./callFlow";

const url = defineString("LIVEKIT_URL", { default: "" });
const key = defineSecret("LIVEKIT_API_KEY");
const secret = defineSecret("LIVEKIT_API_SECRET");
const secrets = [key, secret];
const calls = db.collection("attraCalls");
const trigger = { region: REGION, database: "attra-database", retry: true };
type Closure = { matchId: string; room: string; deadline: number };
function settings() {
  const address = url.value().trim().replace(/\/$/, "");
  if (
    !/^wss:\/\/[a-z\d.-]+(:\d+)?$/i.test(address) ||
    !key.value() ||
    !secret.value()
  )
    throw new HttpsError(
      "failed-precondition",
      "El servidor de llamadas aún no está configurado.",
    );
  return { address, key: key.value(), secret: secret.value() };
}

export async function makeCallToken(
  s: CallState,
  uid: string,
  apiKey: string,
  apiSecret: string,
  now: number,
) {
  const index = s.users.indexOf(uid);
  const ttl = Math.min(25, Math.floor((s.endsAt - now) / 1000));
  if (
    index < 0 ||
    !s.ready.includes(uid) ||
    !s.room ||
    s.phase !== "active" ||
    ttl < 1
  )
    throw new HttpsError("permission-denied", "La sala no está disponible.");
  // La identidad es opaca y válida únicamente dentro de esta sala.
  const ticket = new AccessToken(apiKey, apiSecret, {
    identity: "persona-" + index,
    ttl,
  });
  ticket.addGrant({
    room: s.room,
    roomJoin: true,
    canSubscribe: true,
    canPublish: true,
    canPublishData: false,
    canUpdateOwnMetadata: false,
    roomRecord: false,
    canPublishSources: s.video
      ? [TrackSource.MICROPHONE, TrackSource.CAMERA]
      : [TrackSource.MICROPHONE],
  });
  return ticket.toJwt();
}

async function scheduleClose(matchId: string, room: string, deadline: number) {
  const queue = getFunctions().taskQueue<Closure>(
    "locations/" + REGION + "/functions/attraCloseRoom",
  );
  try {
    await queue.enqueue(
      { matchId, room, deadline },
      { id: room + "-" + deadline, scheduleTime: new Date(deadline) },
    );
  } catch (e) {
    if ((e as { code?: string }).code !== "functions/task-already-exists")
      throw new HttpsError(
        "unavailable",
        "No se pudo garantizar el cierre de la llamada.",
      );
  }
}

async function destroy(room: string) {
  if (!room) return;
  const cfg = settings();
  const client = new RoomServiceClient(
    cfg.address.replace(/^wss:/, "https:"),
    cfg.key,
    cfg.secret,
  );
  try {
    await client.deleteRoom(room);
  } catch (e) {
    const err = e as { status?: number; code?: string };
    if (err.status !== 404 && err.code !== "not_found")
      throw new Error("No se pudo cerrar la sala.");
  }
}

function generation(match: DocumentSnapshot): string {
  const t = match.get("createdAt") as Timestamp | undefined;
  return t instanceof Timestamp
    ? t.seconds + "." + t.nanoseconds
    : match.createTime!.toMillis().toString();
}

function members(match: DocumentSnapshot, uid: string): string[] | null {
  const ids = match.data()?.users;
  return match.data()?.status === "active" &&
    Array.isArray(ids) &&
    ids.length === 2 &&
    ids.every(
      (id) => typeof id === "string" && id.length > 0 && !id.includes("/"),
    ) &&
    ids[0] !== ids[1] &&
    ids.includes(uid) &&
    pairId(ids[0], ids[1]) === match.id
    ? ids
    : null;
}

async function authorized(
  tx: Transaction,
  match: DocumentSnapshot,
  uid: string,
  now: number,
) {
  const users = members(match, uid);
  if (!users) return null;
  const [a, b] = users;
  const [left, right, ab, ba] = await tx.getAll(
    col.users.doc(a),
    col.users.doc(b),
    col.blocks.doc(directedId(a, b)),
    col.blocks.doc(directedId(b, a)),
  );
  if (
    ab.exists ||
    ba.exists ||
    cardBlocker(left.data(), now) ||
    cardBlocker(right.data(), now)
  )
    return null;
  return users;
}

async function inbox(uid: string) {
  return db.runTransaction(
    async (tx) => {
      const now = Date.now();
      const user = await tx.get(col.users.doc(uid));
      if (cardBlocker(user.data(), now))
        throw new HttpsError("permission-denied", "Cuenta no disponible.");
      const found = await tx.get(calls.where("users", "array-contains", uid));
      const visible: Record<string, ReturnType<typeof publicCall>> = {};
      const relevant = found.docs.filter(
        (d) => expireCall(d.data() as CallState, now).phase !== "idle",
      );
      const states = new Map(
        relevant.map((d) => [d.id, d.data() as CallState]),
      );
      if (!relevant.length) return { calls: visible, now };
      // Un único índice de pertenencia. Solo se devuelven fichas de matches activos.
      const matches = await tx.getAll(
        ...relevant.map((d) => col.matches.doc(d.id)),
      );
      for (const match of matches) {
        const ids = members(match, uid);
        if (!ids) continue;
        const s = states.get(match.id)!;
        if (
          s.instance !== generation(match) ||
          !ids.every((id) => s.users.includes(id))
        )
          continue;
        // El bloqueo/desmatch actualiza el match en la misma transacción de seguridad.
        visible[match.id] = publicCall(expireCall(s, now), uid, now);
      }
      return { calls: visible, now };
    },
    { readOnly: true },
  );
}

export const attraCall = onCall(
  { region: REGION, secrets },
  async (request) => {
    const uid = requireAuthUid(request.auth);
    if (request.data?.action === "inbox") return inbox(uid);
    const matchId = requireStringArg(request.data?.matchId, "matchId");
    if (
      matchId.includes("/") ||
      matchId.length > 300 ||
      matchId === ".." ||
      matchId === "."
    )
      throw new HttpsError("invalid-argument", "Match no válido.");
    const input = request.data as CallInput;
    const ref = calls.doc(matchId);
    const room = "attra-" + randomUUID();
    const result = await db.runTransaction(async (tx) => {
      const [match, doc] = await tx.getAll(col.matches.doc(matchId), ref);
      const now = Date.now();
      const users = await authorized(tx, match, uid, now);
      if (!users)
        throw new HttpsError(
          "permission-denied",
          "La conexión ya no está disponible.",
        );
      const instance = generation(match);
      const saved = doc.data() as CallState | undefined;
      const before =
        saved?.instance === instance ? saved : initialCall(users, instance);
      const after = stepCall(before, uid, input, now, room);
      if (after !== before && input.action !== "read") {
        if (after.phase === "active" && after.endsAt !== before.endsAt) {
          settings();
          // La tarea es idempotente y nunca abre salas. Si falla la cola no se
          // confirma la entrada ni la prórroga. Una tarea huérfana no altera datos.
          await scheduleClose(matchId, after.room, after.endsAt);
        }
        tx.set(ref, {
          ...after,
          expiresAt: Timestamp.fromMillis(now + 40 * 86400_000),
        });
      }
      return { after, now };
    });
    const { after, now } = result;
    if (input.action === "token") {
      const cfg = settings();
      return {
        url: cfg.address,
        token: await makeCallToken(after, uid, cfg.key, cfg.secret, Date.now()),
      };
    }
    return publicCall(after, uid, now);
  },
);

// La caducidad del JWT no expulsa a un participante ya conectado. La cola
// corta la sala incluso si ambas aplicaciones quedan suspendidas.
export const attraCloseRoom = onTaskDispatched<Closure>(
  {
    region: REGION,
    secrets,
    invoker: "private",
    retryConfig: {
      maxAttempts: 8,
      minBackoffSeconds: 2,
      maxBackoffSeconds: 60,
    },
  },
  async (req) => {
    const { matchId, room, deadline } = req.data;
    if (!/^attra-[0-9a-f-]{36}$/.test(room) || !Number.isSafeInteger(deadline))
      return;
    if (Date.now() < deadline) throw new Error("Tarea anticipada.");
    const ref = calls.doc(matchId);
    const stop = await db.runTransaction(async (tx) => {
      const s = (await tx.get(ref)).data() as CallState | undefined;
      if (!s || s.room !== room || s.phase !== "active") return true;
      const after = expireCall(s, Date.now());
      if (after.phase === "active") return false;
      tx.set(ref, after, { merge: true });
      return true;
    });
    if (stop) await destroy(room);
  },
);

// Retirar el consentimiento, terminar o eliminar un match corta el medio.
// Segunda limpieza tras vencer los permisos de entrada emitidos antes de salir.
export const attraCallStopped = onDocumentWritten(
  { ...trigger, secrets, document: "attraCalls/{matchId}" },
  async (event) => {
    const old = event.data?.before.data() as CallState | undefined;
    const cur = event.data?.after.data() as CallState | undefined;
    if (
      old?.phase !== "active" ||
      (cur?.phase === "active" && cur.room === old.room)
    )
      return;
    await Promise.all([
      destroy(old.room),
      scheduleClose(event.params.matchId, old.room, Date.now() + 32000),
    ]);
  },
);

export const attraMatchChanged = onDocumentWritten(
  { ...trigger, document: "matches/{matchId}" },
  async (event) => {
    if (!event.data?.before.exists) return;
    const matchId = event.params.matchId;
    await db.runTransaction(async (tx) => {
      const [match, call] = await tx.getAll(
        col.matches.doc(matchId),
        calls.doc(matchId),
      );
      if (!call.exists) return;
      if (
        !match.exists ||
        match.get("status") !== "active" ||
        call.get("instance") !== generation(match)
      )
        tx.delete(call.ref);
    });
  },
);

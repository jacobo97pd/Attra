import { onCall, HttpsError } from "firebase-functions/v2/https";
import { FieldValue } from "firebase-admin/firestore";
import { REGION, db } from "./firebase";
import { directedId, pairId } from "./ids";
import { writeMatchAndChat } from "./match";
import {
  recordBoostLikeReceivedForUser,
  recordBoostMatchGeneratedForUser,
} from "./boosts";
import {
  FREE_DAILY_LIKES,
  col,
  dailyUsageKey,
  isUserContactable,
  requireAuthUid,
  requireStringArg,
  resolveReceiverPhoto,
  senderPrioritySnapshot,
} from "./common";

interface FlowResult {
  outcome: "liked" | "matched" | "already_liked" | "blocked" | "limit_reached";
  matchId?: string;
  chatId?: string;
  message?: string;
}

/// Spec minimo de un like para construir el mensaje de contexto.
interface LikeSpec {
  likeId: string;
  fromUid: string;
  toUid: string;
  likeType: "like" | "attra";
  commentText: string | null;
  targetPhotoId: string | null;
  targetPhotoUrlSnapshot: string | null;
  targetPromptQuestion?: string | null;
}

function specHasContent(s: LikeSpec): boolean {
  return (
    (s.commentText ?? "").trim().length > 0 ||
    !!s.targetPhotoId ||
    !!(s.targetPromptQuestion ?? "")
  );
}

/// Extrae el objetivo "prompt" de la peticion (pregunta/respuesta snapshot).
export function parsePromptTarget(data: unknown): {
  isPrompt: boolean;
  promptId: string | null;
  question: string | null;
  answer: string | null;
} {
  const d = (data ?? {}) as Record<string, unknown>;
  const isPrompt =
    d.targetType === "prompt" && typeof d.targetPromptQuestion === "string";
  if (!isPrompt) {
    return { isPrompt: false, promptId: null, question: null, answer: null };
  }
  const question = (d.targetPromptQuestion as string).trim().slice(0, 120);
  const answer =
    typeof d.targetPromptAnswer === "string"
      ? (d.targetPromptAnswer as string).trim().slice(0, 200)
      : null;
  const promptId =
    typeof d.targetPromptId === "string" ? (d.targetPromptId as string) : null;
  return { isPrompt: question.length > 0, promptId, question, answer };
}

/// Like sin mensaje, opcionalmente dirigido a una foto. Crea match por reciprocidad.
// minInstances mantiene 1 instancia "caliente": evita el cold start (~varios
// segundos) en la ruta crítica del like → la pantalla de match aparece antes.
export const sendLike = onCall(
  { region: REGION, minInstances: 1 },
  async (request): Promise<FlowResult> => {
  const fromUid = requireAuthUid(request.auth);
  const toUid = requireStringArg(request.data?.toUid, "toUid");
  if (fromUid === toUid) {
    throw new HttpsError("invalid-argument", "No puedes darte like a ti mismo.");
  }

  const isPhoto =
    request.data?.targetType === "photo" &&
    typeof request.data?.targetPhotoId === "string";
  const targetPhotoId = isPhoto ? (request.data.targetPhotoId as string) : null;
  const prompt = parsePromptTarget(request.data);

  if(request.data?.targetType==="prompt"){
    throw new HttpsError("failed-precondition","Solo se admiten likes sin mensaje.");
  }
  // Se ignoran comentarios de clientes antiguos. No se crean mensajes.
  let photoSnapshotUrl: string | null = null;
  if (isPhoto && targetPhotoId) {
    const resolved = await resolveReceiverPhoto(toUid, targetPhotoId);
    if (!resolved.found) {
      throw new HttpsError("failed-precondition", "Esa foto no esta disponible.");
    }
    photoSnapshotUrl = resolved.url;
  }

  const likeFwdRef = col.likes.doc(directedId(fromUid, toUid));
  // El dia se calcula UNA vez y se guarda tambien en el doc del like: sin esa
  // marca, `rewindFeedAction` no puede saber que contador bajar al deshacerlo y
  // acabaria bajando el de HOY (regalando un like) o no devolviendo nada.
  const usageDay = dailyUsageKey();
  const usageRef = col.users
    .doc(fromUid)
    .collection("usage")
    .doc(`likes_${usageDay}`);

  return db.runTransaction(async (tx): Promise<FlowResult> => {
    const [
      toSnap,
      seedSnap,
      blockAB,
      blockBA,
      likeFwd,
      likeInv,
      matchSnap,
      usageSnap,
      toBoostSnap,
      fromBoostSnap,
      fromSnap,
    ] =
      await Promise.all([
        tx.get(col.users.doc(toUid)),
        tx.get(db.collection("seed_profiles").doc(toUid)),
        tx.get(col.blocks.doc(directedId(fromUid, toUid))),
        tx.get(col.blocks.doc(directedId(toUid, fromUid))),
        tx.get(likeFwdRef),
        tx.get(col.likes.doc(directedId(toUid, fromUid))),
        tx.get(col.matches.doc(pairId(fromUid, toUid))),
        tx.get(usageRef),
        tx.get(col.activeBoosts.doc(toUid)),
        tx.get(col.activeBoosts.doc(fromUid)),
        tx.get(col.users.doc(fromUid)),
      ]);

    // El piloto solo admite cuentas activas de personas reales.
    if (!isUserContactable(toSnap) || seedSnap.exists || toSnap.data()?.isBot === true) {
      throw new HttpsError("failed-precondition", "Ese perfil no esta disponible.");
    }
    if (blockAB.exists || blockBA.exists) {
      return { outcome: "blocked" };
    }
    if (matchSnap.exists && (matchSnap.data()?.status ?? "active") === "active") {
      return { outcome: "matched", matchId: matchSnap.id, chatId: matchSnap.id };
    }
    // Un match que YA NO esta activo (deshecho, cerrado con elegancia, cuenta
    // borrada) es terminal. QUE FALLABA: solo se cortaba en 'active', asi que
    // tras un unmatch el otro podia llamar a sendLike a mano, el like inverso
    // seguia 'matched' (cuenta como intencion viva) y `writeMatchAndChat`
    // reabria match y chat que la otra persona habia cerrado. Se sale ANTES de
    // escribir nada: ni like, ni consumo del cupo diario. 'blocked' es el
    // resultado que el cliente ya sabe mostrar.
    if (matchSnap.exists) {
      return { outcome: "blocked" };
    }

    const alreadyLiked =
      likeFwd.exists && (likeFwd.data()?.status ?? "active") === "active";
    const inverseStatus = likeInv.exists ? likeInv.data()?.status ?? "active" : null;
    const inverseActive =
      likeInv.exists && (inverseStatus === "active" || inverseStatus === "matched");

    if(!isUserContactable(fromSnap) || fromSnap.data()?.isBot===true)
      throw new HttpsError("permission-denied","Cuenta no disponible.");
    // Piloto gratuito. Ningún saldo, compra ni suscripción cambia el tope.
    const prioritySnapshot = senderPrioritySnapshot(undefined, "like");
    const usageCount = Number(usageSnap.data()?.count ?? 0);
    if (!alreadyLiked && usageCount >= FREE_DAILY_LIKES) return {outcome:"limit_reached"};
    const cmtText = null;

    if (!alreadyLiked) {
      tx.set(
        likeFwdRef,
        {
          fromUid,
          toUid,
          type: "like",
          status: "active",
          ...prioritySnapshot,
          targetType: isPhoto ? "photo" : prompt.isPrompt ? "prompt" : "profile",
          targetPhotoId: isPhoto ? targetPhotoId : null,
          targetPhotoUrlSnapshot: isPhoto ? photoSnapshotUrl : null,
          targetPhotoBlurHash: null,
          targetPhotoDeleted: false,
          targetPromptId: prompt.promptId,
          targetPromptQuestion: prompt.question,
          targetPromptAnswer: prompt.answer,
          commentText: cmtText,
          commentStatus: "none",
          commentModerationStatus: "approved",
          // QUE CONSUMIO este like. Es lo que `rewindFeedAction` necesita para
          // devolverlo al deshacerlo: sin esto, deshacer un like te dejaba igual
          // sin el like del dia y, si lo habias pagado con un Attra Swipe, sin
          // el swipe. Se guarda aqui porque es el unico sitio que sabe si se
          // gasto.
          usageKey: usageDay,
          consumedSwipe: false,
          createdAt: FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
      // Si venías de "pasar" (descarte) a esta persona, dar like BORRA ese
      // descarte: no puedes gustarte y pasar a la vez. Habilita la "segunda
      // vuelta" (re-ver los NO) sin dejar estado inconsistente.
      tx.delete(col.dislikes.doc(directedId(fromUid, toUid)));
      tx.set(
        usageRef,
        { count: FieldValue.increment(1), updatedAt: FieldValue.serverTimestamp() },
        { merge: true }
      );
      recordBoostLikeReceivedForUser(tx, toUid, toBoostSnap.data());
    }

    if (inverseActive) {
      const fwdData = alreadyLiked
        ? likeFwd.data() ?? {}
        : {
            type: "like",
            commentText: cmtText,
            targetPhotoId: isPhoto ? targetPhotoId : null,
            targetPhotoUrlSnapshot: isPhoto ? photoSnapshotUrl : null,
            targetPromptQuestion: prompt.question,
          };
      const invData = likeInv.data() ?? {};

      const fwdSpec: LikeSpec = {
        likeId: directedId(fromUid, toUid),
        fromUid,
        toUid,
        likeType: (fwdData.type ?? "like") === "attra" ? "attra" : "like",
        commentText: fwdData.commentText ?? null,
        targetPhotoId: fwdData.targetPhotoId ?? null,
        targetPhotoUrlSnapshot: fwdData.targetPhotoUrlSnapshot ?? null,
        targetPromptQuestion: fwdData.targetPromptQuestion ?? null,
      };
      const invSpec: LikeSpec = {
        likeId: directedId(toUid, fromUid),
        fromUid: toUid,
        toUid: fromUid,
        likeType: (invData.type ?? "like") === "attra" ? "attra" : "like",
        commentText: invData.commentText ?? null,
        targetPhotoId: invData.targetPhotoId ?? null,
        targetPhotoUrlSnapshot: invData.targetPhotoUrlSnapshot ?? null,
        targetPromptQuestion: invData.targetPromptQuestion ?? null,
      };

      // Origen del match: preferimos el like original del que respondio (inv).
      const originSpec = specHasContent(invSpec) ? invSpec : fwdSpec;
      const hasAttra = invSpec.likeType === "attra";

      const refs = writeMatchAndChat(tx, {
        uidA: fromUid,
        uidB: toUid,
        createdBy: fromUid,
        action: "like",
        hasAttra,
        attraSenderUid: hasAttra ? toUid : null,
        origin: {
          originLikeId: originSpec.likeId,
          originTargetType: originSpec.targetPhotoId
            ? "photo"
            : originSpec.targetPromptQuestion
                ? "prompt"
                : "profile",
          originPhotoId: originSpec.targetPhotoId,
          originPhotoUrlSnapshot: originSpec.targetPhotoUrlSnapshot,
          originCommentText: null,
        },
      });

      recordBoostMatchGeneratedForUser(tx, fromUid, fromBoostSnap.data());
      recordBoostMatchGeneratedForUser(tx, toUid, toBoostSnap.data());

      // TODO(Fase 8): push "Nuevo match".
      return { outcome: "matched", matchId: refs.matchId, chatId: refs.chatId };
    }

    return { outcome: alreadyLiked ? "already_liked" : "liked" };
  });
});

/// passProfile: descarte unilateral. Idempotente por id determinista.
export const passProfile = onCall({ region: REGION }, async (request) => {
  const fromUid = requireAuthUid(request.auth);
  const toUid = requireStringArg(request.data?.toUid, "toUid");
  if (fromUid === toUid) {
    throw new HttpsError("invalid-argument", "Parametro invalido.");
  }

  const dislikeRef = col.dislikes.doc(directedId(fromUid, toUid));
  const receivedLikeRef = col.likes.doc(directedId(toUid, fromUid));
  await db.runTransaction(async (tx) => {
    const receivedLike = await tx.get(receivedLikeRef);
    tx.set(
      dislikeRef,
      { fromUid, toUid, createdAt: FieldValue.serverTimestamp() },
      { merge: true }
    );
    // Passing from the received-likes inbox is an explicit decline. Marking
    // the inbound intent as cancelled removes it from both users' pending
    // lists while preserving an audit-safe lifecycle record.
    if (
      receivedLike.exists &&
      (receivedLike.data()?.status ?? "active") === "active"
    ) {
      tx.set(
        receivedLikeRef,
        {
          status: "cancelled",
          cancelledAt: FieldValue.serverTimestamp(),
          cancelledBy: fromUid,
          cancelReason: "passed_by_recipient",
        },
        { merge: true }
      );
    }
  });
  return { outcome: "passed" };
});

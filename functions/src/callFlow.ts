import { HttpsError } from "firebase-functions/v2/https";

// Todos los tiempos son milisegundos UTC del servidor. Una versión representa
// una propuesta, nunca cambia de modalidad ni de hora tras su aceptación.
export const CALL_DURATION = 180_000;
const JOIN_WINDOW = 600_000;
const READY_WINDOW = 90_000;
const DECISION_WINDOW = 7 * 86400_000;
type Phase =
  | "idle"
  | "offered"
  | "accepted"
  | "active"
  | "decision"
  | "continued"
  | "closed";
export type CallInput = {
  action: string;
  version?: number;
  video?: boolean;
  at?: number;
};
export type CallState = {
  phase: Phase;
  version: number;
  video: boolean;
  at: number;
  proposer: string;
  ready: string[];
  readyAt: number;
  extensions: string[];
  endsAt: number;
  room: string;
  votes: { uid: string; yes: boolean }[];
  decisionAt: number;
  users: string[];
  proposals: number[];
  tokens: number[];
  instance: string;
};

export function initialCall(users: string[], instance: string): CallState {
  return {
    phase: "idle",
    version: 0,
    video: false,
    at: 0,
    proposer: "",
    ready: [],
    readyAt: 0,
    extensions: [],
    endsAt: 0,
    room: "",
    votes: [],
    decisionAt: 0,
    users,
    proposals: [],
    tokens: [],
    instance,
  };
}

export function publicCall(s: CallState, uid: string, now: number) {
  return {
    phase: s.phase,
    version: s.version,
    video: s.video,
    at: s.at,
    proposer: s.proposer,
    ready: s.ready,
    extensions: s.extensions,
    endsAt: s.endsAt,
    voted: s.votes.some((v) => v.uid === uid),
    now,
  };
}

function requireState(ok: boolean): asserts ok {
  if (!ok)
    throw new HttpsError(
      "failed-precondition",
      "La llamada ya ha cambiado. Actualiza el estado.",
    );
}

export function endCall(s: CallState, now: number): CallState {
  return {
    ...s,
    phase: "decision",
    extensions: [],
    ready: [],
    endsAt: 0,
    decisionAt: now,
  };
}

function idle(s: CallState): CallState {
  return {
    ...initialCall(s.users, s.instance),
    version: s.version,
    proposals: s.proposals,
  };
}

export function expireCall(s: CallState, now: number): CallState {
  if (s.phase === "active" && now >= s.endsAt) return endCall(s, s.endsAt);
  if (s.phase === "decision" && now >= s.decisionAt + DECISION_WINDOW)
    return { ...idle(s), phase: "closed" };
  if (s.phase === "accepted" || s.phase === "offered") {
    if (now >= s.at + JOIN_WINDOW) return idle(s);
    if (s.ready.length && now >= s.readyAt + READY_WINDOW)
      return { ...s, ready: [], readyAt: 0 };
  }
  return s;
}

function rate(
  history: number[],
  now: number,
  windowMs: number,
  max: number,
): number[] {
  const recent = history.filter((t) => now - t < windowMs);
  if (recent.length >= max)
    throw new HttpsError(
      "resource-exhausted",
      "Demasiados intentos. Espera unos minutos.",
    );
  return [...recent, now];
}

// El llamante comprueba el match y bloqueos dentro de la misma transacción.
export function stepCall(
  before: CallState,
  uid: string,
  input: CallInput,
  now: number,
  room: string,
): CallState {
  if (!before.users.includes(uid) || new Set(before.users).size !== 2)
    throw new HttpsError("permission-denied", "No disponible.");
  const s = expireCall(before, now);
  const a = input.action;
  if (a === "read") return s;
  requireState(
    Number.isSafeInteger(input.version) && s.version === input.version,
  );
  switch (a) {
    case "propose": {
      requireState(
        s.phase === "idle" ||
          s.phase === "continued" ||
          (s.phase === "offered" && s.proposer !== uid),
      );
      if (
        typeof input.video !== "boolean" ||
        !Number.isSafeInteger(input.at) ||
        (input.at !== 0 &&
          (input.at! < now - 10_000 || input.at! > now + 30 * 86400_000))
      )
        throw new HttpsError(
          "invalid-argument",
          "Elige ahora o una hora en los próximos 30 días.",
        );
      return {
        ...idle(s),
        phase: "offered",
        version: s.version + 1,
        proposer: uid,
        at: Math.max(now, input.at!),
        video: input.video,
        room,
        proposals: rate(s.proposals, now, 3600_000, 12),
      };
    }
    case "accept":
      requireState(s.phase === "offered" && s.proposer !== uid);
      return { ...s, phase: "accepted" };
    case "decline":
      requireState(s.phase === "offered" && s.proposer !== uid);
      return idle(s);
    case "cancel":
      requireState(
        (s.phase === "offered" && s.proposer === uid) || s.phase === "accepted",
      );
      return idle(s);
    case "join":
      requireState(s.phase === "accepted" && now >= s.at);
      if (s.ready.includes(uid)) return s;
      if (!s.ready.length) return { ...s, ready: [uid], readyAt: now };
      return {
        ...s,
        ready: [...s.ready, uid],
        phase: "active",
        endsAt: now + CALL_DURATION,
      };
    case "token":
      requireState(
        s.phase === "active" && s.ready.includes(uid) && now + 1000 < s.endsAt,
      );
      return { ...s, tokens: rate(s.tokens, now, 60000, 12) };
    case "extend":
      requireState(s.phase === "active");
      if (s.extensions.includes(uid)) return s;
      if (!s.extensions.length) return { ...s, extensions: [uid] };
      return { ...s, extensions: [], endsAt: s.endsAt + CALL_DURATION };
    case "leave":
      if (s.phase === "decision") return s;
      if (s.phase === "accepted") return idle(s);
      requireState(s.phase === "active");
      return endCall(s, now);
    case "voteYes":
    case "voteNo": {
      requireState(
        s.phase === "decision" && !s.votes.some((v) => v.uid === uid),
      );
      const votes = [...s.votes, { uid, yes: a === "voteYes" }];
      if (votes.length < 2) return { ...s, votes };
      return {
        ...idle(s),
        phase: votes.every((v) => v.yes) ? "continued" : "closed",
      };
    }
    default:
      throw new HttpsError("invalid-argument", "Acción desconocida.");
  }
}

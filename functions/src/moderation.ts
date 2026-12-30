/// Moderacion basica de comentarios de like/Attra. Capa inicial sin IA; deja la
/// interfaz lista para un ModerationService futuro (p.ej. con un modelo).

export const MAX_COMMENT_LENGTH = 180;

/// Si se activa, rechaza comentarios con URLs/emails/telefonos (compartir
/// contacto antes de tiempo). Politica: por defecto NO se bloquea.
export const BLOCK_CONTACT_INFO = false;

// Moderación inicial multilingüe. No sustituye a la revisión humana.
const ABUSE = [
  /\b(?:te voy a (?:matar|violar)|voy a matarte|voy a violarte|kill yourself|i will (?:kill|rape) you)\b/,
  /\b(?:manda(?:me)? (?:desnudos|nudes) o|send nudes or|paga o publico)\b/,
  /\b(?:muere de una vez|suicidate|go die|puta de mierda)\b/,
];
export function unsafeText(raw: string): boolean {
  const clear = raw.toLowerCase().normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9]+/g, " ").trim();
  return ABUSE.some(rule => rule.test(clear));
}

const URL_RE = /(https?:\/\/|www\.)/i;
const EMAIL_RE = /[\w.+-]+@[\w-]+\.[\w.-]+/;
const PHONE_RE = /(\+?\d[\d\s().-]{7,}\d)/;

export type CommentModerationStatus = "none" | "approved" | "rejected";

export interface ModerationResult {
  status: CommentModerationStatus;
  reason?: "too_long" | "banned" | "contact_info";
  cleanText: string;
}

/// Modera un comentario. `none` = sin comentario (vacio tras trim).
export function moderateComment(raw: unknown): ModerationResult {
  if (typeof raw !== "string") {
    return { status: "none", cleanText: "" };
  }
  const text = raw.trim();
  if (text.length === 0) {
    return { status: "none", cleanText: "" };
  }
  if (text.length > MAX_COMMENT_LENGTH) {
    return { status: "rejected", reason: "too_long", cleanText: text };
  }
  if (unsafeText(text)) return {status: "rejected", reason: "banned", cleanText: text};
  if (BLOCK_CONTACT_INFO && (URL_RE.test(text) || EMAIL_RE.test(text) || PHONE_RE.test(text))) {
    return { status: "rejected", reason: "contact_info", cleanText: text };
  }
  return { status: "approved", cleanText: text };
}

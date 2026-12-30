import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { getStorage } from "firebase-admin/storage";
import { DocumentData } from "firebase-admin/firestore";
import { REGION, STORAGE_BUCKET } from "./firebase";

function mediaOf(uid: string, user?: DocumentData): Set<string> {
  const paths = new Set<string>();
  const photos = Array.isArray(user?.photos) ? user.photos : [];
  const allowed = "users/" + uid + "/public/";
  for (const asset of [...photos, user?.profile?.introAudio, user?.profile?.introVideo]) {
    const path = asset?.storagePath;
    if (typeof path === "string" && path.startsWith(allowed) &&
        /^(additional|intro)\/[^/]+$/.test(path.slice(allowed.length))) paths.add(path);
  }
  return paths;
}

export function retiredMedia(uid: string, before?: DocumentData, after?: DocumentData): string[] {
  const keep = mediaOf(uid, after);
  return [...mediaOf(uid, before)].filter(path => !keep.has(path));
}

// Las rutas de cada archivo son únicas. Una actualización tardía o repetida
// vuelve a comprobar la versión actual y respeta los archivos aún vinculados.
export const retireProfileMedia = onDocumentWritten(
  {document: "users/{uid}", database: "attra-database", region: REGION, retry: true},
  async event => {
    const change = event.data;
    if (!change?.after.exists) return; // Al cerrar cuenta actúa eraseAfterAuth.
    const uid = event.params.uid;
    const paths = retiredMedia(uid, change.before.data(), change.after.data());
    if (!paths.length) return;
    const latest = mediaOf(uid, (await change.after.ref.get()).data());
    const bucket = getStorage().bucket(STORAGE_BUCKET);
    for (const path of paths) {
      if (!latest.has(path)) await bucket.file(path).delete({ignoreNotFound: true});
    }
  }
);

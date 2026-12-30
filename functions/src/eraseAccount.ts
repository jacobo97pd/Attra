import { region } from "firebase-functions/v1";
import { getStorage } from "firebase-admin/storage";
import { FieldValue } from "firebase-admin/firestore";
import { REGION, STORAGE_BUCKET, db } from "./firebase";
import { cleanupDeletedAccount } from "./accountCleanup";

// Auth confirma la baja antes de retirar datos. El evento admite reintentos.
// No se arrastran historiales compartidos ni documentos contables.
export const eraseAfterAuth = region(REGION).runWith({
  failurePolicy: true, timeoutSeconds: 540, memory: "512MB"
}).auth.user().onDelete(async user => {
  const uid = user.uid;
  const job = db.collection("accountErasureJobs").doc(uid);
  if ((await job.get()).data()?.state === "completed") return;
  await job.set({state: "running", startedAt: FieldValue.serverTimestamp()}, {merge: true});
  const owner = db.collection("users").doc(uid);
  const batch = db.batch();
  for (const name of ["users", "discovery", "profileCards", "activeBoosts"]) {
    batch.delete(db.collection(name).doc(uid));
  }
  await batch.commit();
  await cleanupDeletedAccount(uid, true);
  for (const sub of ["trustedContacts", "private", "aiData"]) {
    await db.recursiveDelete(owner.collection(sub));
  }
  await db.recursiveDelete(db.collection("notifications").doc(uid));
  for (const [name, field] of [["safeDatePlans", "ownerUserId"],
      ["safeDateLiveLocations", "ownerUserId"], ["stories", "ownerUid"], ["pushDevices", "uid"]]) {
    const query = db.collection(name).where(field, "==", uid).limit(50);
    for (;;) {
      const page = await query.get();
      if (page.empty) break;
      for (const doc of page.docs) await db.recursiveDelete(doc.ref);
    }
  }
  const bucket = getStorage().bucket(STORAGE_BUCKET);
  for (const prefix of ["users/", "ai/", "ephemeral/onboarding_voice/", "stories/"]) {
    await bucket.deleteFiles({prefix: prefix + uid + "/"});
  }
  const chats = await db.collection("chats").where("users", "array-contains", uid).get();
  for (const chat of chats.docs) {
    for (const folder of ["images","voice","bombs"]) {
      await bucket.deleteFiles({prefix: `chats/${chat.id}/${folder}/${uid}/`});
    }
  }
  await job.update({state: "completed", completedAt: FieldValue.serverTimestamp()});
});

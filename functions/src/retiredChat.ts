import { onCall, HttpsError } from "firebase-functions/v2/https";
import { REGION } from "./firebase";

// No crear mensajes ni revelar información de chats antiguos. Cada endpoint
// necesita su propio handler para que Firebase pueda sustituirlo por nombre.
function retired() {
  return onCall({ region: REGION }, async () => {
    throw new HttpsError(
      "failed-precondition",
      "El chat se ha retirado. Actualiza Attra para acordar una llamada con tu match.",
    );
  });
}
export const sendMessage = retired();
export const sendMediaMessage = retired();
export const markMessagesAsRead = retired();
export const markChatAsUnread = retired();
export const setTyping = retired();
export const openBombImage = retired();
export const sendDateProposal = retired();
export const respondDateProposal = retired();
export const closeConversationGracefully = retired();
export const readChatAttachment = retired();
export const replyToStory = retired();
export const suggestReplies = retired();
export const startDoubleAnswer = retired();
export const submitDoubleAnswer = retired();
export const startTwoTruths = retired();
export const guessTwoTruths = retired();
export const createDatePlanProposal = retired();
export const generateDatePlanSuggestions = retired();
export const voteDatePlan = retired();
export const startChatGame = retired();
export const respondChatGame = retired();
export const finishChatGame = retired();
export const abandonChatGame = retired();

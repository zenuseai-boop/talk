/**
 * Mochi bridge backend.
 *
 *  smsInbound   (HTTPS)  Twilio webhook / relay phone  ->  chats/{id}/messages
 *  onNewMessage (Firestore) push to recipient; if recipient is on Android and
 *                           did not ack the push in time -> send SMS fallback
 *
 * SMS wire format:
 *   phone -> gateway : #APPMSG#|<id>|<toPhone>|<text>
 *   gateway -> phone : #APPMSG#|<id>|<fromPhone>|<tsMillis>|<text>
 */
const { onRequest } = require("firebase-functions/v2/https");
const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");

admin.initializeApp();
const db = admin.firestore();

const TAG = "#APPMSG#";
const allowed = () =>
  (process.env.ALLOWED_PHONES || "").split(",").map((s) => s.trim()).filter(Boolean);
const chatIdFor = (a, b) => [a, b].sort().join("_");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// ------------------------------------------------------------ SMS sending
async function sendSms(to, body) {
  if (process.env.TWILIO_ACCOUNT_SID && process.env.TWILIO_AUTH_TOKEN) {
    const twilio = require("twilio")(process.env.TWILIO_ACCOUNT_SID, process.env.TWILIO_AUTH_TOKEN);
    await twilio.messages.create({ to, from: process.env.TWILIO_FROM, body });
    return;
  }
  if (process.env.RELAY_SEND_URL) {
    const r = await fetch(process.env.RELAY_SEND_URL, {
      method: "POST",
      headers: { "content-type": "application/json", "x-relay-secret": process.env.RELAY_SECRET || "" },
      body: JSON.stringify({ to, body }),
    });
    if (!r.ok) throw new Error("relay send failed " + r.status);
    return;
  }
  throw new Error("No SMS provider configured");
}

// --------------------------------------------------------- inbound webhook
exports.smsInbound = onRequest({ region: "us-central1" }, async (req, res) => {
  try {
    let from, body;
    if (req.is("application/json")) {
      // relay phone
      if ((process.env.RELAY_SECRET || "") && req.get("x-relay-secret") !== process.env.RELAY_SECRET) {
        return res.status(403).send("forbidden");
      }
      from = req.body.from;
      body = req.body.body;
    } else {
      // Twilio (application/x-www-form-urlencoded)
      if (process.env.TWILIO_AUTH_TOKEN && process.env.WEBHOOK_URL) {
        const ok = require("twilio").validateRequest(
          process.env.TWILIO_AUTH_TOKEN,
          req.get("x-twilio-signature") || "",
          process.env.WEBHOOK_URL,
          req.body
        );
        if (!ok) return res.status(403).send("bad signature");
      }
      from = req.body.From;
      body = req.body.Body;
    }
    from = (from || "").replace(/\s/g, "");
    body = body || "";
    if (!body.startsWith(TAG + "|")) return empty(res); // not ours
    if (!allowed().includes(from)) return res.status(403).send("sender not allowed");

    const p = body.split("|");
    if (p.length < 4) return empty(res);
    const id = p[1];
    const to = p[2].replace(/\s/g, "");
    const text = p.slice(3).join("|");
    if (!allowed().includes(to)) return empty(res);

    const chatId = chatIdFor(from, to);
    const ref = db.collection("chats").doc(chatId).collection("messages").doc(id);
    await db.runTransaction(async (t) => {
      const s = await t.get(ref);
      if (s.exists) return; // idempotent (client may also have synced the same id)
      t.set(ref, {
        id, chatId, from, to, text,
        type: "text", mediaUrl: null, size: null,
        ts: Date.now(), via: "sms",
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
        deliveredAt: null,
      });
    });
    return empty(res);
  } catch (e) {
    console.error(e);
    return res.status(500).send("error");
  }
});

function empty(res) {
  res.set("content-type", "text/xml");
  return res.status(200).send("<Response></Response>");
}

// -------------------------------------------------------- new chat message
exports.onNewMessage = onDocumentCreated(
  { document: "chats/{chatId}/messages/{msgId}", timeoutSeconds: 120, region: "us-central1" },
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const m = snap.data();
    const ref = snap.ref;

    const [toDoc, fromDoc] = await Promise.all([
      db.collection("users").doc(m.to).get(),
      db.collection("users").doc(m.from).get(),
    ]);
    const recipient = toDoc.exists ? toDoc.data() : null;
    const sender = fromDoc.exists ? fromDoc.data() : null;

    // 1) push (FCM -> Android, APNs via FCM -> iOS)
    if (recipient && recipient.fcmToken) {
      const preview = m.type === "text" ? m.text : m.type === "image" ? "\u{1F4F7} Photo" : "\u{1F4CE} " + m.text;
      try {
        await admin.messaging().send({
          token: recipient.fcmToken,
          notification: { title: (sender && sender.name) || "Mochi Chat", body: preview },
          data: { chatId: m.chatId || event.params.chatId, msgId: m.id },
          android: { priority: "high", notification: { channelId: "default" } },
          apns: { headers: { "apns-priority": "10" }, payload: { aps: { sound: "default", "content-available": 1 } } },
        });
      } catch (e) {
        console.warn("push failed", e.message);
      }
    }

    // 2) SMS fallback: only towards Android (iOS cannot receive silently)
    if (!recipient || recipient.platform !== "android") return;
    if (m.via === "sms" && m.from === m.to) return;

    const wait = Math.max(5, parseInt(process.env.SMS_FALLBACK_WAIT || "25", 10)) * 1000;
    const deadline = Date.now() + wait;
    while (Date.now() < deadline) {
      await sleep(5000);
      const cur = await ref.get();
      if (cur.exists && cur.data().deliveredAt) return; // phone acked -> it has internet
    }
    const cur = await ref.get();
    if (!cur.exists || cur.data().deliveredAt) return;

    const sms = [TAG, m.id, m.from, String(m.ts), m.text].join("|");
    try {
      await sendSms(m.to, sms);
      await ref.update({ smsFallbackAt: admin.firestore.FieldValue.serverTimestamp() });
    } catch (e) {
      console.error("sms fallback failed", e.message);
    }
  }
);

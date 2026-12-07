/**
 * Mochi bridge backend (username accounts + OPTIONAL SMS backup).
 *
 *  onNewMessage (Firestore) push to the recipient. Only if the recipient is an
 *                           Android user who set a phone number AND did not ack
 *                           the push in time -> send an SMS fallback.
 *  smsInbound   (HTTPS)     Twilio webhook / relay phone  ->  chats/{id}/messages
 *
 * Users are identified by uid, never by phone. The phone lives in
 * private/{uid}.phone and is only used here (admin SDK) to map an incoming
 * SMS sender back to a user.
 *
 * SMS wire format:
 *   phone -> gateway : #APPMSG#|<id>|<toUid>|<text>
 *   gateway -> phone : #APPMSG#|<id>|<fromUid>|<tsMillis>|<text>
 */
const { onRequest } = require("firebase-functions/v2/https");
const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");

admin.initializeApp();
const db = admin.firestore();

const TAG = "#APPMSG#";
const chatIdFor = (a, b) => [a, b].sort().join("_");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const smsConfigured = () =>
  !!((process.env.TWILIO_ACCOUNT_SID && process.env.TWILIO_AUTH_TOKEN) || process.env.RELAY_SEND_URL);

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

function empty(res) {
  res.set("content-type", "text/xml");
  return res.status(200).send("<Response></Response>");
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

    const p = body.split("|");
    if (p.length < 4) return empty(res);
    const id = p[1];
    const toUid = p[2].trim();
    const text = p.slice(3).join("|");

    // who owns this phone number?
    const q = await db.collection("private").where("phone", "==", from).limit(1).get();
    if (q.empty) return res.status(403).send("unknown sender");
    const fromUid = q.docs[0].id;
    if (fromUid === toUid) return empty(res);

    // must be friends (the receiver has the sender in their list)
    const fr = await db.collection("users").doc(toUid).collection("friends").doc(fromUid).get();
    if (!fr.exists) return empty(res);

    const chatId = chatIdFor(fromUid, toUid);
    const chatRef = db.collection("chats").doc(chatId);
    const ref = chatRef.collection("messages").doc(id);
    const ts = Date.now();
    await db.runTransaction(async (t) => {
      const s = await t.get(ref);
      if (s.exists) return; // idempotent (client may also have synced the same id)
      t.set(ref, {
        id, chatId, from: fromUid, to: toUid, text,
        type: "text", mediaUrl: null, thumbUrl: null, size: null, ar: null,
        ts, via: "sms",
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
        deliveredAt: null,
      });
      t.set(chatRef, {
        members: [fromUid, toUid],
        lastText: text, lastType: "text", lastTs: ts, lastFrom: fromUid,
        unread: { [toUid]: admin.firestore.FieldValue.increment(1) },
      }, { merge: true });
    });
    return empty(res);
  } catch (e) {
    console.error(e);
    return res.status(500).send("error");
  }
});

// -------------------------------------------------------- new chat message
exports.onNewMessage = onDocumentCreated(
  { document: "chats/{chatId}/messages/{msgId}", timeoutSeconds: 120, region: "us-central1" },
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const m = snap.data();
    const ref = snap.ref;

    const [toPriv, fromUser] = await Promise.all([
      db.collection("private").doc(m.to).get(),
      db.collection("users").doc(m.from).get(),
    ]);
    const recipient = toPriv.exists ? toPriv.data() : null;
    const sender = fromUser.exists ? fromUser.data() : null;

    // 1) push (FCM -> Android, APNs via FCM -> iOS)
    if (recipient && recipient.fcmToken) {
      const preview =
        m.type === "text" ? m.text.replace(/[\uE000-\uE0FF]/g, "\u{1F361}") : m.type === "image" ? "\u{1F4F7} Photo" : m.type === "video" ? "\u{1F3AC} Video" : "\u{1F4CE} " + m.text;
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

    // 2) OPTIONAL SMS fallback: text only, Android recipient who set a phone,
    //    and only when an SMS provider is configured.
    if (m.type !== "text") return;
    if (!smsConfigured()) return;
    if (!recipient || recipient.platform !== "android" || !recipient.phone) return;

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
      await sendSms(recipient.phone, sms);
      await ref.update({ smsFallbackAt: admin.firestore.FieldValue.serverTimestamp() });
    } catch (e) {
      console.error("sms fallback failed", e.message);
    }
  }
);

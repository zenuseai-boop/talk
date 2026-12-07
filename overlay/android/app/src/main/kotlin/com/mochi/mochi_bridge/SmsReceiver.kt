package com.mochi.mochi_bridge

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Telephony
import androidx.core.app.NotificationCompat

/** Background SMS catcher (the "BroadcastReceiver" of the SMS bridge). */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        // Multipart SMS: join the PDUs of the same sender in order.
        val bySender = LinkedHashMap<String, StringBuilder>()
        for (m in parts) {
            bySender.getOrPut(m.originatingAddress ?: "") { StringBuilder() }.append(m.messageBody ?: "")
        }
        for ((_, sb) in bySender) {
            val o = SmsStore.parse(sb.toString()) ?: continue // not ours -> ignore
            SmsStore.add(ctx, o)
            val sink = SmsStore.sink
            if (sink != null) {
                Handler(Looper.getMainLooper()).post { sink(SmsStore.toMap(o)) }
            } else {
                notify(ctx, o.optString("text"))
            }
        }
    }

    private fun notify(ctx: Context, rawText: String) {
        val text = rawText.replace(Regex("[\uE000-\uE0FF]"), "\uD83C\uDF61")
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel("sms_bridge", "Offline messages", NotificationManager.IMPORTANCE_HIGH))
        }
        val launch = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)
        val pi = PendingIntent.getActivity(ctx, 0, launch, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val n = NotificationCompat.Builder(ctx, "sms_bridge")
            .setSmallIcon(android.R.drawable.stat_notify_chat)
            .setContentTitle("Mochi Chat (SMS)")
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setAutoCancel(true)
            .setContentIntent(pi)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        try {
            nm.notify((System.currentTimeMillis() % Int.MAX_VALUE).toInt(), n)
        } catch (_: SecurityException) {
        }
    }
}

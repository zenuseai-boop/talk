package com.mochi.mochi_bridge

import android.os.Build
import android.telephony.SmsManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "mochi/sms").setMethodCallHandler { call, result ->
            when (call.method) {
                "send" -> {
                    val to = call.argument<String>("to")
                    val body = call.argument<String>("body")
                    if (to.isNullOrEmpty() || body == null) {
                        result.error("ARGS", "to/body missing", null)
                    } else {
                        try {
                            val sm: SmsManager = if (Build.VERSION.SDK_INT >= 31)
                                getSystemService(SmsManager::class.java)
                            else
                                @Suppress("DEPRECATION") SmsManager.getDefault()
                            val parts = sm.divideMessage(body) // Unicode (Burmese) -> UCS-2 segments
                            if (parts.size > 1) sm.sendMultipartTextMessage(to, null, parts, null, null)
                            else sm.sendTextMessage(to, null, body, null, null)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SEND", e.message, null)
                        }
                    }
                }
                "drainInbox" -> result.success(SmsStore.drain(applicationContext))
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "mochi/sms_events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(args: Any?, events: EventChannel.EventSink) {
                SmsStore.sink = { m -> events.success(m) }
                // anything caught while Dart was not listening
                for (m in SmsStore.drain(applicationContext)) events.success(m)
            }

            override fun onCancel(args: Any?) {
                SmsStore.sink = null
            }
        })
    }
}

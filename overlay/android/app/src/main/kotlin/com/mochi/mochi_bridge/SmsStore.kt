package com.mochi.mochi_bridge

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/** Persists SMS caught by [SmsReceiver] until Flutter drains them. */
object SmsStore {
    const val TAG = "#APPMSG#"
    private const val PREFS = "mochi_sms"
    private const val KEY = "inbox"

    /** Live sink while Flutter is running (set by MainActivity). */
    @Volatile
    var sink: ((Map<String, Any>) -> Unit)? = null

    /** "#APPMSG#|id|fromPhone|ts|text"  ->  JSON, or null if not ours. */
    fun parse(body: String): JSONObject? {
        if (!body.startsWith("$TAG|")) return null
        val p = body.split("|")
        if (p.size < 5) return null
        val ts = p[3].toLongOrNull() ?: return null
        return JSONObject().apply {
            put("id", p[1])
            put("from", p[2])
            put("ts", ts)
            put("text", p.subList(4, p.size).joinToString("|"))
        }
    }

    @Synchronized
    fun add(ctx: Context, o: JSONObject) {
        val sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val arr = JSONArray(sp.getString(KEY, "[]"))
        for (i in 0 until arr.length()) if (arr.getJSONObject(i).optString("id") == o.optString("id")) return
        arr.put(o)
        sp.edit().putString(KEY, arr.toString()).apply()
    }

    @Synchronized
    fun drain(ctx: Context): List<Map<String, Any>> {
        val sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val arr = JSONArray(sp.getString(KEY, "[]"))
        val out = ArrayList<Map<String, Any>>()
        for (i in 0 until arr.length()) out.add(toMap(arr.getJSONObject(i)))
        sp.edit().putString(KEY, "[]").apply()
        return out
    }

    fun toMap(o: JSONObject): Map<String, Any> = mapOf(
        "id" to o.getString("id"),
        "from" to o.getString("from"),
        "ts" to o.getLong("ts"),
        "text" to o.getString("text"),
    )
}

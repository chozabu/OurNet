package org.chozabu.ournet

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Typeface
import android.os.Handler
import android.os.Looper
import androidx.core.app.Person
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executor

/// Recent conversations as long-lived dynamic shortcuts (Direct Share): they
/// head other apps' share sheets through res/xml/shortcuts.xml's share
/// target, and show in the launcher's long-press menu. Their IDs are the
/// Dart side's ShareTarget keys ("person:<id>", "group:<space>"); a share
/// made through one carries it as Intent.EXTRA_SHORTCUT_ID (MainActivity).
object ShareShortcuts {
    const val CATEGORY = "org.chozabu.ournet.category.SHARE_TARGET"

    /// A conversation shortcut tapped in the launcher: opens that chat.
    const val OPEN_CHAT = "org.chozabu.ournet.action.OPEN_CHAT"
    const val EXTRA_CHAT = "org.chozabu.ournet.extra.CHAT"

    private const val EDGE = 216

    fun attach(context: Context, channel: MethodChannel, worker: Executor) {
        val main = Handler(Looper.getMainLooper())
        channel.setMethodCallHandler { call, result ->
            val work: (() -> Unit)? = when (call.method) {
                "publish" -> {
                    val chats = call.argument<List<Map<String, Any?>>>("chats") ?: emptyList()
                    ({ publish(context, chats) })
                }
                "clear" -> ({ clear(context) })
                else -> null
            }
            if (work == null) result.notImplemented()
            else worker.execute {
                val outcome = runCatching(work)
                main.post {
                    outcome.onSuccess { result.success(null) }
                        .onFailure { result.error("shortcuts", it.message, null) }
                }
            }
        }
    }

    private fun publish(context: Context, chats: List<Map<String, Any?>>) {
        val limit = ShortcutManagerCompat.getMaxShortcutCountPerActivity(context).coerceAtLeast(1)
        val wanted = chats.take(limit)
        val ids = wanted.map { it["id"] as String }.toSet()
        // Removed, left, blocked or no longer recent: gone from the sheet and
        // from the system's cache of long-lived shortcuts.
        val stale = ShortcutManagerCompat.getShortcuts(
            context,
            ShortcutManagerCompat.FLAG_MATCH_DYNAMIC or ShortcutManagerCompat.FLAG_MATCH_CACHED,
        ).map { it.id }.filter { it !in ids }
        if (stale.isNotEmpty()) ShortcutManagerCompat.removeLongLivedShortcuts(context, stale)
        for ((rank, chat) in wanted.withIndex()) {
            val id = chat["id"] as String
            val label = (chat["label"] as? String)?.takeIf { it.isNotBlank() } ?: "Chat"
            val icon = icon(label, chat["avatar"] as? ByteArray, id)
            val open = Intent(context, MainActivity::class.java)
                .setAction(OPEN_CHAT)
                .putExtra(EXTRA_CHAT, id)
            val builder = ShortcutInfoCompat.Builder(context, id)
                .setShortLabel(label)
                .setLongLabel(label)
                .setIcon(icon)
                .setIntent(open)
                .setLongLived(true)
                .setRank(rank)
                .setCategories(setOf(CATEGORY))
            if (chat["person"] == true) {
                builder.setPerson(Person.Builder().setName(label).setKey(id).setIcon(icon).build())
            }
            ShortcutManagerCompat.pushDynamicShortcut(context, builder.build())
        }
    }

    private fun clear(context: Context) {
        val ids = ShortcutManagerCompat.getShortcuts(
            context,
            ShortcutManagerCompat.FLAG_MATCH_DYNAMIC or ShortcutManagerCompat.FLAG_MATCH_CACHED,
        ).map { it.id }
        if (ids.isNotEmpty()) ShortcutManagerCompat.removeLongLivedShortcuts(context, ids)
        ShortcutManagerCompat.removeAllDynamicShortcuts(context)
    }

    /// The profile picture filling an adaptive icon, or the name's first
    /// letter on a colour picked from the ID.
    private fun icon(label: String, bytes: ByteArray?, id: String): IconCompat {
        val bitmap = Bitmap.createBitmap(EDGE, EDGE, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val photo = bytes?.let { runCatching { BitmapFactory.decodeByteArray(it, 0, it.size) }.getOrNull() }
        if (photo != null) {
            val side = minOf(photo.width, photo.height)
            val left = (photo.width - side) / 2
            val top = (photo.height - side) / 2
            canvas.drawBitmap(
                photo,
                Rect(left, top, left + side, top + side),
                Rect(0, 0, EDGE, EDGE),
                Paint(Paint.FILTER_BITMAP_FLAG),
            )
            photo.recycle()
        } else {
            val hue = id.fold(7) { h, c -> (h * 31 + c.code) % 360 }
            canvas.drawColor(Color.HSVToColor(floatArrayOf(hue.toFloat(), 0.45f, 0.7f)))
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.WHITE
                textSize = EDGE * 0.36f
                textAlign = Paint.Align.CENTER
                typeface = Typeface.DEFAULT_BOLD
            }
            val trimmed = label.trim()
            val initial = if (trimmed.isEmpty()) "?"
            else String(Character.toChars(trimmed.codePointAt(0))).uppercase()
            canvas.drawText(initial, EDGE / 2f, EDGE / 2f - (paint.descent() + paint.ascent()) / 2, paint)
        }
        return IconCompat.createWithAdaptiveBitmap(bitmap)
    }
}

package com.cronosedital.app.ankidroid

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import java.util.concurrent.Executors

/**
 * Ponte com o ContentProvider público do AnkiDroid (FlashCardsContract).
 * Só transporte: as regras de negócio ficam no Dart (lib/ankidroid/).
 * Todas as chamadas ao provider rodam fora da thread principal.
 */
class AnkiDroidBridge(private val activity: Activity) {
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pendingPermission: MethodChannel.Result? = null

    private val resolver get() = activity.contentResolver

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(status())
            "requestPermission" -> requestPermission(result)
            "openAnkiDroid" -> result.success(openAnkiDroid())
            else -> runIo(result) { dispatch(call) }
        }
    }

    private fun dispatch(call: MethodCall): Any? =
        when (call.method) {
            "ensureNoteType" ->
                ensureNoteType(
                    call.argument<String>("name")!!,
                    call.argument<List<String>>("fields")!!,
                    call.argument<String>("qfmt")!!,
                    call.argument<String>("afmt")!!,
                    call.argument<String>("css"),
                )
            "ensureDeck" -> ensureDeck(call.argument<String>("name")!!)
            "deckExists" -> deckName(call.longArg("deckId")) != null
            "findNotes" -> findNotes(call.argument<String>("query")!!)
            "noteExists" -> noteExists(call.longArg("noteId"))
            "addNote" ->
                addNote(
                    call.longArg("modelId"),
                    call.longArg("deckId"),
                    call.argument<List<String>>("fields")!!,
                    call.argument<List<String>>("tags") ?: emptyList(),
                )
            "moveNoteToDeck" -> moveNoteToDeck(call.longArg("noteId"), call.longArg("deckId"))
            "addMedia" -> addMedia(call.argument<String>("name")!!, call.argument<ByteArray>("bytes")!!)
            "listDecks" -> listDecks()
            "readDeck" -> readDeck(call.longArg("deckId"), call.argument<Int>("maxNotes") ?: 100000)
            "deckCounts" -> deckCounts(call.argument<List<Number>>("deckIds")!!.map { it.toLong() })
            "nextCard" -> nextCard(call.longArg("deckId"))
            "answerCard" ->
                answerCard(
                    call.longArg("noteId"),
                    call.argument<Int>("ord")!!,
                    call.argument<Int>("ease")!!,
                    call.longArg("timeTaken"),
                )
            "buryCard" -> buryOrSuspend(call.longArg("noteId"), call.argument<Int>("ord")!!, bury = true)
            "suspendCard" -> buryOrSuspend(call.longArg("noteId"), call.argument<Int>("ord")!!, bury = false)
            else -> throw UnsupportedOperationException(call.method)
        }

    private fun MethodCall.longArg(name: String): Long = (argument<Number>(name) ?: error("$name ausente")).toLong()

    private fun runIo(
        result: MethodChannel.Result,
        block: () -> Any?,
    ) {
        executor.execute {
            try {
                val value = block()
                main.post { result.success(value) }
            } catch (e: SecurityException) {
                main.post { result.error("permission", e.message, null) }
            } catch (e: UnsupportedOperationException) {
                main.post { result.notImplemented() }
            } catch (e: Exception) {
                main.post { result.error("ankidroid", "${e.javaClass.simpleName}: ${e.message}", null) }
            }
        }
    }

    // ---------------------------------------------------------------- status

    fun packageName(): String? {
        val pm = activity.packageManager
        val info =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.resolveContentProvider(AUTHORITY, PackageManager.ComponentInfoFlags.of(0L))
            } else {
                @Suppress("DEPRECATION")
                pm.resolveContentProvider(AUTHORITY, 0)
            }
        return info?.packageName
    }

    private fun hasPermission(): Boolean = activity.checkSelfPermission(PERMISSION) == PackageManager.PERMISSION_GRANTED

    private fun status(): Map<String, Any?> {
        val pkg = packageName()
        return mapOf(
            "installed" to (pkg != null),
            "package" to pkg,
            "permission" to (pkg != null && hasPermission()),
        )
    }

    private fun requestPermission(result: MethodChannel.Result) {
        if (packageName() == null) {
            result.success(false)
            return
        }
        if (hasPermission()) {
            result.success(true)
            return
        }
        if (pendingPermission != null) {
            result.error("permission_pending", "Pedido de permissão em andamento", null)
            return
        }
        pendingPermission = result
        activity.requestPermissions(arrayOf(PERMISSION), REQUEST_CODE)
    }

    /** Chamado por MainActivity.onRequestPermissionsResult. Retorna true se tratou. */
    fun onPermissionResult(
        requestCode: Int,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val r = pendingPermission
        pendingPermission = null
        r?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        return true
    }

    private fun openAnkiDroid(): Boolean {
        val pkg = packageName() ?: return false
        val intent = activity.packageManager.getLaunchIntentForPackage(pkg) ?: return false
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        activity.startActivity(intent)
        return true
    }

    // ------------------------------------------------------------ note types

    private fun ensureNoteType(
        name: String,
        fields: List<String>,
        qfmt: String,
        afmt: String,
        css: String?,
    ): Long {
        val wanted = fields.joinToString(FIELD_SEPARATOR)
        resolver.query(MODELS_URI, arrayOf(M_ID, M_NAME, M_FIELD_NAMES), null, null, null)?.use { c ->
            while (c.moveToNext()) {
                if (c.str(M_NAME) == name && c.str(M_FIELD_NAMES) == wanted) return c.long(M_ID)
            }
        }
        val values =
            ContentValues().apply {
                put(M_NAME, name)
                put(M_FIELD_NAMES, wanted)
                put(M_NUM_CARDS, 1)
                if (css != null) put(M_CSS, css)
                put(M_SORT_FIELD_INDEX, 0)
            }
        val modelUri = resolver.insert(MODELS_URI, values) ?: error("AnkiDroid recusou criar o tipo de nota")
        val template = Uri.withAppendedPath(Uri.withAppendedPath(modelUri, "templates"), "0")
        val tv =
            ContentValues().apply {
                put(T_NAME, "Cartão")
                put(T_QFMT, qfmt)
                put(T_AFMT, afmt)
            }
        resolver.update(template, tv, null, null)
        return modelUri.lastPathSegment!!.toLong()
    }

    // ----------------------------------------------------------------- decks

    private fun deckName(deckId: Long): String? =
        resolver.query(Uri.withAppendedPath(DECKS_URI, deckId.toString()), arrayOf(D_ID, D_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst() && c.long(D_ID) == deckId) c.str(D_NAME) else null
        }

    private fun ensureDeck(name: String): Long {
        resolver.query(DECKS_URI, arrayOf(D_ID, D_NAME), null, null, null)?.use { c ->
            while (c.moveToNext()) {
                if (c.str(D_NAME) == name) return c.long(D_ID)
            }
        }
        val uri =
            resolver.insert(DECKS_URI, ContentValues().apply { put(D_NAME, name) })
                ?: error("AnkiDroid recusou criar o baralho")
        return uri.lastPathSegment!!.toLong()
    }

    private fun deckCounts(ids: List<Long>): Map<String, List<Int>> {
        val wanted = ids.toSet()
        val out = HashMap<String, List<Int>>()
        resolver.query(DECKS_URI, arrayOf(D_ID, D_COUNTS), null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val id = c.long(D_ID)
                if (id !in wanted) continue
                val arr = JSONArray(c.str(D_COUNTS) ?: "[0,0,0]")
                out[id.toString()] = List(3) { arr.optInt(it, 0) }
            }
        }
        return out
    }

    // ----------------------------------------------------------------- notes

    private fun findNotes(query: String): List<Long> {
        val ids = ArrayList<Long>()
        resolver.query(NOTES_URI, arrayOf(N_ID), query, null, null)?.use { c ->
            while (c.moveToNext()) ids.add(c.long(N_ID))
        }
        return ids
    }

    private fun noteExists(noteId: Long): Boolean =
        resolver.query(Uri.withAppendedPath(NOTES_URI, noteId.toString()), arrayOf(N_ID), null, null, null)?.use {
            it.moveToFirst()
        } ?: false

    private fun addNote(
        modelId: Long,
        deckId: Long,
        fields: List<String>,
        tags: List<String>,
    ): Long {
        val values =
            ContentValues().apply {
                put(N_MID, modelId)
                put(N_FLDS, fields.joinToString(FIELD_SEPARATOR))
                put(N_TAGS, tags.joinToString(" ", prefix = " ", postfix = " ") { it.replace(' ', '_') })
            }
        val noteUri = resolver.insert(NOTES_URI, values) ?: error("AnkiDroid recusou criar a nota")
        val noteId = noteUri.lastPathSegment!!.toLong()
        moveNoteToDeck(noteId, deckId)
        return noteId
    }

    private fun moveNoteToDeck(
        noteId: Long,
        deckId: Long,
    ): Int {
        val cardsUri = Uri.withAppendedPath(Uri.withAppendedPath(NOTES_URI, noteId.toString()), "cards")
        var moved = 0
        resolver.query(cardsUri, arrayOf(C_ORD), null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val ord = c.str(C_ORD)
                val cv = ContentValues().apply { put(C_DECK_ID, deckId) }
                moved += resolver.update(Uri.withAppendedPath(cardsUri, ord), cv, null, null)
            }
        }
        return moved
    }

    // ---------------------------------------------------------------- import

    private fun listDecks(): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        resolver.query(DECKS_URI, arrayOf(D_ID, D_NAME), null, null, null)?.use { c ->
            while (c.moveToNext()) out.add(mapOf("id" to c.long(D_ID), "name" to c.str(D_NAME)))
        }
        return out
    }

    private fun Cursor.optLong(col: String): Long? {
        val i = getColumnIndex(col)
        return if (i < 0 || isNull(i)) null else getLong(i)
    }

    private fun Cursor.optDouble(col: String): Double? {
        val i = getColumnIndex(col)
        return if (i < 0 || isNull(i)) null else getDouble(i)
    }

    /**
     * Lê um baralho (com subbaralhos) do AnkiDroid: tipos de nota, templates,
     * notas e cards. As colunas de agendamento só existem em versões recentes
     * do AnkiDroid; nas antigas, cai para as colunas básicas.
     */
    private fun readDeck(
        deckId: Long,
        maxNotes: Int,
    ): Map<String, Any?> {
        val decks = listDecks()
        val root = decks.firstOrNull { it["id"] == deckId }?.get("name") as? String ?: error("baralho não encontrado")
        val subtree = decks.filter { val n = it["name"] as String; n == root || n.startsWith("$root::") }
        val deckIds = subtree.map { it["id"] as Long }.toSet()
        val query = "deck:\"" + root.replace("\\", "\\\\").replace("\"", "\\\"").replace("*", "\\*").replace("_", "\\_") + "\""

        val notes = ArrayList<Map<String, Any?>>()
        resolver.query(NOTES_URI, arrayOf(N_ID, N_GUID, N_MID, N_FLDS, N_TAGS), query, null, null)?.use { c ->
            while (c.moveToNext()) {
                if (notes.size >= maxNotes) error("O baralho tem mais de $maxNotes notas")
                notes.add(
                    mapOf(
                        "id" to c.long(N_ID),
                        "guid" to c.str(N_GUID),
                        "mid" to c.long(N_MID),
                        "flds" to c.str(N_FLDS),
                        "tags" to c.str(N_TAGS),
                    ),
                )
            }
        }

        val models = HashMap<Long, Map<String, Any?>>()
        for (mid in notes.map { it["mid"] as Long }.toSet()) {
            val muri = Uri.withAppendedPath(MODELS_URI, mid.toString())
            var model: MutableMap<String, Any?>? = null
            resolver.query(muri, arrayOf(M_ID, M_NAME, M_FIELD_NAMES, M_TYPE), null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    model =
                        mutableMapOf(
                            "id" to mid,
                            "name" to c.str(M_NAME),
                            "fields" to c.str(M_FIELD_NAMES),
                            "type" to c.optLong(M_TYPE),
                        )
                }
            }
            val m = model ?: continue
            val templates = ArrayList<Map<String, Any?>>()
            resolver.query(Uri.withAppendedPath(muri, "templates"), arrayOf(T_NAME, T_QFMT, T_AFMT), null, null, null)?.use { c ->
                while (c.moveToNext()) {
                    templates.add(mapOf("name" to c.str(T_NAME), "qfmt" to c.str(T_QFMT), "afmt" to c.str(T_AFMT)))
                }
            }
            m["templates"] = templates
            models[mid] = m
        }

        val basic = arrayOf(C_NOTE_ID, C_ORD, C_DECK_ID)
        val extended =
            basic +
                arrayOf(
                    C_ID, C_TYPE, C_QUEUE, C_INTERVAL, C_FACTOR, C_REPS, C_LAPSES,
                    C_FSRS_S, C_FSRS_D, C_LAST_REVIEW, C_ORIGINAL_DECK,
                )
        var full = true
        val cards = ArrayList<Map<String, Any?>>()
        for (n in notes) {
            val nid = n["id"] as Long
            val curi = Uri.withAppendedPath(Uri.withAppendedPath(NOTES_URI, nid.toString()), "cards")
            val c =
                if (full) {
                    try {
                        resolver.query(curi, extended, null, null, null)
                    } catch (e: Exception) {
                        full = false
                        resolver.query(curi, basic, null, null, null)
                    }
                } else {
                    resolver.query(curi, basic, null, null, null)
                }
            c?.use {
                while (it.moveToNext()) {
                    val did = it.long(C_DECK_ID)
                    val odid = it.optLong(C_ORIGINAL_DECK)?.takeIf { v -> v != 0L }
                    val realDeck = odid ?: did
                    if (realDeck !in deckIds) continue
                    cards.add(
                        mapOf(
                            "nid" to nid,
                            "ord" to it.long(C_ORD),
                            "did" to realDeck,
                            "id" to it.optLong(C_ID),
                            "type" to it.optLong(C_TYPE),
                            "queue" to it.optLong(C_QUEUE),
                            "ivl" to it.optLong(C_INTERVAL),
                            "factor" to it.optLong(C_FACTOR),
                            "reps" to it.optLong(C_REPS),
                            "lapses" to it.optLong(C_LAPSES),
                            "stability" to it.optDouble(C_FSRS_S),
                            "difficulty" to it.optDouble(C_FSRS_D),
                            "lastReview" to it.optLong(C_LAST_REVIEW),
                        ),
                    )
                }
            }
        }
        return mapOf(
            "decks" to subtree,
            "models" to models.values.toList(),
            "notes" to notes,
            "cards" to cards,
            "scheduling" to full,
        )
    }

    // ----------------------------------------------------------------- media

    /** Copia a mídia para o AnkiDroid; devolve o nome que ele deu ao arquivo. */
    private fun addMedia(
        name: String,
        bytes: ByteArray,
    ): String? {
        val pkg = packageName() ?: return null
        val dir = java.io.File(activity.cacheDir, MidiaParaAnkiDroidProvider.DIR).apply { mkdirs() }
        val safe = name.replace(Regex("[^A-Za-z0-9._-]"), "_").take(120)
        val file = java.io.File(dir, safe)
        file.writeBytes(bytes)
        val uri = Uri.parse("content://${activity.packageName}.ankidroid_media/$safe")
        activity.grantUriPermission(pkg, uri, android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
        try {
            val preferred = safe.substringBeforeLast('.', safe)
            val values =
                ContentValues().apply {
                    put(MEDIA_FILE_URI, uri.toString())
                    put(MEDIA_PREFERRED_NAME, preferred)
                }
            val result = resolver.insert(MEDIA_URI, values) ?: return null
            return java.io.File(result.path ?: return null).name
        } finally {
            activity.revokeUriPermission(uri, android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
            file.delete()
        }
    }

    // ------------------------------------------------------------- reviewing

    private fun nextCard(deckId: Long): Map<String, Any?>? {
        val cols = arrayOf(R_NOTE_ID, R_ORD, R_BUTTON_COUNT, R_NEXT_TIMES)
        val row =
            resolver.query(SCHEDULE_URI, cols, "limit=?,deckID=?", arrayOf("1", deckId.toString()), null)?.use { c ->
                if (!c.moveToFirst()) {
                    null
                } else {
                    val times = JSONArray(c.str(R_NEXT_TIMES) ?: "[]")
                    mapOf(
                        "noteId" to c.long(R_NOTE_ID),
                        "ord" to c.getInt(c.getColumnIndexOrThrow(R_ORD)),
                        "buttonCount" to c.getInt(c.getColumnIndexOrThrow(R_BUTTON_COUNT)),
                        "nextReviewTimes" to List(times.length()) { times.optString(it) },
                    )
                }
            } ?: return null
        val cardUri =
            Uri.withAppendedPath(
                Uri.withAppendedPath(Uri.withAppendedPath(NOTES_URI, row["noteId"].toString()), "cards"),
                row["ord"].toString(),
            )
        val text =
            resolver.query(cardUri, arrayOf(C_QUESTION, C_ANSWER_PURE, C_DECK_ID), null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    mapOf("question" to c.str(C_QUESTION), "answer" to c.str(C_ANSWER_PURE), "cardDeckId" to c.long(C_DECK_ID))
                } else {
                    emptyMap()
                }
            } ?: emptyMap()
        return row + text
    }

    private fun answerCard(
        noteId: Long,
        ord: Int,
        ease: Int,
        timeTaken: Long,
    ): Boolean {
        require(ease in 1..4) { "ease inválido: $ease" }
        val v =
            ContentValues().apply {
                put(R_NOTE_ID, noteId)
                put(R_ORD, ord)
                put(R_EASE, ease)
                put(R_TIME_TAKEN, timeTaken)
            }
        return resolver.update(SCHEDULE_URI, v, null, null) > 0
    }

    private fun buryOrSuspend(
        noteId: Long,
        ord: Int,
        bury: Boolean,
    ): Boolean {
        val v =
            ContentValues().apply {
                put(R_NOTE_ID, noteId)
                put(R_ORD, ord)
                put(if (bury) R_BURY else R_SUSPEND, 1)
            }
        return resolver.update(SCHEDULE_URI, v, null, null) > 0
    }

    private fun Cursor.str(col: String): String? = getString(getColumnIndexOrThrow(col))

    private fun Cursor.long(col: String): Long = getLong(getColumnIndexOrThrow(col))

    companion object {
        const val CHANNEL = "com.cronosedital.app/ankidroid"
        const val REQUEST_CODE = 4021

        // Constantes do FlashCardsContract (AnkiDroid api), copiadas para não depender da biblioteca.
        const val AUTHORITY = "com.ichi2.anki.flashcards"
        const val PERMISSION = "com.ichi2.anki.permission.READ_WRITE_DATABASE"
        const val FIELD_SEPARATOR = "\u001f"
        private val BASE: Uri = Uri.parse("content://$AUTHORITY")
        private val NOTES_URI: Uri = Uri.withAppendedPath(BASE, "notes")
        private val MODELS_URI: Uri = Uri.withAppendedPath(BASE, "models")
        private val DECKS_URI: Uri = Uri.withAppendedPath(BASE, "decks")
        private val SCHEDULE_URI: Uri = Uri.withAppendedPath(BASE, "schedule")
        private val MEDIA_URI: Uri = Uri.withAppendedPath(BASE, "media")
        private const val MEDIA_FILE_URI = "file_uri"
        private const val MEDIA_PREFERRED_NAME = "preferred_name"

        private const val N_ID = "_id"
        private const val N_MID = "mid"
        private const val N_FLDS = "flds"
        private const val N_TAGS = "tags"
        private const val N_GUID = "guid"
        private const val M_TYPE = "type"
        private const val C_ID = "_id"
        private const val C_NOTE_ID = "note_id"
        private const val C_TYPE = "type"
        private const val C_QUEUE = "queue"
        private const val C_INTERVAL = "interval"
        private const val C_FACTOR = "sm2_factor"
        private const val C_REPS = "reps"
        private const val C_LAPSES = "lapses"
        private const val C_FSRS_S = "fsrs_stability"
        private const val C_FSRS_D = "fsrs_difficulty"
        private const val C_LAST_REVIEW = "last_review_time_secs"
        private const val C_ORIGINAL_DECK = "original_deck_id"
        private const val M_ID = "_id"
        private const val M_NAME = "name"
        private const val M_FIELD_NAMES = "field_names"
        private const val M_NUM_CARDS = "num_cards"
        private const val M_CSS = "css"
        private const val M_SORT_FIELD_INDEX = "sort_field_index"
        private const val T_NAME = "card_template_name"
        private const val T_QFMT = "question_format"
        private const val T_AFMT = "answer_format"
        private const val D_ID = "deck_id"
        private const val D_NAME = "deck_name"
        private const val D_COUNTS = "deck_count"
        private const val C_ORD = "ord"
        private const val C_DECK_ID = "deck_id"
        private const val C_QUESTION = "question"
        private const val C_ANSWER_PURE = "answer_pure"
        private const val R_NOTE_ID = "note_id"
        private const val R_ORD = "ord"
        private const val R_BUTTON_COUNT = "button_count"
        private const val R_NEXT_TIMES = "next_review_times"
        private const val R_EASE = "answer_ease"
        private const val R_TIME_TAKEN = "time_taken"
        private const val R_BURY = "buried"
        private const val R_SUSPEND = "suspended"

        fun isInstalled(context: Context): Boolean =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.packageManager.resolveContentProvider(AUTHORITY, PackageManager.ComponentInfoFlags.of(0L)) != null
            } else {
                @Suppress("DEPRECATION")
                context.packageManager.resolveContentProvider(AUTHORITY, 0) != null
            }
    }
}

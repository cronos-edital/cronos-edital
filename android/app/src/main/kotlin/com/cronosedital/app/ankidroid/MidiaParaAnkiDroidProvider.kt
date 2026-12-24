package com.cronosedital.app.ankidroid

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import java.io.File
import java.io.FileNotFoundException

/**
 * Entrega ao AnkiDroid, por um instante, os arquivos de mídia que vão junto
 * com os cards (o AnkiDroid só aceita mídia por URI). Não exportado: o acesso
 * é concedido com grantUriPermission só ao pacote do AnkiDroid e revogado
 * logo depois do envio.
 */
class MidiaParaAnkiDroidProvider : ContentProvider() {
    override fun onCreate(): Boolean = true

    private fun arquivo(uri: Uri): File {
        val ctx = context ?: throw FileNotFoundException()
        val dir = File(ctx.cacheDir, DIR).canonicalFile
        val nome = uri.lastPathSegment ?: throw FileNotFoundException()
        val f = File(dir, nome).canonicalFile
        if (f.parentFile != dir || !f.isFile) throw FileNotFoundException(nome)
        return f
    }

    override fun getType(uri: Uri): String = mimeDe(uri.lastPathSegment ?: "")

    override fun openFile(
        uri: Uri,
        mode: String,
    ): ParcelFileDescriptor {
        if (mode != "r") throw SecurityException("somente leitura")
        return ParcelFileDescriptor.open(arquivo(uri), ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor {
        val f = arquivo(uri)
        val cols = projection ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val row = cols.map { if (it == OpenableColumns.SIZE) f.length() else f.name }.toTypedArray<Any?>()
        return MatrixCursor(cols, 1).apply { addRow(row) }
    }

    override fun insert(
        uri: Uri,
        values: ContentValues?,
    ): Uri? = null

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int = 0

    override fun delete(
        uri: Uri,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int = 0

    companion object {
        const val DIR = "ankidroid_media"

        fun mimeDe(nome: String): String {
            val n = nome.lowercase()
            return when {
                n.endsWith(".png") -> "image/png"
                n.endsWith(".jpg") || n.endsWith(".jpeg") -> "image/jpeg"
                n.endsWith(".gif") -> "image/gif"
                n.endsWith(".webp") -> "image/webp"
                n.endsWith(".svg") -> "image/svg+xml"
                n.endsWith(".bmp") -> "image/bmp"
                n.endsWith(".mp3") -> "audio/mpeg"
                n.endsWith(".ogg") || n.endsWith(".oga") -> "audio/ogg"
                n.endsWith(".wav") -> "audio/x-wav"
                n.endsWith(".m4a") -> "audio/mp4"
                n.endsWith(".aac") -> "audio/aac"
                n.endsWith(".opus") -> "audio/opus"
                n.endsWith(".flac") -> "audio/flac"
                else -> "application/octet-stream"
            }
        }
    }
}

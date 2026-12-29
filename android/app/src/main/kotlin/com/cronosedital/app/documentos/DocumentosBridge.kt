package com.cronosedital.app.documentos

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Aponta para documentos do usuário SEM copiá-los (Storage Access Framework).
 * O seletor do sistema entrega um content:// com permissão de leitura
 * persistente; nenhuma permissão de armazenamento é pedida ao usuário.
 * Só transporte: as regras ficam no Dart (lib/servicos/fonte_documentos.dart).
 */
class DocumentosBridge(private val activity: Activity) {
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pendingPick: MethodChannel.Result? = null

    private val resolver get() = activity.contentResolver

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "escolher" ->
                escolher(
                    call.argument<List<String>>("extensoes") ?: emptyList(),
                    call.argument<Boolean>("multiplo") ?: false,
                    result,
                )
            "metadados" -> runIo(result) { metadados(uriDe(call)) }
            "ler" -> runIo(result) { ler(uriDe(call)) }
            "sha256" -> runIo(result) { sha256(uriDe(call)) }
            "abrir" -> result.success(abrir(uriDe(call), call.argument<String>("mime")))
            "liberar" -> {
                liberar(uriDe(call))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun uriDe(call: MethodCall): Uri = Uri.parse(call.argument<String>("uri")!!)

    private fun runIo(result: MethodChannel.Result, block: () -> Any?) {
        executor.execute {
            val resposta =
                try {
                    Resposta.ok(block())
                } catch (e: Exception) {
                    Resposta.erro(e)
                }
            main.post {
                if (resposta.erro != null) {
                    result.error("documentos", resposta.erro.message, null)
                } else {
                    result.success(resposta.valor)
                }
            }
        }
    }

    private class Resposta(val valor: Any?, val erro: Exception?) {
        companion object {
            fun ok(v: Any?) = Resposta(v, null)
            fun erro(e: Exception) = Resposta(null, e)
        }
    }

    // --- seletor ---------------------------------------------------------

    private fun mimesDe(extensoes: List<String>): List<String> {
        val mimes = linkedSetOf<String>()
        for (e in extensoes) {
            when (e.lowercase()) {
                "pdf" -> mimes.add("application/pdf")
                "epub" -> mimes.add("application/epub+zip")
                "txt" -> mimes.add("text/plain")
                // .md costuma chegar como text/markdown ou octet-stream.
                "md" -> {
                    mimes.add("text/markdown")
                    mimes.add("application/octet-stream")
                }
                "mp4", "mkv", "avi", "mov", "webm", "m4v" -> mimes.add("video/*")
                else -> mimes.add("application/octet-stream")
            }
        }
        return if (mimes.isEmpty()) listOf("*/*") else mimes.toList()
    }

    private fun escolher(extensoes: List<String>, multiplo: Boolean, result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("documentos", "Já existe uma seleção em andamento.", null)
            return
        }
        val mimes = mimesDe(extensoes)
        val intent =
            Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = if (mimes.size == 1) mimes[0] else "*/*"
                if (mimes.size > 1) putExtra(Intent.EXTRA_MIME_TYPES, mimes.toTypedArray())
                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, multiplo)
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
                )
            }
        pendingPick = result
        try {
            activity.startActivityForResult(intent, REQUEST_PICK)
        } catch (e: ActivityNotFoundException) {
            pendingPick = null
            result.error("documentos", "Nenhum seletor de arquivos disponível.", null)
        }
    }

    /** Devolve true se o resultado era deste bridge. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_PICK) return false
        val result = pendingPick ?: return true
        pendingPick = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(emptyList<Map<String, Any?>>())
            return true
        }
        val uris = mutableListOf<Uri>()
        data.clipData?.let { clip ->
            for (i in 0 until clip.itemCount) uris.add(clip.getItemAt(i).uri)
        }
        data.data?.let { if (!uris.contains(it)) uris.add(it) }

        val saida = mutableListOf<Map<String, Any?>>()
        for (uri in uris) {
            try {
                resolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            } catch (e: SecurityException) {
                result.error(
                    "documentos",
                    "O Android não permite guardar mais arquivos apontados (limite de permissões atingido). Remova itens da Biblioteca e tente de novo.",
                    null,
                )
                return true
            }
            dadosDe(uri)?.let { saida.add(it) }
        }
        result.success(saida)
        return true
    }

    // --- operações ---------------------------------------------------------

    private fun temPermissao(uri: Uri): Boolean =
        resolver.persistedUriPermissions.any { it.uri == uri && it.isReadPermission }

    private fun dadosDe(uri: Uri): Map<String, Any?>? {
        val cursor =
            try {
                resolver.query(
                    uri,
                    arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                    null,
                    null,
                    null,
                )
            } catch (e: Exception) {
                null
            } ?: return null
        cursor.use {
            if (!it.moveToFirst()) return null
            val nome = it.getString(0) ?: uri.lastPathSegment ?: "arquivo"
            val tamanho = if (it.isNull(1)) 0L else it.getLong(1)
            return mapOf(
                "uri" to uri.toString(),
                "nome" to nome,
                "tamanho" to tamanho,
                "mime" to resolver.getType(uri),
            )
        }
    }

    /** Nulo se o documento sumiu ou este app não tem mais permissão. */
    private fun metadados(uri: Uri): Map<String, Any?>? {
        if (!temPermissao(uri)) return null
        val dados = dadosDe(uri) ?: return null
        // A consulta pode responder mesmo com o arquivo removido: confirma abrindo.
        return try {
            resolver.openAssetFileDescriptor(uri, "r")?.use { dados }
        } catch (e: Exception) {
            null
        }
    }

    private fun ler(uri: Uri): ByteArray? {
        if (!temPermissao(uri)) return null
        return try {
            resolver.openInputStream(uri)?.use { it.readBytes() }
        } catch (e: Exception) {
            null
        }
    }

    private fun sha256(uri: Uri): String? {
        if (!temPermissao(uri)) return null
        return try {
            val md = MessageDigest.getInstance("SHA-256")
            resolver.openInputStream(uri)?.use { entrada ->
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    val n = entrada.read(buffer)
                    if (n < 0) break
                    md.update(buffer, 0, n)
                }
            } ?: return null
            md.digest().joinToString("") { "%02x".format(it) }
        } catch (e: Exception) {
            null
        }
    }

    private fun abrir(uri: Uri, mime: String?): Boolean {
        if (!temPermissao(uri)) return false
        val tipo = mime ?: resolver.getType(uri) ?: "*/*"
        val intent =
            Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, tipo)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        return try {
            activity.startActivity(intent)
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private fun liberar(uri: Uri) {
        try {
            resolver.releasePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } catch (e: Exception) {
            // Já liberada ou nunca guardada: nada a fazer.
        }
    }

    companion object {
        const val CHANNEL = "cronos/documentos"
        private const val REQUEST_PICK = 3307
    }
}

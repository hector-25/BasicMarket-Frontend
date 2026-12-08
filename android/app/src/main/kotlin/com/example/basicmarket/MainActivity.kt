package com.example.basicmarket

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "basicmarket/comprobante_selector"
    private val requestCode = 6412
    private val hardLimit = 10 * 1024 * 1024
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null
    private var maxBytes = 0

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "basicmarket/operacion_pendiente")
            .setMethodCallHandler { call, result ->
                val prefs = getSharedPreferences("operacion_pendiente", MODE_PRIVATE)
                val uuid = Regex("^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")
                try {
                    when (call.method) {
                        "read" -> result.success(prefs.getString("clave", null))
                        "create" -> {
                            val key = call.argument<String>("clave")
                            if (key == null || !uuid.matches(key) || prefs.contains("clave")) {
                                result.error("blocked", "Existe una operación pendiente o la clave no es válida.", null)
                            } else if (!prefs.edit().putString("clave", key).commit()) {
                                result.error("storage", "No se pudo guardar la referencia.", null)
                            } else result.success(true)
                        }
                        "clear" -> {
                            val key = call.argument<String>("clave")
                            if (key == null || prefs.getString("clave", null) != key || !prefs.edit().remove("clave").commit()) {
                                result.error("storage", "No se pudo liberar la referencia.", null)
                            } else result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("storage", "No se pudo acceder a la referencia.", null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method != "select") {
                    result.notImplemented()
                } else if (pending != null) {
                    result.error("busy", "Ya hay una selección en curso.", null)
                } else {
                    val limit = call.argument<Int>("maxBytes")
                    if (limit == null || limit < 1 || limit > hardLimit) {
                        result.error("invalid_limit", "Límite de archivo inválido.", null)
                    } else {
                        maxBytes = limit
                        pending = result
                        try {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                                putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("image/jpeg", "image/png", "application/pdf"))
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, requestCode)
                        } catch (_: Exception) {
                            finishError("unavailable", "No se pudo abrir el selector.")
                        }
                    }
                }
            }
    }

    @Deprecated("Android activity result callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != this.requestCode || pending == null) return
        if (resultCode == Activity.RESULT_CANCELED) {
            val result = pending
            pending = null
            result?.success(null)
            return
        }
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || uri.scheme != "content") {
            finishError("invalid_file", "No se pudo leer el archivo seleccionado.")
            return
        }
        val limit = maxBytes
        executor.execute {
            try {
                val bytes = readLimited(uri, limit)
                val mime = detectType(bytes)
                mainHandler.post {
                    if (mime == null) finishError("invalid_file", "Formato de archivo no admitido.")
                    else {
                        val result = pending
                        pending = null
                        result?.success(mapOf("bytes" to bytes, "mimeType" to mime))
                    }
                }
            } catch (_: FileTooLargeException) {
                mainHandler.post { finishError("too_large", "El archivo supera el límite permitido.") }
            } catch (_: Exception) {
                mainHandler.post { finishError("unavailable", "No se pudo leer el archivo seleccionado.") }
            }
        }
    }

    private fun readLimited(uri: Uri, limit: Int): ByteArray {
        val stream = contentResolver.openInputStream(uri) ?: throw IllegalStateException()
        return stream.use { input ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            var total = 0
            while (true) {
                // Leer como máximo un byte adicional para detectar exceso sin cargarlo entero.
                val read = input.read(buffer, 0, minOf(buffer.size, limit - total + 1))
                if (read < 0) break
                if (read == 0) throw IllegalStateException()
                total += read
                if (total > limit) throw FileTooLargeException()
                output.write(buffer, 0, read)
            }
            output.toByteArray()
        }
    }

    private fun detectType(bytes: ByteArray): String? {
        fun startsWith(vararg prefix: Int) = bytes.size >= prefix.size &&
            prefix.indices.all { (bytes[it].toInt() and 0xff) == prefix[it] }
        return when {
            startsWith(0xff, 0xd8, 0xff) -> "image/jpeg"
            startsWith(0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a) -> "image/png"
            startsWith(0x25, 0x50, 0x44, 0x46, 0x2d) -> "application/pdf"
            else -> null
        }
    }

    private fun finishError(code: String, message: String) {
        val result = pending
        pending = null
        result?.error(code, message, null)
    }

    override fun onDestroy() {
        finishError("unavailable", "Se interrumpió la selección del archivo.")
        executor.shutdownNow()
        super.onDestroy()
    }

    private class FileTooLargeException : Exception()
}

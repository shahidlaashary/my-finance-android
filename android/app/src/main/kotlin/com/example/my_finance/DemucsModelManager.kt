package com.example.my_finance

import android.content.Context
import android.os.Build
import android.os.Environment
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/** Keeps the 55 MB MIT htdemucs_6s weights in Documents/MyFinance/AIModels. */
internal class DemucsModelManager(
    context: Context,
    private val onProgress: (Map<String, Any>) -> Unit,
) {
    private val appContext = context.applicationContext

    companion object {
        private const val MODEL_URL =
            "https://huggingface.co/adefossez/HTDemucs-6s/resolve/3c5ee475be622df764938de97e4281a7b07ffa58/5c90dfd2.safetensors"
        private const val MODEL_SHA256 =
            "d2a1745f0744721f6b8ca5bf469b67c651ea5ed1b52998cab033b2158609d411"
        private const val MAX_MODEL_BYTES = 2L * 1024L * 1024L * 1024L
    }

    private fun modelDirectory(): File {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            check(Environment.isExternalStorageManager()) {
                "Allow My Finance file access in Android Settings before downloading the stem model."
            }
        }
        val documents = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS)
        val directory = File(documents, "MyFinance/AIModels")
        check(directory.exists() || directory.mkdirs()) { "Could not create Documents/MyFinance/AIModels." }
        return directory
    }

    private fun modelFile(): File = File(modelDirectory(), "htdemucs_6s_v4_1.safetensors")

    fun modelStatus(): Map<String, Any> {
        val file = modelFile()
        val valid = file.isFile && file.length() > 0L && sha256(file) == MODEL_SHA256
        return mapOf(
            "downloaded" to valid,
            "path" to file.absolutePath,
            "sizeBytes" to if (valid) file.length() else 0L,
            "maximumModelBytes" to MAX_MODEL_BYTES,
            "directory" to file.parentFile!!.absolutePath,
            "model" to "Demucs v4.1 htdemucs_6s",
            "stems" to listOf("vocals", "drums", "bass", "other"),
            "modelPreserved" to true,
        )
    }

    fun downloadModel(): Map<String, Any> {
        val target = modelFile()
        if (target.isFile && target.length() > 0L && sha256(target) == MODEL_SHA256) {
            onProgress(mapOf("stage" to "stem_model_ready", "percent" to 100, "message" to "Demucs model is already downloaded."))
            return modelStatus()
        }
        val partial = File(target.parentFile, target.name + ".download")
        var offset = if (partial.exists()) partial.length() else 0L
        require(offset < MAX_MODEL_BYTES) { "Partial stem model file exceeds the 2 GB safety limit." }
        val connection = (URL(MODEL_URL).openConnection() as HttpURLConnection).apply {
            connectTimeout = 30000
            readTimeout = 60000
            instanceFollowRedirects = true
            if (offset > 0L) setRequestProperty("Range", "bytes=$offset-")
        }
        try {
            val code = connection.responseCode
            if (code == HttpURLConnection.HTTP_REQUESTED_RANGE_NOT_SATISFIABLE &&
                partial.isFile && sha256(partial) == MODEL_SHA256) {
                promoteVerified(partial, target)
                return modelStatus()
            }
            val append = offset > 0L && code == HttpURLConnection.HTTP_PARTIAL
            if (code != HttpURLConnection.HTTP_OK && !append) {
                throw IllegalStateException("Demucs model download failed (HTTP $code).")
            }
            if (!append) {
                offset = 0L
                if (partial.exists()) partial.delete()
            }
            val responseLength = connection.getHeaderFieldLong("Content-Length", -1L)
            val total = if (responseLength > 0L) offset + responseLength else -1L
            if (total > MAX_MODEL_BYTES) {
                throw IllegalStateException("Demucs model is larger than the 2 GB per-model limit.")
            }
            var received = offset
            connection.inputStream.use { input ->
                FileOutputStream(partial, append).buffered().use { output ->
                    val buffer = ByteArray(1024 * 256)
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        received += count
                        check(received <= MAX_MODEL_BYTES) {
                            "Demucs model download exceeded the 2 GB per-model limit."
                        }
                        output.write(buffer, 0, count)
                        val percent = if (total > 0L) (received * 100L / total).toInt() else 0
                        onProgress(mapOf(
                            "stage" to "stem_model_download",
                            "percent" to percent.coerceIn(0, 99),
                            "downloadedBytes" to received,
                            "totalBytes" to total,
                            "message" to "Downloading Demucs stem model · ${received / (1024 * 1024)} MB",
                        ))
                    }
                    output.flush()
                }
            }
            check(partial.isFile && partial.length() > 0L) { "Demucs model download is empty." }
            check(sha256(partial) == MODEL_SHA256) {
                partial.delete()
                "Demucs model SHA-256 verification failed; retry the download."
            }
            promoteVerified(partial, target)
            onProgress(mapOf("stage" to "stem_model_ready", "percent" to 100, "message" to "Demucs model downloaded and verified."))
            return modelStatus()
        } finally {
            connection.disconnect()
        }
    }

    private fun promoteVerified(partial: File, target: File) {
        if (target.exists()) {
            val backup = File(target.parentFile, target.name + ".previous")
            if (backup.exists()) throw IllegalStateException("A previous model backup already exists; it was preserved.")
            check(target.renameTo(backup)) { "Could not preserve the previous stem model file." }
        }
        check(partial.renameTo(target)) { "Could not finalize the verified stem model." }
    }

    fun separate(
        rawInputPath: String,
        outputDirectoryPath: String,
        sampleRate: Int,
        channels: Int,
        selectedSources: Set<String>,
    ): Map<String, Any> {
        val model = modelFile()
        check(model.isFile && sha256(model) == MODEL_SHA256) {
            "Download and verify the Demucs model before separating stems."
        }
        val raw = File(rawInputPath)
        check(raw.isFile && raw.length() > 0L) { "Prepared PCM input is missing." }
        require(sampleRate in 8000..192000 && channels in 1..8) { "Unsupported input audio format." }
        val allowed = setOf("vocals", "drums", "bass", "other", "guitar", "piano")
        require(selectedSources.isNotEmpty() && selectedSources.all(allowed::contains)) {
            "Select at least one supported stem."
        }
        val outputDirectory = File(outputDirectoryPath)
        check(outputDirectory.exists() || outputDirectory.mkdirs()) { "Could not create stem output directory." }
        DemucsNativeEngine.loadModel(model.absolutePath)
        val prepared = File(outputDirectory, "prepared_44100_stereo.f32")
        DemucsNativeEngine.prepareInput(raw.absolutePath, sampleRate, channels, prepared.absolutePath) { fraction, stage ->
            onProgress(mapOf(
                "stage" to "stem_prepare",
                "percent" to (fraction * 10).toInt().coerceIn(0, 10),
                "message" to "Preparing audio for Demucs · $stage",
            ))
            true
        }
        val computeInfo = DemucsNativeEngine.computeInfo(gpu = true, computeThreads = 0)
        val rms = DemucsNativeEngine.separate(
            prepared.absolutePath, outputDirectory.absolutePath,
            selected = selectedSources, threads = 1, computeThreads = 0, gpu = true,
        ) { fraction, stage ->
            onProgress(mapOf(
                "stage" to "stem_separation",
                "percent" to (10 + fraction * 90).toInt().coerceIn(10, 100),
                "message" to "Separating stems on this phone · $stage",
            ))
            true
        }
        val paths = selectedSources.associateWith { stem ->
            File(outputDirectory, "$stem.wav").absolutePath
        }
        paths.values.forEach { path ->
            check(File(path).isFile && File(path).length() > 44L) {
                "Demucs did not create a valid stem output."
            }
        }
        return mapOf(
            "paths" to paths,
            "computeInfo" to computeInfo,
            "rms" to rms.toList(),
            "engine" to "Demucs v4.1 native C++",
            "offline" to true,
            "threads" to 1,
        )
    }

    fun cancel() {
        try { DemucsNativeEngine.cancel() } catch (_: Throwable) {}
    }

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered().use { input ->
            val buffer = ByteArray(1024 * 256)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                digest.update(buffer, 0, count)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}

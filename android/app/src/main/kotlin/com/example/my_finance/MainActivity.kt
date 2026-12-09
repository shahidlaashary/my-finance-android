package com.example.my_finance

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.util.Collections
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import java.nio.ByteOrder
import android.os.Bundle
import android.os.StatFs
import android.telephony.TelephonyManager
import java.util.Locale
import java.util.TimeZone
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.EventChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.PI
import kotlin.math.sin

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private val decodeCancellation = ConcurrentHashMap<String, AtomicBoolean>()
        private val activePcmFiles = Collections.newSetFromMap(ConcurrentHashMap<String, Boolean>())
    }
    private val channelName = "my_finance/sound"
    private val aiMusicScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var aiMusicNativeEngine: AiMusicNativeEngine? = null
    private var aiMusicEventSink: EventChannel.EventSink? = null
    private var aiMusicActiveJob: Job? = null
    private var stemEventSink: EventChannel.EventSink? = null
    private var stemActiveJob: Job? = null
    private var demucsManager: DemucsModelManager? = null
    private var rvcEventSink: EventChannel.EventSink? = null
    private var rvcActiveJob: Job? = null
    private var rvcVoiceEngine: RvcVoiceConversionEngine? = null
    private val contentIdScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var contentIdTranscriptionJob: Job? = null
    private val contentIdPolyphonicTranscriber by lazy { ContentIdPolyphonicTranscriber() }

    private fun rvcEngine(): RvcVoiceConversionEngine =
        rvcVoiceEngine ?: RvcVoiceConversionEngine { event ->
            runOnUiThread { rvcEventSink?.success(event) }
        }.also { rvcVoiceEngine = it }

    private fun stemEngine(): DemucsModelManager =
        demucsManager ?: DemucsModelManager(this) { event ->
            runOnUiThread { stemEventSink?.success(event) }
        }.also { demucsManager = it }

    private fun musicEngine(): AiMusicNativeEngine =
        aiMusicNativeEngine ?: AiMusicNativeEngine(this) { event ->
            runOnUiThread { aiMusicEventSink?.success(event) }
        }.also { aiMusicNativeEngine = it }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "my_finance/ai_music_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    aiMusicEventSink = events
                }
                override fun onCancel(arguments: Any?) {
                    aiMusicEventSink = null
                }
            })
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "my_finance/stem_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    stemEventSink = events
                }
                override fun onCancel(arguments: Any?) {
                    stemEventSink = null
                }
            })
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "my_finance/rvc_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    rvcEventSink = events
                }
                override fun onCancel(arguments: Any?) {
                    rvcEventSink = null
                }
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "my_finance/ai_music")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestPersistentModelStorageAccess" -> {
                        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.R) {
                            if (android.os.Environment.isExternalStorageManager()) {
                                result.success(true)
                            } else {
                                val intent = android.content.Intent(
                                    android.provider.Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                                    android.net.Uri.parse("package:$packageName"),
                                )
                                startActivity(intent)
                                result.success(false)
                            }
                        } else {
                            // Android 10 uses QVAC's private cache; shared persistence requires Android 11+.
                            result.success(true)
                        }
                    }
                    "generateLyrics" -> {
                        if (aiMusicActiveJob?.isActive == true || stemActiveJob?.isActive == true || rvcActiveJob?.isActive == true) {
                            result.error("ENGINE_BUSY", "AI Music is already running.", null)
                        } else {
                            val topic = call.argument<String>("topic").orEmpty()
                            val language = call.argument<String>("language").orEmpty()
                            val genre = call.argument<String>("genre").orEmpty()
                            val mood = call.argument<String>("mood").orEmpty()
                            val gender = call.argument<String>("vocalGender").orEmpty()
                            val duration = call.argument<Int>("durationSeconds") ?: 180
                            aiMusicActiveJob = aiMusicScope.launch {
                                try {
                                    result.success(withContext(Dispatchers.IO) {
                                        musicEngine().generateLyrics(topic, language, genre, mood, gender, duration)
                                    })
                                } catch (error: CancellationException) {
                                    result.error("CANCELLED", "Lyrics generation was cancelled.", null)
                                } catch (error: Throwable) {
                                    result.error("LYRICS_GENERATION_FAILED", error.message, null)
                                } finally {
                                    aiMusicActiveJob = null
                                }
                            }
                        }
                    }
                    "requiredModelsStatus" -> {
                        val modelKey = call.argument<String>("modelKey") ?: "acestep-v15-turbo"
                        aiMusicScope.launch {
                            try {
                                result.success(withContext(Dispatchers.IO) {
                                    musicEngine().requiredModelsStatus(modelKey)
                                })
                            } catch (error: Throwable) {
                                result.error("REQUIRED_MODELS_STATUS_FAILED", error.message, null)
                            }
                        }
                    }
                    "modelStorageStatus" -> aiMusicScope.launch {
                        try {
                            result.success(withContext(Dispatchers.IO) { musicEngine().modelStorageStatus() })
                        } catch (error: Throwable) {
                            result.error("MODEL_STORAGE_STATUS_FAILED", error.message, null)
                        }
                    }
                    "deviceStatus" -> aiMusicScope.launch {
                        try {
                            result.success(withContext(Dispatchers.IO) { musicEngine().deviceStatus() })
                        } catch (error: Throwable) {
                            result.error("DEVICE_STATUS_FAILED", error.message, null)
                        }
                    }
                    "prepareModel" -> {
                        if (aiMusicActiveJob?.isActive == true) {
                            result.error("ENGINE_BUSY", "AI Music is already running.", null)
                        } else {
                            aiMusicActiveJob = aiMusicScope.launch {
                                try {
                                    val modelKey = call.argument<String>("modelKey") ?: "acestep-v15-turbo"
                                    result.success(withContext(Dispatchers.IO) { musicEngine().prepareModel(modelKey) })
                                } catch (error: CancellationException) {
                                    result.error("CANCELLED", "AI Music model preparation was cancelled.", null)
                                } catch (error: Throwable) {
                                    result.error("MODEL_PREPARATION_FAILED", error.message, null)
                                } finally {
                                    aiMusicActiveJob = null
                                }
                            }
                        }
                    }
                    "generate" -> {
                        if (aiMusicActiveJob?.isActive == true) {
                            result.error("ENGINE_BUSY", "AI Music is already running.", null)
                        } else {
                            val caption = call.argument<String>("caption").orEmpty()
                            val lyrics = call.argument<String>("lyrics").orEmpty()
                            val duration = call.argument<Int>("durationSeconds") ?: 180
                            val instrumental = call.argument<Boolean>("instrumental") ?: false
                            val vocalLanguage = call.argument<String>("language").orEmpty()
                            val modelKey = call.argument<String>("modelKey") ?: "acestep-v15-turbo"
                            val referenceAudioPath = call.argument<String>("referenceAudioPath")
                            val recoveryJobId = call.argument<String>("recoveryJobId")
                            val segments = call.argument<List<Map<String, Any?>>>("segments") ?: emptyList()
                            aiMusicActiveJob = aiMusicScope.launch {
                                try {
                                    val output = withContext(Dispatchers.IO) {
                                        musicEngine().generate(
                                            caption, lyrics, duration, instrumental, vocalLanguage,
                                            modelKey, referenceAudioPath, recoveryJobId, segments,
                                        )
                                    }
                                    result.success(output)
                                } catch (error: CancellationException) {
                                    result.error("CANCELLED", "AI Music generation was cancelled.", null)
                                } catch (error: Throwable) {
                                    result.error("GENERATION_FAILED", error.message, null)
                                } finally {
                                    aiMusicActiveJob = null
                                }
                            }
                        }
                    }
                    "stemModelStatus" -> try {
                        result.success(stemEngine().modelStatus())
                    } catch (error: Throwable) {
                        result.error("STEM_MODEL_STATUS_FAILED", error.message, null)
                    }
                    "downloadStemModel" -> {
                        if (stemActiveJob?.isActive == true || aiMusicActiveJob?.isActive == true) {
                            result.error("ENGINE_BUSY", "Another AI audio task is already running.", null)
                        } else {
                            stemActiveJob = aiMusicScope.launch {
                                try {
                                    result.success(withContext(Dispatchers.IO) { stemEngine().downloadModel() })
                                } catch (error: CancellationException) {
                                    result.error("CANCELLED", "Stem model download was cancelled.", null)
                                } catch (error: Throwable) {
                                    result.error("STEM_MODEL_DOWNLOAD_FAILED", error.message, null)
                                } finally { stemActiveJob = null }
                            }
                        }
                    }
                    "separateStems" -> {
                        if (stemActiveJob?.isActive == true || aiMusicActiveJob?.isActive == true) {
                            result.error("ENGINE_BUSY", "Another AI audio task is already running.", null)
                        } else {
                            val inputPath = call.argument<String>("inputPath").orEmpty()
                            val outputDir = call.argument<String>("outputDir").orEmpty()
                            val sampleRate = call.argument<Int>("sampleRate") ?: 48000
                            val channels = call.argument<Int>("channels") ?: 2
                            val selected = call.argument<List<String>>("selectedSources")?.toSet()
                                ?: setOf("vocals", "drums", "bass", "other")
                            stemActiveJob = aiMusicScope.launch {
                                try {
                                    result.success(withContext(Dispatchers.IO) {
                                        stemEngine().separate(inputPath, outputDir, sampleRate, channels, selected)
                                    })
                                } catch (error: CancellationException) {
                                    stemEngine().cancel()
                                    result.error("CANCELLED", "Stem separation was cancelled.", null)
                                } catch (error: Throwable) {
                                    result.error("STEM_SEPARATION_FAILED", error.message, null)
                                } finally { stemActiveJob = null }
                            }
                        }
                    }
                    "cancelStemSeparation" -> {
                        stemEngine().cancel()
                        stemActiveJob?.cancel()
                        result.success(true)
                    }
                    "loadRvcModels" -> {
                        if (rvcActiveJob?.isActive == true || stemActiveJob?.isActive == true || aiMusicActiveJob?.isActive == true) {
                            result.error("ENGINE_BUSY", "Another AI audio task is already running.", null)
                        } else {
                            val synthPath = call.argument<String>("synthPath").orEmpty()
                            val hubertPath = call.argument<String>("hubertPath").orEmpty()
                            val rmvpePath = call.argument<String>("rmvpePath")
                            rvcActiveJob = aiMusicScope.launch {
                                try {
                                    result.success(withContext(Dispatchers.IO) {
                                        rvcEngine().loadModels(synthPath, hubertPath, rmvpePath)
                                    })
                                } catch (error: CancellationException) {
                                    result.error("CANCELLED", "RVC model loading was cancelled.", null)
                                } catch (error: Throwable) {
                                    result.error("RVC_MODEL_LOAD_FAILED", error.message, null)
                                } finally { rvcActiveJob = null }
                            }
                        }
                    }
                    "convertRvcVoice" -> {
                        if (rvcActiveJob?.isActive == true || stemActiveJob?.isActive == true || aiMusicActiveJob?.isActive == true) {
                            result.error("ENGINE_BUSY", "Another AI audio task is already running.", null)
                        } else {
                            val inputPath = call.argument<String>("inputPath").orEmpty()
                            val outputPath = call.argument<String>("outputPath").orEmpty()
                            val pitchShift = call.argument<Int>("pitchShift") ?: 0
                            val speakerId = call.argument<Number>("speakerId")?.toLong() ?: 0L
                            rvcActiveJob = aiMusicScope.launch {
                                try {
                                    result.success(withContext(Dispatchers.IO) {
                                        rvcEngine().convert(inputPath, outputPath, pitchShift, speakerId)
                                    })
                                } catch (error: CancellationException) {
                                    result.error("CANCELLED", "RVC voice conversion was cancelled.", null)
                                } catch (error: Throwable) {
                                    result.error("RVC_CONVERSION_FAILED", error.message, null)
                                } finally {
                                    rvcEngine().close()
                                    rvcActiveJob = null
                                }
                            }
                        }
                    }
                    "cancelRvcConversion" -> {
                        rvcEngine().cancel()
                        rvcActiveJob?.cancel()
                        result.success(true)
                    }
                    "cancel" -> {
                        aiMusicActiveJob?.cancel()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        // Content ID has its own decode bridge. The implementation uses Android MediaCodec
        // directly and does not call Studio services, models, or storage.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "my_finance/content_id_audio")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "decodeAudioFile" -> {
                        val path = call.argument<String>("path").orEmpty()
                        contentIdScope.launch {
                            try {
                                result.success(withContext(Dispatchers.IO) { decodeAudioFile(path) })
                            } catch (error: Throwable) {
                                result.error("CONTENT_ID_DECODE_FAILED", error.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "my_finance/content_id_polyphonic")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "transcribe" -> {
                        if (contentIdTranscriptionJob?.isActive == true) {
                            result.error("ENGINE_BUSY", "Content ID polyphonic transcription is already running.", null)
                        } else {
                            val pcmPath = call.argument<String>("pcmPath").orEmpty()
                            val modelPath = call.argument<String>("modelPath").orEmpty()
                            contentIdTranscriptionJob = contentIdScope.launch {
                                try {
                                    val events = withContext(Dispatchers.IO) {
                                        contentIdPolyphonicTranscriber.transcribe(pcmPath, modelPath)
                                    }
                                    result.success(events)
                                } catch (error: CancellationException) {
                                    result.error("CANCELLED", "Polyphonic transcription was cancelled.", null)
                                } catch (error: Throwable) {
                                    result.error("POLYPHONIC_TRANSCRIPTION_FAILED", error.message, null)
                                } finally {
                                    contentIdTranscriptionJob = null
                                }
                            }
                        }
                    }
                    "cancel" -> {
                        contentIdPolyphonicTranscriber.cancel()
                        contentIdTranscriptionJob?.cancel()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        // Remove abandoned native PCM scratch files left by process termination,
        // but never delete files belonging to an active decoder in this process.
        cacheDir.listFiles()?.filter { it.name.startsWith("studio_pcm_") && it.name.endsWith(".pcm") }?.forEach { file ->
            val token = file.name.removePrefix("studio_pcm_").removeSuffix(".pcm")
            if (!decodeCancellation.containsKey(token) && !activePcmFiles.contains(file.absolutePath)) file.delete()
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "getCountrySignals" -> try {
                    val telephony = getSystemService(TELEPHONY_SERVICE) as TelephonyManager
                    result.success(mapOf(
                        "networkCountry" to telephony.networkCountryIso.orEmpty().uppercase(Locale.ROOT),
                        "simCountry" to telephony.simCountryIso.orEmpty().uppercase(Locale.ROOT),
                        "localeCountry" to Locale.getDefault().country.orEmpty().uppercase(Locale.ROOT),
                        "timeZone" to TimeZone.getDefault().id
                    ))
                } catch (error: Exception) {
                    result.success(mapOf(
                        "localeCountry" to Locale.getDefault().country.orEmpty().uppercase(Locale.ROOT),
                        "timeZone" to TimeZone.getDefault().id
                    ))
                }
                "getStorageInfo" -> try {
                    val stats = StatFs(filesDir.absolutePath)
                    result.success(mapOf("totalBytes" to stats.totalBytes, "freeBytes" to stats.availableBytes))
                } catch (error: Exception) {
                    result.error("STORAGE_UNAVAILABLE", "Device storage information is unavailable.", null)
                }
                "playPattern" -> {
                    val steps = call.argument<List<Map<String, Any>>>("pattern").orEmpty().take(8)
                    val volume = (call.argument<Number>("volume")?.toDouble() ?: 0.5).coerceIn(0.0, 1.0)
                    Thread {
                        steps.forEach { step ->
                            val frequency = ((step["frequency"] as? Number)?.toInt() ?: 880).coerceIn(180, 1800)
                            val duration = ((step["durationMs"] as? Number)?.toInt() ?: 90).coerceIn(40, 500)
                            val waveform = step["waveform"]?.toString() ?: "soft"
                            playTone(frequency, duration, volume, waveform)
                            Thread.sleep(35)
                        }
                    }.start()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "my_finance/studio_audio")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "decodeAudioFile" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "An audio file path is required.", null)
                        } else {
                            Thread {
                                try {
                                    val decoded = decodeAudioFile(path)
                                    runOnUiThread { result.success(decoded) }
                                } catch (error: Exception) {
                                    runOnUiThread {
                                        result.error("AUDIO_DECODE_FAILED", error.message ?: "Audio decoding failed.", null)
                                    }
                                }
                            }.start()
                        }
                    }
                    "decodeAudioFileToPcmFile" -> {
                        val path = call.argument<String>("path")
                        val token = call.argument<String>("token")
                        if (path.isNullOrBlank() || token.isNullOrBlank() || !token.matches(Regex("[A-Za-z0-9_-]{1,80}"))) {
                            result.error("INVALID_REQUEST", "An audio path and safe decode token are required.", null)
                        } else {
                            val cancelled = AtomicBoolean(false)
                            decodeCancellation[token] = cancelled
                            Thread {
                                try {
                                    val decoded = decodeAudioFileToPcmFile(path, token, cancelled)
                                    runOnUiThread { result.success(decoded) }
                                } catch (error: Exception) {
                                    runOnUiThread {
                                        result.error("AUDIO_DECODE_FAILED", error.message ?: "Audio decoding failed.", null)
                                    }
                                } finally {
                                    decodeCancellation.remove(token)
                                }
                            }.start()
                        }
                    }
                    "cancelDecode" -> {
                        val token = call.argument<String>("token")
                        result.success(token != null && decodeCancellation[token]?.compareAndSet(false, true) == true)
                    }
                    "releasePcmFile" -> {
                        val path = call.argument<String>("path")
                        result.success(path != null && releasePcmFile(path))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Uses Android's installed MediaCodec decoders (AAC in M4A/ADTS and FLAC
     * where the device exposes a decoder). Encoded input is read incrementally
     * by MediaExtractor; only decoded PCM is returned to Flutter.
     */
    /// Decodes to a private temporary PCM file, keeping large decoded samples
    /// off the heap. The Dart stream decoder deletes the file after consumption.
    private fun decodeAudioFileToPcmFile(path: String, token: String, cancelled: AtomicBoolean): Map<String, Any> {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        val outputFile = File(cacheDir, "studio_pcm_$token.pcm")
        try {
            extractor.setDataSource(path)
            var audioTrack = -1
            var audioFormat: MediaFormat? = null
            for (index in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(index)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    audioTrack = index
                    audioFormat = format
                    break
                }
            }
            if (audioTrack < 0) throw IllegalArgumentException("No decodable audio track was found.")
            val sourceFormat = audioFormat ?: throw IllegalArgumentException("No decodable audio track was found.")
            extractor.selectTrack(audioTrack)
            val mime = sourceFormat.getString(MediaFormat.KEY_MIME) ?: throw IllegalArgumentException("Audio codec is unavailable.")
            val decoder = MediaCodec.createDecoderByType(mime)
            codec = decoder
            decoder.configure(sourceFormat, null, null, 0)
            decoder.start()
            var inputFinished = false
            var outputFinished = false
            var sampleRate = sourceFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = sourceFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            var totalPcmBytes = 0L
            val maxDecodedPcmBytes = 256L * 1024L * 1024L
            val info = MediaCodec.BufferInfo()
            FileOutputStream(outputFile, false).use { output ->
                while (!outputFinished) {
                    if (cancelled.get()) throw java.util.concurrent.CancellationException("Audio decode cancelled.")
                    if (!inputFinished) {
                        val inputIndex = decoder.dequeueInputBuffer(1000)
                        if (inputIndex >= 0) {
                            val inputBuffer = decoder.getInputBuffer(inputIndex) ?: throw IllegalStateException("Audio decoder input buffer is unavailable.")
                            val size = extractor.readSampleData(inputBuffer, 0)
                            if (size < 0) {
                                codec.queueInputBuffer(inputIndex, 0, 0, 0L, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                inputFinished = true
                            } else {
                                codec.queueInputBuffer(inputIndex, 0, size, extractor.sampleTime, 0)
                                extractor.advance()
                            }
                        }
                    }
                    when (val outputIndex = decoder.dequeueOutputBuffer(info, 1000)) {
                        MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                            val decodedFormat = decoder.outputFormat
                            sampleRate = decodedFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                            channels = decodedFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                            val encoding = if (decodedFormat.containsKey(MediaFormat.KEY_PCM_ENCODING))
                                decodedFormat.getInteger(MediaFormat.KEY_PCM_ENCODING)
                            else android.media.AudioFormat.ENCODING_PCM_16BIT
                            if (encoding != android.media.AudioFormat.ENCODING_PCM_16BIT) {
                                throw IllegalArgumentException("Device decoder returned an unsupported PCM format.")
                            }
                        }
                        MediaCodec.INFO_TRY_AGAIN_LATER -> Unit
                        else -> if (outputIndex >= 0) {
                            val buffer = decoder.getOutputBuffer(outputIndex)
                            if (buffer != null && info.size > 0) {
                                val chunk = buffer.duplicate().order(ByteOrder.LITTLE_ENDIAN)
                                chunk.position(info.offset)
                                chunk.limit(info.offset + info.size)
                                val bytes = ByteArray(chunk.remaining())
                                chunk.get(bytes)
                                if (totalPcmBytes + bytes.size > maxDecodedPcmBytes) {
                                    throw IllegalArgumentException("Decoded audio exceeds the 256 MB processing limit.")
                                }
                                output.write(bytes)
                                totalPcmBytes += bytes.size
                            }
                            decoder.releaseOutputBuffer(outputIndex, false)
                            if ((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) outputFinished = true
                        }
                    }
                }
            }
            if (cancelled.get()) throw java.util.concurrent.CancellationException("Audio decode cancelled.")
            if (totalPcmBytes == 0L || sampleRate <= 0 || channels <= 0 || totalPcmBytes % (channels * 2) != 0L) {
                throw IllegalArgumentException("Audio track contains no decoded PCM samples.")
            }
            activePcmFiles.add(outputFile.absolutePath)
            return mapOf(
                "path" to outputFile.absolutePath,
                "sampleRate" to sampleRate,
                "channels" to channels,
                "frameCount" to totalPcmBytes / (channels * 2)
            )
        } catch (error: Exception) {
            activePcmFiles.remove(outputFile.absolutePath)
            if (outputFile.exists()) outputFile.delete()
            throw error
        } finally {
            try { codec?.stop() } catch (_: Exception) {}
            codec?.release()
            extractor.release()
        }
    }

    private fun releasePcmFile(path: String): Boolean {
        val file = File(path)
        val cachePath = cacheDir.canonicalPath
        val filePath = file.canonicalPath
        if (!filePath.startsWith(cachePath + File.separator) ||
            !file.name.startsWith("studio_pcm_") || !file.name.endsWith(".pcm")) return false
        val wasActive = activePcmFiles.remove(file.absolutePath)
        if (file.exists()) file.delete()
        return wasActive
    }

    private fun decodeAudioFile(path: String): Map<String, Any> {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(path)
            var audioTrack = -1
            var audioFormat: MediaFormat? = null
            for (index in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(index)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    audioTrack = index
                    audioFormat = format
                    break
                }
            }
            if (audioTrack < 0 || audioFormat == null) {
                throw IllegalArgumentException("No decodable audio track was found.")
            }
            extractor.selectTrack(audioTrack)
            val mime = audioFormat.getString(MediaFormat.KEY_MIME)
                ?: throw IllegalArgumentException("Audio codec is unavailable.")
            codec = MediaCodec.createDecoderByType(mime)
            codec.configure(audioFormat, null, null, 0)
            codec.start()

            val output = ByteArrayOutputStream()
            val maxDecodedPcmBytes = 256 * 1024 * 1024
            val info = MediaCodec.BufferInfo()
            var inputFinished = false
            var outputFinished = false
            var sampleRate = audioFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = audioFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            while (!outputFinished) {
                if (!inputFinished) {
                    val inputIndex = codec.dequeueInputBuffer(10000)
                    if (inputIndex >= 0) {
                        val inputBuffer = codec.getInputBuffer(inputIndex)
                            ?: throw IllegalStateException("Audio decoder input buffer is unavailable.")
                        val size = extractor.readSampleData(inputBuffer, 0)
                        if (size < 0) {
                            codec.queueInputBuffer(inputIndex, 0, 0, 0L, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputFinished = true
                        } else {
                            codec.queueInputBuffer(inputIndex, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }

                when (val outputIndex = codec.dequeueOutputBuffer(info, 10000)) {
                    MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        val decodedFormat = codec.outputFormat
                        sampleRate = decodedFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        channels = decodedFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        val encoding = if (decodedFormat.containsKey(MediaFormat.KEY_PCM_ENCODING))
                            decodedFormat.getInteger(MediaFormat.KEY_PCM_ENCODING)
                        else android.media.AudioFormat.ENCODING_PCM_16BIT
                        if (encoding != android.media.AudioFormat.ENCODING_PCM_16BIT) {
                            throw IllegalArgumentException("Device decoder returned an unsupported PCM format.")
                        }
                    }
                    MediaCodec.INFO_TRY_AGAIN_LATER -> Unit
                    else -> if (outputIndex >= 0) {
                        val buffer = codec.getOutputBuffer(outputIndex)
                        if (buffer != null && info.size > 0) {
                            val chunk = buffer.duplicate().order(ByteOrder.LITTLE_ENDIAN)
                            chunk.position(info.offset)
                            chunk.limit(info.offset + info.size)
                            val bytes = ByteArray(chunk.remaining())
                            if (output.size().toLong() + bytes.size > maxDecodedPcmBytes) {
                                throw IllegalArgumentException("Decoded audio exceeds the 256 MB processing limit.")
                            }
                            chunk.get(bytes)
                            output.write(bytes)
                        }
                        codec.releaseOutputBuffer(outputIndex, false)
                        if ((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            outputFinished = true
                        }
                    }
                }
            }
            val pcm = output.toByteArray()
            if (pcm.isEmpty() || sampleRate <= 0 || channels <= 0) {
                throw IllegalArgumentException("Audio track contains no decoded PCM samples.")
            }
            return mapOf("pcm16" to pcm, "sampleRate" to sampleRate, "channels" to channels)
        } finally {
            try { codec?.stop() } catch (_: Exception) {}
            codec?.release()
            extractor.release()
        }
    }

    private fun playTone(frequency: Int, durationMs: Int, volume: Double, waveform: String) {
        val sampleRate = 22050
        val count = sampleRate * durationMs / 1000
        val samples = ShortArray(count)
        for (i in samples.indices) {
            val envelope = minOf(1.0, i / 180.0, (count - i) / 300.0).coerceAtLeast(0.0)
            val phase = 2.0 * PI * frequency * i / sampleRate
            val fundamental = sin(phase)
            val wave = when (waveform) {
                "bell" -> fundamental * 0.72 + sin(phase * 2.01) * 0.20 + sin(phase * 3.97) * 0.08
                "pluck" -> fundamental * 0.78 + sin(phase * 2.0) * 0.22
                "bright" -> fundamental * 0.62 + sin(phase * 2.0) * 0.27 + sin(phase * 3.0) * 0.11
                "warm" -> fundamental * 0.84 + sin(phase * 1.5) * 0.16
                else -> fundamental
            }
            samples[i] = (wave * envelope * volume * Short.MAX_VALUE * 0.32).toInt().toShort()
        }
        val track = AudioTrack.Builder()
            .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .setSampleRate(sampleRate).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
            .setBufferSizeInBytes(samples.size * 2).setTransferMode(AudioTrack.MODE_STATIC).build()
        try {
            track.write(samples, 0, samples.size)
            track.play()
            Thread.sleep(durationMs.toLong() + 30)
        } finally {
            track.release()
        }
    }
    override fun onDestroy() {
        demucsManager?.let { runCatching { it.cancel() } }
        contentIdPolyphonicTranscriber.cancel()
        contentIdTranscriptionJob?.cancel()
        contentIdScope.cancel()
        rvcActiveJob?.cancel()
        stemActiveJob?.cancel()
        aiMusicActiveJob?.cancel()
        runCatching { rvcVoiceEngine?.close() }
        aiMusicScope.launch(Dispatchers.IO) {
            try { aiMusicNativeEngine?.close() } catch (_: Throwable) {}
            aiMusicScope.cancel()
        }
        super.onDestroy()
    }

}

package com.example.my_finance

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import android.os.StatFs
import android.os.Environment
import android.system.Os
import io.tether.qvac.sdk.QvacClient
import io.tether.qvac.sdk.QvacProgressEvent
import io.tether.qvac.sdk.QvacMessage
import io.tether.qvac.sdk.QvacCompletionOptions
import io.tether.qvac.sdk.QvacGenerationOptions
import io.tether.qvac.sdk.completion
import io.tether.qvac.sdk.run
import io.tether.qvac.sdk.barekit.AndroidServiceTransport
import io.tether.qvac.sdk.generated.Models
import io.tether.qvac.sdk.generated.ModelConstant
import io.tether.qvac.sdk.generated.schema.AssessModelFitRequest
import io.tether.qvac.sdk.generated.schema.AssessModelFitRequestModelsItem
import io.tether.qvac.sdk.generated.schema.AssessModelFitRequestModelsItemModelSrc
import io.tether.qvac.sdk.generated.schema.AssessModelFitRequestModelsItemModelSrc1E6973DC
import io.tether.qvac.sdk.generated.schema.AssessModelFitRequestModelsItemModelType
import io.tether.qvac.sdk.generated.schema.AudioGenStreamRequest
import io.tether.qvac.sdk.generated.schema.AudioGenStreamRequestReferenceAudio
import io.tether.qvac.sdk.generated.schema.AudioGenStreamRequestReferenceAudioFilePath
import io.tether.qvac.sdk.generated.schema.AudioGenStreamResponseProgress
import io.tether.qvac.sdk.generated.schema.DownloadAssetResponse
import io.tether.qvac.sdk.generated.schema.DiffusionStreamRequest
import io.tether.qvac.sdk.generated.schema.DiffusionStreamRequestSamplingMethod
import io.tether.qvac.sdk.generated.schema.LoadModelResponse
import io.tether.qvac.sdk.generated.schema.ModelProgressResponse
import io.tether.qvac.sdk.media
import io.tether.qvac.sdk.models
import io.tether.qvac.sdk.qvacRequestId
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Base64
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.put

/**
 * Phone-local ACE-Step adapter. The QVAC worker is hosted in its isolated
 * :qvac_worker Android process; no prompt, lyrics, model inference or audio
 * generation is sent to a remote service.
 */
internal class AiMusicNativeEngine(
    context: Context,
    private val onProgress: (Map<String, Any>) -> Unit,
) {
    private val appContext = context.applicationContext
    @Volatile private var connectedClient: QvacClient? = null
    private val clientMutex = Mutex()

    suspend fun deviceStatus(): Map<String, Any> {
        val manager = appContext.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memory = ActivityManager.MemoryInfo().also(manager::getMemoryInfo)
        val storage = StatFs(appContext.filesDir.absolutePath)
        val arm64 = Build.SUPPORTED_ABIS.any { it == "arm64-v8a" }
        val supportedAndroid = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
        val lowRamDevice = manager.isLowRamDevice || memory.totalMem < LOW_RAM_DEVICE_BYTES
        val vulkanAvailable = Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
            appContext.packageManager.hasSystemFeature("android.hardware.vulkan.level")
        val performanceTier = when {
            lowRamDevice -> "compatibility"
            memory.totalMem < BALANCED_RAM_DEVICE_BYTES -> "balanced"
            else -> "performance"
        }
        val useGpu = vulkanAvailable && !lowRamDevice
        val recommendedInferenceSteps = if (lowRamDevice) LOW_RAM_INFERENCE_STEPS else DEFAULT_INFERENCE_STEPS
        val recommendedMaxDurationSeconds = when (performanceTier) {
            "compatibility" -> 120
            "balanced" -> 240
            else -> 480
        }
        return mapOf(
            "supported" to (arm64 && supportedAndroid),
            "abi" to Build.SUPPORTED_ABIS.firstOrNull().orEmpty(),
            "androidApi" to Build.VERSION.SDK_INT,
            "totalRamBytes" to memory.totalMem,
            "availableRamBytes" to memory.availMem,
            "lowRamDevice" to lowRamDevice,
            "cpuCores" to Runtime.getRuntime().availableProcessors(),
            "vulkanAvailable" to vulkanAvailable,
            "gpuAcceleration" to useGpu,
            "performanceTier" to performanceTier,
            "recommendedInferenceSteps" to recommendedInferenceSteps,
            "recommendedMaxDurationSeconds" to recommendedMaxDurationSeconds,
            "performanceMessage" to when (performanceTier) {
                "compatibility" -> "Low-memory phone detected. Using the compatibility profile; close other apps before generation."
                "balanced" -> "Balanced profile selected for this phone's available memory."
                else -> "Performance profile selected for this phone."
            },
            "freeStorageBytes" to storage.availableBytes,
            "minimumFreeStorageBytes" to MINIMUM_FREE_STORAGE_BYTES,
            "storageReady" to (storage.availableBytes >= MINIMUM_FREE_STORAGE_BYTES),
            "engine" to "QVAC ACE-Step 1.5",
            "generationMode" to "on-device",
        )
    }

    suspend fun requiredModelsStatus(modelKey: String): Map<String, Any> {
        configurePersistentModelCache()
        val status = deviceStatus()
        val client = client()
        val (lyricsModel, lyricsFit) = selectLyricsModel(client, status)
        val requiredAssets = aceStepAssets(modelKey) + lyricsModel
        val statuses = requiredAssets.map { asset ->
            val info = client.models.info(asset.name).modelInfo
            val withinLimit = info.expectedSize.toDouble() >= 1.0 &&
                info.expectedSize.toDouble() < MAX_MODEL_ASSET_BYTES.toDouble()
            mapOf(
                "name" to asset.name,
                "cached" to (info.isCached && withinLimit),
                "expectedBytes" to info.expectedSize,
                "blocked" to !withinLimit,
            )
        }
        val missing = statuses.filter { it["cached"] != true }
        return mapOf(
            "ready" to missing.isEmpty(),
            "modelKey" to modelKey,
            "lyricsModel" to lyricsModel.name,
            "lyricsModelFit" to lyricsFit,
            "requiredCount" to statuses.size,
            "cachedCount" to statuses.size - missing.size,
            "missingModels" to missing.map { it["name"].toString() },
            "assets" to statuses,
        )
    }

    suspend fun prepareModel(modelKey: String): Map<String, Any> {
        configurePersistentModelCache()
        val status = deviceStatus()
        check(status["supported"] == true) {
            "On-device AI Music requires Android 10 or newer on an ARM64 phone."
        }
        check(status["storageReady"] == true) {
            "At least 5 GB of free phone storage is required before downloading the AI Music model."
        }
        requireMemoryHeadroom(status)
        requireModelVariantMemory(modelKey, status)
        val client = client()
        val fitVerdict = assessAceStepFit(client, modelKey, status)
        check(fitVerdict != "does-not-fit") {
            "ACE-Step $modelKey is too large for the available memory on this phone. No model files were downloaded. Close other apps or use a device with more RAM."
        }
        val (lyricsModel, lyricsFit) = selectLyricsModel(client, status)
        check(lyricsFit == "fits") {
            "QVAC could not confirm that either offline lyrics model fits in available memory. Song-model preparation was stopped safely."
        }
        val requiredAssets = aceStepAssets(modelKey) + lyricsModel
        var downloadedAssets = 0
        requiredAssets.forEachIndexed { index, asset ->
            onProgress(mapOf(
                "stage" to "checking_cache",
                "percent" to (index * 70 / requiredAssets.size),
                "message" to "Checking ${asset.name} on this phone...",
            ))
            if (ensureCatalogAsset(client, asset)) downloadedAssets++
        }
        val modelId = loadAceStep(client, status, modelKey)
        try {
            onProgress(mapOf("stage" to "model_cached", "percent" to 80, "message" to "Song model is ready. Preparing offline lyrics..."))
        } finally {
            client.models.unload(modelId, clearStorage = false)
        }
        val lyricsModelId = loadLyricsModel(client, lyricsModel)
        try {
            onProgress(mapOf("stage" to "ready", "percent" to 100, "message" to "AI Music song and lyrics models are ready on this phone."))
        } finally {
            client.models.unload(lyricsModelId, clearStorage = false)
        }
        return mapOf(
            "ready" to true,
            "engine" to "QVAC ACE-Step 1.5 + ${lyricsModel.name}",
            "songModelFit" to fitVerdict,
            "lyricsModelFit" to lyricsFit,
            "offlineReady" to true,
            "newlyDownloadedAssets" to downloadedAssets,
            "existingAssetsRedownloaded" to 0,
            "existingAssetsReplaced" to 0,
            "blockedLargeModels" to true,
        )
    }

    suspend fun generate(
        caption: String,
        lyrics: String,
        durationSeconds: Int,
        instrumental: Boolean,
        vocalLanguage: String,
        modelKey: String,
        referenceAudioPath: String? = null,
        recoveryJobId: String? = null,
        segments: List<Map<String, Any?>> = emptyList(),
    ): Map<String, Any> {
        require(caption.isNotBlank()) { "Add a song description before generation." }
        require(instrumental || lyrics.isNotBlank()) {
            "Add your own lyrics or use AI Lyrics before generating a vocal song."
        }
        require(durationSeconds in 15..480) { "Song duration must be between 15 seconds and 8 minutes." }
        if (referenceAudioPath != null) {
            val reference = File(referenceAudioPath)
            require(reference.isFile && reference.length() > 0L) {
                "The selected voice reference audio is missing or empty."
            }
            require(reference.extension.lowercase() in setOf("wav", "mp3", "m4a", "flac", "aac", "ogg")) {
                "Voice reference must be WAV, MP3, M4A, FLAC, AAC or OGG."
            }
        }
        configurePersistentModelCache()
        val status = deviceStatus()
        check(status["supported"] == true) {
            "On-device AI Music requires Android 10 or newer on an ARM64 phone."
        }
        check(status["storageReady"] == true) {
            "At least 5 GB of free phone storage is required for AI Music generation."
        }
        requireMemoryHeadroom(status)
        requireModelVariantMemory(modelKey, status)

        val client = client()
        val fitVerdict = assessAceStepFit(client, modelKey, status)
        check(fitVerdict != "does-not-fit") {
            "ACE-Step $modelKey does not fit the available memory on this phone. No model download was started."
        }
        // Enforce the same per-asset size ceiling on the direct Generate path,
        // not only on the explicit Get AI models preparation path.
        val requiredAssets = aceStepAssets(modelKey)
        requiredAssets.forEachIndexed { index, asset ->
            onProgress(mapOf(
                "stage" to "checking_cache",
                "percent" to (index * 20 / requiredAssets.size),
                "message" to "Checking approved model asset ${asset.name}...",
            ))
            ensureCatalogAsset(client, asset)
        }
        val modelId = loadAceStep(client, status, modelKey)
        try {
            if (segments.isNotEmpty()) {
                val recoveryId = recoveryJobId ?: error("Resumable generation job ID is missing.")
                require(recoveryId.matches(Regex("[A-Za-z0-9_-]{1,120}"))) {
                    "Invalid resumable generation job ID."
                }
                val recoveryDirectory = File(appContext.filesDir, "ai_music/recovery/$recoveryId")
                check(recoveryDirectory.exists() || recoveryDirectory.mkdirs()) {
                    "Could not create the song recovery folder."
                }
                val generatedSegments = mutableListOf<String>()
                var totalDurationMs = 0L
                segments.forEachIndexed { segmentIndex, segment ->
                    kotlinx.coroutines.currentCoroutineContext().ensureActive()
                    val index = (segment["index"] as? Number)?.toInt() ?: segmentIndex
                    val segmentDuration = (segment["durationSeconds"] as? Number)?.toInt()
                        ?: error("Segment $index has no duration.")
                    require(segmentDuration in 15..120) { "Recovery segment duration must be 15 to 120 seconds." }
                    val segmentCaption = segment["caption"] as? String ?: caption
                    val segmentLyrics = segment["lyrics"] as? String ?: lyrics
                    require(segmentCaption.isNotBlank() && (instrumental || segmentLyrics.isNotBlank())) {
                        "Recovery segment $index has incomplete song instructions."
                    }
                    val fileName = "segment_" + index.toString().padStart(3, '0') + ".wav"
                    val target = File(recoveryDirectory, fileName)
                    if (target.isFile && target.length() > 44L &&
                        target.inputStream().use { input ->
                            val header = ByteArray(4)
                            input.read(header) == 4 && String(header, Charsets.US_ASCII) == "RIFF"
                        }) {
                        generatedSegments.add(target.absolutePath)
                        totalDurationMs += segmentDuration * 1000L
                        onProgress(mapOf(
                            "stage" to "generation_segment",
                            "percent" to ((segmentIndex + 1) * 100 / segments.size),
                            "segmentIndex" to segmentIndex,
                            "segmentCount" to segments.size,
                            "message" to "Recovered completed song section ${segmentIndex + 1}/${segments.size}.",
                        ))
                        return@forEachIndexed
                    }
                    if (target.exists()) target.delete()
                    val temporary = File(recoveryDirectory, "$fileName.part")
                    if (temporary.exists()) temporary.delete()
                    val requestId = qvacRequestId()
                    val run = client.media.audio(
                        AudioGenStreamRequest(
                            modelId = modelId,
                            requestId = requestId,
                            caption = segmentCaption,
                            lyrics = if (instrumental || segmentLyrics.isBlank()) "[Instrumental]" else segmentLyrics,
                            vocalLanguage = vocalLanguage,
                            referenceAudio = referenceAudioPath?.let { path ->
                                AudioGenStreamRequestReferenceAudio.FilePath(
                                    AudioGenStreamRequestReferenceAudioFilePath(value = path),
                                )
                            },
                            seed = System.currentTimeMillis() + segmentIndex,
                            duration = segmentDuration.toDouble(),
                        ),
                    )
                    var sampleRate: Long? = null
                    var channels: Long? = null
                    var bitsPerSample: Long? = null
                    run.events.collect { event ->
                        event.progress?.let { progress ->
                            val localPercent = if (progress.total > 0) {
                                (progress.step * 100.0 / progress.total).coerceIn(0.0, 100.0)
                            } else 0.0
                            val overall = ((segmentIndex + localPercent / 100.0) * 100.0 / segments.size)
                                .toInt().coerceIn(0, 100)
                            onProgress(mapOf(
                                "stage" to "generation_segment",
                                "percent" to overall,
                                "segmentIndex" to segmentIndex,
                                "segmentCount" to segments.size,
                                "message" to "Generating song section ${segmentIndex + 1}/${segments.size} · ${progress.stage} · ${progress.step}/${progress.total}",
                            ))
                        }
                        if (event.data != null) {
                            sampleRate = event.sampleRate
                            channels = event.channels
                            bitsPerSample = event.bitsPerSample
                        }
                    }
                    val result = run.final.await()
                    check(result.stopReason != "cancelled") { "Song generation was cancelled." }
                    val rate = sampleRate ?: error("The engine did not report a sample rate for section ${segmentIndex + 1}.")
                    val channelCount = channels ?: error("The engine did not report channels for section ${segmentIndex + 1}.")
                    val bits = bitsPerSample ?: error("The engine did not report sample width for section ${segmentIndex + 1}.")
                    check(bits == 16L && channelCount > 0L && result.data.isNotEmpty()) {
                        "The engine returned an unsupported or empty section audio stream."
                    }
                    val pcmBytes = writePcm16WavChunks(temporary, result.data, rate.toInt(), channelCount.toInt())
                    val actualDurationMs = pcmBytes * 1000L / (rate * channelCount * (bits / 8L))
                    check(temporary.isFile && temporary.length() > 44L) {
                        "Generated song section ${segmentIndex + 1} was not saved correctly."
                    }
                    check(temporary.renameTo(target)) {
                        "Could not checkpoint completed song section ${segmentIndex + 1}."
                    }
                    generatedSegments.add(target.absolutePath)
                    totalDurationMs += actualDurationMs
                }
                onProgress(mapOf(
                    "stage" to "complete",
                    "percent" to 100,
                    "message" to "All song sections are saved and ready to assemble.",
                ))
                return mapOf(
                    "segments" to generatedSegments,
                    "recoveryJobId" to recoveryId,
                    "durationMs" to totalDurationMs,
                    "engine" to "QVAC ACE-Step 1.5",
                    "offline" to true,
                    "performanceTier" to (status["performanceTier"] ?: "balanced"),
                    "gpuAcceleration" to (status["gpuAcceleration"] ?: false),
                    "inferenceSteps" to (status["recommendedInferenceSteps"] ?: DEFAULT_INFERENCE_STEPS),
                    "recommendedMaxDurationSeconds" to (status["recommendedMaxDurationSeconds"] ?: 240),
                    "modelFit" to fitVerdict,
                )
            }
            val requestId = qvacRequestId()
            val run = client.media.audio(
                AudioGenStreamRequest(
                    modelId = modelId,
                    requestId = requestId,
                    caption = caption,
                    lyrics = if (instrumental || lyrics.isBlank()) "[Instrumental]" else lyrics,
                    vocalLanguage = vocalLanguage,
                    referenceAudio = referenceAudioPath?.let { path ->
                        AudioGenStreamRequestReferenceAudio.FilePath(
                            AudioGenStreamRequestReferenceAudioFilePath(value = path),
                        )
                    },
                    seed = System.currentTimeMillis(),
                    duration = durationSeconds.toDouble(),
                ),
            )
            var sampleRate: Long? = null
            var channels: Long? = null
            var bitsPerSample: Long? = null
            run.events.collect { event ->
                event.progress?.let(::publishGenerationProgress)
                if (event.data != null) {
                    sampleRate = event.sampleRate
                    channels = event.channels
                    bitsPerSample = event.bitsPerSample
                }
            }
            val result = run.final.await()
            check(result.stopReason != "cancelled") { "Song generation was cancelled." }
            val rate = sampleRate ?: error("The engine did not report an audio sample rate.")
            val channelCount = channels ?: error("The engine did not report an audio channel count.")
            val bits = bitsPerSample ?: error("The engine did not report the audio sample width.")
            check(bits == 16L && channelCount > 0L && result.data.isNotEmpty()) {
                "The engine returned an unsupported or empty PCM audio stream."
            }

            val outputDirectory = File(appContext.filesDir, "ai_music/generated")
            check(outputDirectory.exists() || outputDirectory.mkdirs()) { "Could not create the local AI Music output folder." }
            val output = File(outputDirectory, "ai_music_${System.currentTimeMillis()}.wav")
            val pcmBytes = writePcm16WavChunks(output, result.data, rate.toInt(), channelCount.toInt())
            val actualDurationMs = pcmBytes * 1000L / (rate * channelCount * (bits / 8L))
            onProgress(mapOf("stage" to "complete", "percent" to 100, "message" to "Song generated on this phone."))
            return mapOf(
                "path" to output.absolutePath,
                "fileName" to output.name,
                "sampleRate" to rate,
                "channels" to channelCount,
                "durationMs" to actualDurationMs,
                "durationSeconds" to actualDurationMs / 1000L,
                "engine" to "QVAC ACE-Step 1.5",
                "offline" to true,
                "performanceTier" to (status["performanceTier"] ?: "balanced"),
                "gpuAcceleration" to (status["gpuAcceleration"] ?: false),
                "inferenceSteps" to (status["recommendedInferenceSteps"] ?: DEFAULT_INFERENCE_STEPS),
                "recommendedMaxDurationSeconds" to (status["recommendedMaxDurationSeconds"] ?: 240),
                "modelFit" to fitVerdict,
            )
        } finally {
            client.models.unload(modelId)
        }
    }

    /**
     * Generate a 512x512 artwork image entirely on-device. The diffusion model
     * is stored by QVAC in the same persistent AIModels cache as AI Music.
     */
    suspend fun generateArtwork(prompt: String, referenceImagePath: String? = null): Map<String, Any> {
        require(prompt.isNotBlank()) { "Describe the artwork before generating." }
        configurePersistentModelCache()
        val status = deviceStatus()
        check(status["supported"] == true) {
            "On-device image generation requires Android 10 or newer on an ARM64 phone."
        }
        val availableRam = (status["availableRamBytes"] as? Number)?.toLong() ?: 0L
        check(availableRam >= MINIMUM_IMAGE_GENERATION_RAM_BYTES) {
            "Image generation needs at least 2 GB of free RAM. Close other apps and try again."
        }
        val freeStorage = (status["freeStorageBytes"] as? Number)?.toLong() ?: 0L
        check(freeStorage >= MINIMUM_IMAGE_GENERATION_STORAGE_BYTES) {
            "At least 1.5 GB of free phone storage is required for the image model."
        }

        val client = client()
        val workerMemory = deviceStatus()
        val workerAvailableRam = (workerMemory["availableRamBytes"] as? Number)?.toLong() ?: 0L
        check(workerAvailableRam >= MINIMUM_IMAGE_GENERATION_RAM_BYTES) {
            "The AI worker needs more free memory before loading the image model. Close other apps and retry."
        }
        val model = Models.SD_V2_1_1B_Q4_0
        val modelInfo = client.models.info(model.name).modelInfo
        check(modelInfo.expectedSize.toDouble() in 1.0..MAX_IMAGE_MODEL_BYTES.toDouble()) {
            "The image model is larger than the approved on-device download limit."
        }

        onProgress(mapOf(
            "stage" to "image_model",
            "percent" to 0,
            "message" to "Preparing the on-device artwork model...",
        ))
        var loaded: LoadModelResponse? = null
        client.models.loadWithProgress(
            model.src,
            model.engine,
            model.name,
            modelConfig = kotlinx.serialization.json.buildJsonObject {
                put("device", "cpu")
                put("threads", minOf(4, Runtime.getRuntime().availableProcessors()).coerceAtLeast(1))
                put("prediction", "v")
            },
        ).collect { event ->
            when (event) {
                is QvacProgressEvent.Progress -> publishModelProgress(
                    event.value,
                    "image_model_download",
                    "Downloading artwork model",
                )
                is QvacProgressEvent.Result -> loaded = event.value
            }
        }
        val modelId = checkNotNull(loaded) {
            "The artwork model did not finish loading."
        }.modelId ?: error(loaded?.error ?: "The artwork model could not be loaded.")

        try {
            val referenceBase64 = referenceImagePath?.let { path ->
                val file = File(path)
                check(file.isFile && file.length() in 1..(20L * 1024L * 1024L)) {
                    "The selected reference image is missing or exceeds 20 MB."
                }
                Base64.getEncoder().encodeToString(file.readBytes())
            }
            onProgress(mapOf(
                "stage" to "image_generation",
                "percent" to 0,
                "message" to "Generating artwork on this phone...",
            ))
            val run = client.media.diffusion(
                DiffusionStreamRequest(
                    modelId = modelId,
                    prompt = prompt,
                    initImage = referenceBase64,
                    width = 512,
                    height = 512,
                    steps = 20,
                    cfgScale = 7.0,
                    samplingMethod = DiffusionStreamRequestSamplingMethod.EULER,
                    seed = (System.currentTimeMillis() % Int.MAX_VALUE).toLong(),
                ),
            )
            run.events.collect { event ->
                val step = event.step?.toDouble() ?: 0.0
                val total = event.totalSteps?.toDouble() ?: 1.0
                val percent = if (total > 0) (step * 100.0 / total).toInt().coerceIn(0, 100) else 0
                onProgress(mapOf(
                    "stage" to "image_generation",
                    "percent" to percent,
                    "message" to "Generating artwork · $percent%",
                ))
            }
            val response = run.final.await()
            val image = response.data.firstOrNull()
                ?: error("The image model returned an empty result.")
            val pngBytes = Base64.getDecoder().decode(image)
            check(pngBytes.size >= 8 &&
                pngBytes[0] == 0x89.toByte() &&
                pngBytes[1] == 0x50.toByte() &&
                pngBytes[2] == 0x4E.toByte() &&
                pngBytes[3] == 0x47.toByte()) {
                "The image model returned an invalid PNG."
            }
            onProgress(mapOf(
                "stage" to "complete",
                "percent" to 100,
                "message" to "Artwork generated successfully.",
            ))
            return mapOf(
                "pngBytes" to pngBytes,
                "width" to 512,
                "height" to 512,
                "model" to model.name,
                "offline" to true,
            )
        } finally {
            client.models.unload(modelId, clearStorage = false)
        }
    }

    /**
     * Read-only model-cache inventory. Model files are deliberately never
     * removed by this screen: users asked to keep downloaded models.
     */
    fun modelStorageStatus(): Map<String, Any> {
        val shared = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS),
            "MyFinance/AIModels",
        )
        val privateCache = File(appContext.filesDir, ".qvac/models")
        val directory = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
            Environment.isExternalStorageManager() && (shared.exists() || shared.mkdirs())) {
            shared
        } else {
            privateCache
        }
        val files = if (directory.exists() && directory.isDirectory) {
            directory.walkTopDown().filter { it.isFile }.toList()
        } else {
            emptyList()
        }
        val totalBytes = files.sumOf { it.length() }
        val stat = StatFs(directory.parentFile?.absolutePath ?: appContext.filesDir.absolutePath)
        return mapOf(
            "directory" to directory.absolutePath,
            "fileCount" to files.size,
            "totalBytes" to totalBytes,
            "cacheExists" to directory.exists(),
            "persistentSharedStorage" to (directory.absolutePath == shared.absolutePath),
            "availableBytes" to stat.availableBytes,
            "modelsPreserved" to true,
        )
    }

    suspend fun close() {
        val client = connectedClient
        connectedClient = null
        client?.close()
    }

    /**
     * QVAC uses <homeDir>/.qvac/models by default. Keep that SDK path stable,
     * but symlink it to shared Documents storage so app reinstalls retain models.
     */
    private fun configurePersistentModelCache() {
        // Prefer shared Documents storage when Android grants all-files access.
        // Some OEM Settings screens can show the toggle as enabled while the API
        // still reports false; never block model downloads on this special access.
        val qvacHome = File(appContext.filesDir, ".qvac")
        val cachePath = File(qvacHome, "models")
        check(qvacHome.exists() || qvacHome.mkdirs()) { "Could not prepare QVAC model cache." }

        val hasSharedStorageAccess = Build.VERSION.SDK_INT < Build.VERSION_CODES.R ||
            Environment.isExternalStorageManager()
        if (!hasSharedStorageAccess) {
            val linkTarget = runCatching { Os.readlink(cachePath.absolutePath) }.getOrNull()
            if (linkTarget != null) {
                check(cachePath.delete()) { "Could not reset the QVAC model cache link." }
            }
            check(cachePath.exists() || cachePath.mkdirs()) {
                "Could not create the private QVAC model cache."
            }
            return
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        val sharedModels = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS),
            "MyFinance/AIModels",
        )
        check(sharedModels.exists() || sharedModels.mkdirs()) {
            "Could not create Documents/MyFinance/AIModels. Check available shared storage."
        }

        val linkTarget = runCatching { Os.readlink(cachePath.absolutePath) }.getOrNull()
        if (linkTarget == sharedModels.absolutePath) return
        if (linkTarget != null) {
            check(cachePath.delete()) { "Could not replace the previous QVAC model cache link." }
        } else if (cachePath.exists()) {
            check(cachePath.isDirectory) { "QVAC model cache path is not a directory." }
            check(cachePath.copyRecursively(sharedModels, overwrite = true)) {
                "Could not preserve existing QVAC model files."
            }
            check(cachePath.deleteRecursively()) { "Could not relocate the existing QVAC model cache." }
        }
        Os.symlink(sharedModels.absolutePath, cachePath.absolutePath)
        check(cachePath.canonicalFile == sharedModels.canonicalFile) {
            "Persistent AI model folder could not be connected to QVAC."
        }
    }

    suspend fun generateLyrics(
        topic: String,
        language: String,
        genre: String,
        mood: String,
        vocalGender: String,
        durationSeconds: Int,
    ): Map<String, Any> {
        require(topic.isNotBlank()) { "Describe the song story or topic first." }
        var failureStage = "preparing model cache"
        try {
        failureStage = "preparing model cache"
        configurePersistentModelCache()
        failureStage = "checking device compatibility and memory"
        val status = deviceStatus()
        check(status["supported"] == true) {
            "On-device AI lyrics requires Android 10 or newer on an ARM64 phone."
        }
        check(status["storageReady"] == true) {
            "At least 5 GB of free phone storage is required for AI Music models."
        }
        failureStage = "checking available memory"
        requireMemoryHeadroom(status)
        onProgress(mapOf("stage" to "lyrics", "percent" to 0, "message" to "Checking the approved offline lyrics model..."))
        failureStage = "connecting to QVAC worker"
        val client = client()
        failureStage = "checking lyrics model memory fit"
        val (lyricsModel, lyricsFit) = selectLyricsModel(client, status)
        check(lyricsFit == "fits") {
            "Neither offline lyrics model is confirmed to fit the available memory on this phone."
        }
        // Keep both catalog variants intact. Download only the model selected
        // for this device; QVAC cache entries for the other variant are untouched.
        failureStage = "checking or downloading selected Qwen3 model asset"
        ensureCatalogAsset(client, lyricsModel)
        onProgress(mapOf("stage" to "lyrics", "percent" to 10, "message" to "Loading on-device lyrics writer..."))
        failureStage = "loading Qwen3 lyrics model"
        val modelId = loadLyricsModel(client, lyricsModel)
        try {
            onProgress(mapOf("stage" to "lyrics", "percent" to 20, "message" to "Writing song lyrics in $language..."))
            val system = """
                You are a professional multilingual songwriter. Write original, singable song lyrics.
                Output only the lyrics with clear section tags such as [Verse 1], [Pre-Chorus], [Chorus], [Verse 2], [Bridge], [Final Chorus], [Outro].
                Follow the requested language and its native script. Never translate the language into Hindi.
                For Saraiki, use natural Saraiki vocabulary, idiom, grammar and poetic phrasing; do not substitute wording from another language. Write Saraiki in Shahmukhi script, never Devanagari. Write Urdu in its native Perso-Arabic script.
                Keep lines concise and rhythmic, create a memorable chorus, avoid clichés and repeated filler.
                Do not imitate any named living artist or existing song.
            """.trimIndent()
            val prompt = """
                Write a complete original $genre song in $language.
                Story / topic: $topic
                Mood: $mood
                Vocal direction: $vocalGender
                Target song length: approximately $durationSeconds seconds.
                Make the chorus memorable and verses tell a coherent story. Return only structured lyrics.
            """.trimIndent()
            failureStage = "starting QVAC text completion"
            val run = client.completion.run(
                modelId = modelId,
                // QVAC completion history accepts user/assistant roles only; a system role is rejected as invalid null input.
                history = listOf(QvacMessage.user("$system\n\n$prompt")),
                options = QvacCompletionOptions(
                    generation = QvacGenerationOptions(
                        temperature = 0.85,
                        topP = 0.9,
                        predict = if ((status["lowRamDevice"] as? Boolean) == true) 600 else 900,
                    ),
                    stream = true,
                ),
            )
            var generatedTokens = 0
            failureStage = "streaming generated lyrics tokens"
            run.tokens.collect {
                generatedTokens++
                if (generatedTokens % 5 == 0) {
                    val percent = (20 + generatedTokens * 70 / 900).coerceIn(20, 90)
                    onProgress(mapOf(
                        "stage" to "lyrics_generation",
                        "percent" to percent,
                        "message" to "Writing lyrics with Qwen3: $percent% · $generatedTokens tokens",
                    ))
                }
            }
            failureStage = "waiting for final lyrics result"
            val final = run.final.await()
            val lyrics = final.text.trim()
            check(lyrics.length >= 80) { "Lyrics model returned an incomplete result. Please try again with a clearer song idea." }
            onProgress(mapOf("stage" to "lyrics_complete", "percent" to 100, "message" to "AI lyrics are ready. Review and edit them before generating the song."))
            return mapOf("lyrics" to lyrics, "model" to lyricsModel.name, "language" to language)
        } finally {
            failureStage = "unloading Qwen3 lyrics model"
            client.models.unload(modelId, clearStorage = false)
        }
        } catch (error: Throwable) {
            android.util.Log.e(
                "AiMusicNativeEngine",
                "AI lyrics failed at stage='$failureStage' (${error.javaClass.name}): ${error.message}",
                error,
            )
            if (error is kotlinx.coroutines.CancellationException) throw error
            throw IllegalStateException(
                "AI lyrics failed at stage '$failureStage' (${error.javaClass.simpleName}): ${error.message ?: "No error message"}",
                error,
            )
        }
    }

    private fun requireMemoryHeadroom(status: Map<String, Any>) {
        val availableBytes = (status["availableRamBytes"] as? Number)?.toLong() ?: 0L
        check(availableBytes >= MINIMUM_AVAILABLE_RAM_BYTES) {
            "Phone memory is currently low. Close other apps and try AI Music again."
        }
    }

    private suspend fun client(): QvacClient = clientMutex.withLock {
        val existing = connectedClient
        if (existing != null) {
            try {
                // The isolated :qvac_worker process can be killed independently
                // under Android memory pressure. Never reuse a stale RPC client.
                existing.heartbeat()
                return@withLock existing
            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                connectedClient = null
                try {
                    existing.close()
                } catch (_: Exception) {
                    // The worker may already have exited; continue with a fresh transport.
                }
            }
        }

        val fresh = QvacClient(AndroidServiceTransport.connect(appContext))
        try {
            // QVAC's Android connection example uses heartbeat to verify the worker.
            fresh.heartbeat()
            connectedClient = fresh
            fresh
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            try { fresh.close() } catch (_: Exception) {}
            throw cancelled
        } catch (error: Exception) {
            try { fresh.close() } catch (_: Exception) {}
            throw IllegalStateException(
                "QVAC worker could not start or reconnect. Close other apps and retry AI Music.",
                error,
            )
        }
    }

    private fun requireModelVariantMemory(modelKey: String, status: Map<String, Any>) {
        val totalRam = (status["totalRamBytes"] as? Number)?.toLong() ?: 0L
        val availableRam = (status["availableRamBytes"] as? Number)?.toLong() ?: 0L
        val gib = 1024L * 1024L * 1024L
        when (modelKey) {
            "acestep-v15-turbo" -> Unit
            "acestep-v15-turbo-q8" -> check(totalRam >= 8L * gib && availableRam >= 3L * gib) {
                "ACE-Step Turbo Q8 is a high-memory model. This profile requires at least 8 GB total RAM and 3 GB currently available. Choose Turbo Q4 on this phone."
            }
            "acestep-v15-sft-q8" -> check(totalRam >= 12L * gib && availableRam >= 4L * gib) {
                "ACE-Step SFT Q8 is a high-memory quality model. This profile requires at least 12 GB total RAM and 4 GB currently available. Choose Turbo Q4 on this phone."
            }
            else -> throw IllegalArgumentException("Unknown AI Music model profile: $modelKey")
        }
    }

    /**
     * Only explicitly supported ACE-Step profiles are permitted here.
     * Large 22 GB-class models (including MiniMax Music 3) are not cataloged
     * by this app and cannot enter the download path.
     */
    private fun aceStepAssets(modelKey: String): List<ModelConstant> {
        val ditModel = when (modelKey) {
            "acestep-v15-turbo" -> Models.AUDIOGEN_ACESTEP_V15_TURBO_Q4_K_M
            "acestep-v15-turbo-q8" -> Models.AUDIOGEN_ACESTEP_V15_TURBO_Q8_0
            "acestep-v15-sft-q8" -> Models.AUDIOGEN_ACESTEP_V15_SFT_Q8_0
            else -> throw IllegalArgumentException("This AI Music model is not approved for download.")
        }
        return listOf(
            Models.AUDIOGEN_QWEN3_EMBEDDING_0_6B_Q8_0,
            Models.AUDIOGEN_ACESTEP_5HZ_LM_0_6B_Q8_0,
            ditModel,
            Models.AUDIOGEN_VAE_BF16,
        )
    }

    /**
     * Check QVAC's catalog cache before every asset download. Fully cached
     * assets are skipped; missing/partial assets use QVAC's resumable downloader.
     * No cache delete or replace operation is called.
     */
    private suspend fun ensureCatalogAsset(client: QvacClient, model: ModelConstant): Boolean {
        val info = client.models.info(model.name).modelInfo
        check(info.expectedSize.toDouble() >= 1.0 &&
            info.expectedSize.toDouble() < MAX_MODEL_ASSET_BYTES.toDouble()) {
            "Blocked model asset ${model.name}: its catalog size is outside the approved mobile limit."
        }
        if (info.isCached) {
            onProgress(mapOf(
                "stage" to "cache_hit",
                "percent" to 100,
                "message" to "${model.name} already downloaded — keeping existing files.",
            ))
            return false
        }

        var result: DownloadAssetResponse? = null
        client.models.downloadWithProgress(model.src).collect { event ->
            when (event) {
                is QvacProgressEvent.Progress -> publishModelProgress(event.value, "model_download", "Downloading ${model.name}")
                is QvacProgressEvent.Result -> result = event.value
            }
        }
        val downloaded = checkNotNull(result) { "Download ended without a result for ${model.name}." }
        check(downloaded.success) { downloaded.error ?: "Could not download missing model asset ${model.name}." }
        return true
    }

    /**
     * Ask QVAC's native AudioGen fitter whether the complete four-stage ACE-Step
     * pipeline fits before any weights are downloaded. "unknown" remains advisory;
     * only a measured does-not-fit verdict blocks the load.
     */
    private suspend fun assessAceStepFit(
        client: QvacClient,
        modelKey: String,
        status: Map<String, Any>,
    ): String {
        return try {
            val ditModel = aceStepAssets(modelKey)[2]
            val useGpu = status["gpuAcceleration"] as? Boolean ?: false
            val fit = client.models.assessFit(
                AssessModelFitRequest(
                    models = listOf(
                        AssessModelFitRequestModelsItem(
                            modelSrc = ditModel.toFitSource(),
                            modelType = AssessModelFitRequestModelsItemModelType.AUDIOGENGGML,
                            modelConfig = mutableMapOf<String, kotlinx.serialization.json.JsonElement>(
                                "textEncModelSrc" to kotlinx.serialization.json.JsonPrimitive(Models.AUDIOGEN_QWEN3_EMBEDDING_0_6B_Q8_0.src),
                                "lmModelSrc" to kotlinx.serialization.json.JsonPrimitive(Models.AUDIOGEN_ACESTEP_5HZ_LM_0_6B_Q8_0.src),
                                "ditModelSrc" to kotlinx.serialization.json.JsonPrimitive(ditModel.src),
                                "vaeModelSrc" to kotlinx.serialization.json.JsonPrimitive(Models.AUDIOGEN_VAE_BF16.src),
                                "useGPU" to kotlinx.serialization.json.JsonPrimitive(useGpu),
                                "inferenceSteps" to kotlinx.serialization.json.JsonPrimitive(
                                    (status["recommendedInferenceSteps"] as? Number)?.toInt() ?: DEFAULT_INFERENCE_STEPS,
                                ),
                            ).apply {
                                if (status["performanceTier"] == "compatibility") {
                                    put("backend", kotlinx.serialization.json.JsonPrimitive("cpu"))
                                    put("lmBackend", kotlinx.serialization.json.JsonPrimitive("cpu"))
                                    put("nGpuLayers", kotlinx.serialization.json.JsonPrimitive(0))
                                    put("threads", kotlinx.serialization.json.JsonPrimitive(2))
                                }
                            }),
                    ),
                ),
            )
            val verdict = fit.verdict.toString().lowercase()
            val modelVerdict = fit.models.firstOrNull()?.status?.toString()?.lowercase().orEmpty()
            val doesNotFit = verdict.contains("doesnotfit") || verdict.contains("does-not-fit") ||
                modelVerdict.contains("doesnotfit") || modelVerdict.contains("does-not-fit")
            val normalized = if (doesNotFit) "does-not-fit" else if (
                verdict.contains("unknown") || modelVerdict.contains("unknown")
            ) "unknown" else "fits"
            onProgress(mapOf(
                "stage" to "memory_preflight",
                "percent" to 0,
                "message" to when (normalized) {
                    "fits" -> "QVAC memory check: ACE-Step fits the current available memory."
                    "does-not-fit" -> "QVAC memory check: ACE-Step exceeds the available memory."
                    else -> "QVAC memory check is inconclusive; using conservative device safeguards."
                },
            ))
            normalized
        } catch (error: Throwable) {
            onProgress(mapOf(
                "stage" to "memory_preflight",
                "percent" to 0,
                "message" to "QVAC memory check is unavailable; using conservative device safeguards.",
            ))
            "unknown"
        }
    }

    /**
     * Keep both Qwen catalog variants available. Use 1.7B only on higher-memory
     * devices when QVAC explicitly confirms fit; otherwise fall back to 600M.
     * No unload/delete/clearStorage operation is used for either cached asset.
     */
    private suspend fun selectLyricsModel(
        client: QvacClient,
        status: Map<String, Any>,
    ): Pair<ModelConstant, String> {
        val totalRam = (status["totalRamBytes"] as? Number)?.toLong() ?: 0L
        if (totalRam >= HIGH_MEMORY_LYRICS_DEVICE_BYTES) {
            val largeFit = assessLyricsModelFit(client, Models.QWEN3_1_7B_INST_Q4, 2048)
            if (largeFit == "fits") return Models.QWEN3_1_7B_INST_Q4 to largeFit
        }
        // 4–5 GB devices need a smaller KV cache: the model weights still
        // remain Q4/600M, while a 512-token context reduces worker peak RAM.
        val compactContext = if (totalRam < LOW_RAM_DEVICE_BYTES) 512 else 1024
        val compactFit = assessLyricsModelFit(client, Models.QWEN3_600M_INST_Q4, compactContext)
        return Models.QWEN3_600M_INST_Q4 to compactFit
    }

    /** Assess each catalog model with its own context size before downloading/loading. */
    private suspend fun assessLyricsModelFit(
        client: QvacClient,
        model: ModelConstant,
        contextSize: Int,
    ): String {
        return try {
            val fit = client.models.assessFit(
                AssessModelFitRequest(
                    models = listOf(
                        AssessModelFitRequestModelsItem(
                            modelSrc = model.toFitSource(),
                            modelType = AssessModelFitRequestModelsItemModelType.LLAMACPPCOMPLETION,
                            modelConfig = mapOf(
                                "ctx_size" to kotlinx.serialization.json.JsonPrimitive(contextSize),
                            ),
                        ),
                    ),
                ),
            )
            val verdict = fit.verdict.toString().lowercase()
            val modelVerdict = fit.models.firstOrNull()?.status?.toString()?.lowercase().orEmpty()
            if (verdict.contains("doesnotfit") || verdict.contains("does-not-fit") ||
                modelVerdict.contains("doesnotfit") || modelVerdict.contains("does-not-fit")
            ) "does-not-fit" else if (verdict.contains("unknown") || modelVerdict.contains("unknown")) "unknown" else "fits"
        } catch (_: Throwable) {
            "unknown"
        }
    }

    /** Full catalog descriptor required by QVAC's typed model-fit request. */
    private fun ModelConstant.toFitSource(): AssessModelFitRequestModelsItemModelSrc =
        AssessModelFitRequestModelsItemModelSrc.Value1E6973DC(
            AssessModelFitRequestModelsItemModelSrc1E6973DC(
                src = src,
                name = name,
                modelId = modelId,
                registryPath = registryPath,
                registrySource = registrySource,
                blobCoreKey = blobCoreKey,
                engine = engine,
                expectedSize = expectedSize.toDouble(),
                sha256Checksum = sha256Checksum,
            ),
        )

    private suspend fun loadAceStep(client: QvacClient, status: Map<String, Any>, modelKey: String): String {
        val useGpu = status["gpuAcceleration"] as? Boolean ?: false
        val inferenceSteps = (status["recommendedInferenceSteps"] as? Number)?.toInt()
            ?: DEFAULT_INFERENCE_STEPS
        onProgress(mapOf(
            "stage" to "model",
            "percent" to 0,
            "message" to "Loading $modelKey with " + (status["performanceTier"] ?: "balanced") + " profile...",
        ))
        var result: LoadModelResponse? = null
        val ditModel = aceStepAssets(modelKey)[2]
        val config = kotlinx.serialization.json.buildJsonObject {
            put("textEncModelSrc", Models.AUDIOGEN_QWEN3_EMBEDDING_0_6B_Q8_0.src)
            put("lmModelSrc", Models.AUDIOGEN_ACESTEP_5HZ_LM_0_6B_Q8_0.src)
            put("ditModelSrc", ditModel.src)
            put("vaeModelSrc", Models.AUDIOGEN_VAE_BF16.src)
            put("useGPU", useGpu)
            if (status["performanceTier"] == "compatibility") {
                put("backend", "cpu")
                put("lmBackend", "cpu")
                put("nGpuLayers", 0)
                put("threads", 2)
            }
            if (modelKey != "acestep-v15-sft-q8") put("inferenceSteps", inferenceSteps)
        }
        client.models.loadWithProgress(
            source = "",
            modelType = "audiogen",
            modelConfig = config,
        ).collect { event ->
            when (event) {
                is QvacProgressEvent.Progress -> publishModelProgress(event.value, "song_model_load", "Loading ACE-Step song model")
                is QvacProgressEvent.Result -> result = event.value
            }
        }
        val loaded = checkNotNull(result) { "ACE-Step model loading ended without a result." }
        return loaded.modelId ?: error(loaded.error ?: "ACE-Step could not load the model on this phone.")
    }

    private suspend fun loadLyricsModel(client: QvacClient, model: ModelConstant): String {
        val totalRam = (deviceStatus()["totalRamBytes"] as? Number)?.toLong() ?: 0L
        val contextSize = when {
            model.name == Models.QWEN3_1_7B_INST_Q4.name -> 2048
            totalRam < LOW_RAM_DEVICE_BYTES -> 512
            else -> 1024
        }
        var result: LoadModelResponse? = null
        onProgress(mapOf(
            "stage" to "lyrics_model_load",
            "percent" to 1,
            "message" to "Loading ${model.name} offline lyrics model: 1% · first load can take several minutes",
        ))
        withTimeout(15 * 60 * 1000L) {
            client.models.loadWithProgress(
                model.src,
                model.engine,
                model.name,
                modelConfig = kotlinx.serialization.json.buildJsonObject { put("ctx_size", contextSize) },
            ).collect { event ->
                when (event) {
                    is QvacProgressEvent.Progress -> publishModelProgress(event.value, "lyrics_model_load", "Loading ${model.name} offline lyrics model")
                    is QvacProgressEvent.Result -> result = event.value
                }
            }
        }
        val loaded = checkNotNull(result) {
            "Qwen3 lyrics model did not finish loading. Please retry; downloaded model files have been kept."
        }
        return loaded.modelId ?: error(loaded.error ?: "Lyrics model could not be loaded.")
    }

    private fun publishModelProgress(
        value: ModelProgressResponse,
        stage: String = "model_download",
        label: String = "Downloading AI Music model",
    ) {
        val percent = value.percentage.toDouble().coerceIn(0.0, 100.0)
        onProgress(mapOf(
            "stage" to stage,
            "percent" to percent,
            "message" to "$label: ${percent.toInt()}%",
            "downloadedBytes" to value.downloaded,
            "totalBytes" to value.total,
        ))
    }

    private fun publishGenerationProgress(value: AudioGenStreamResponseProgress) {
        val percent = if (value.total > 0) (value.step * 100.0 / value.total).toInt().coerceIn(0, 100) else 0
        onProgress(
            mapOf(
                "stage" to value.stage,
                "percent" to percent,
                "message" to "Generating song · ${value.stage} · ${value.step}/${value.total}",
            ),
        )
    }

    private fun writePcm16WavChunks(file: File, chunks: List<String>, sampleRate: Int, channels: Int): Long {
        val dataBytes = chunks.sumOf { chunk ->
            val padding = when {
                chunk.endsWith("==") -> 2
                chunk.endsWith("=") -> 1
                else -> 0
            }
            (chunk.length.toLong() * 3L / 4L) - padding
        }
        require(dataBytes in 1..(Int.MAX_VALUE.toLong() - 36L)) { "Generated WAV exceeds the supported file size." }
        val byteRate = sampleRate * channels * 2
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        header.put("RIFF".toByteArray(Charsets.US_ASCII))
        header.putInt(36 + dataBytes.toInt())
        header.put("WAVE".toByteArray(Charsets.US_ASCII))
        header.put("fmt ".toByteArray(Charsets.US_ASCII))
        header.putInt(16)
        header.putShort(1)
        header.putShort(channels.toShort())
        header.putInt(sampleRate)
        header.putInt(byteRate)
        header.putShort((channels * 2).toShort())
        header.putShort(16)
        header.put("data".toByteArray(Charsets.US_ASCII))
        header.putInt(dataBytes.toInt())
        FileOutputStream(file).use { stream ->
            stream.write(header.array())
            chunks.forEach { stream.write(Base64.getDecoder().decode(it)) }
            stream.fd.sync()
        }
        return dataBytes
    }

    private companion object {
        const val MINIMUM_FREE_STORAGE_BYTES = 5L * 1024L * 1024L * 1024L
        // Strictly below 2 GiB per individual asset; the combined model pack may be larger.
        const val MAX_MODEL_ASSET_BYTES = 2L * 1024L * 1024L * 1024L
        const val MINIMUM_AVAILABLE_RAM_BYTES = 768L * 1024L * 1024L
        const val MINIMUM_IMAGE_GENERATION_RAM_BYTES = 2L * 1024L * 1024L * 1024L
        const val MINIMUM_IMAGE_GENERATION_STORAGE_BYTES = 1536L * 1024L * 1024L
        const val MAX_IMAGE_MODEL_BYTES = 1536L * 1024L * 1024L
        const val LOW_RAM_DEVICE_BYTES = 5L * 1024L * 1024L * 1024L
        const val HIGH_MEMORY_LYRICS_DEVICE_BYTES = 8L * 1024L * 1024L * 1024L
        const val BALANCED_RAM_DEVICE_BYTES = 8L * 1024L * 1024L * 1024L
        const val LOW_RAM_INFERENCE_STEPS = 4
        const val DEFAULT_INFERENCE_STEPS = 8
    }
}

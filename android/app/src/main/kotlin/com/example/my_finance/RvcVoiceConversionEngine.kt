package com.example.my_finance

import android.util.Half
import ai.onnxruntime.OnnxJavaType
import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtException
import ai.onnxruntime.OrtSession
import ai.onnxruntime.TensorInfo
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.LongBuffer
import java.nio.ShortBuffer
import java.util.Collections
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.ln
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt

/** Offline RVC v2 ONNX inference for user-supplied, authorized voice models. */
internal class RvcVoiceConversionEngine(
    private val onProgress: (Map<String, Any>) -> Unit,
) {
    private val environment = OrtEnvironment.getEnvironment()
    private val cancelled = AtomicBoolean(false)
    private val activeRuns = Collections.synchronizedSet(mutableSetOf<OrtSession.RunOptions>())
    private var synthesizer: OrtSession? = null
    private var hubert: OrtSession? = null
    private var rmvpe: OrtSession? = null
    private var metadata: RvcMetadata? = null
    private var hubertOutput = "units9"

    private data class RvcMetadata(
        val sampleRate: Int,
        val hasF0: Boolean,
        val embeddingChannels: Int,
        val embeddingLayer: Int,
        val finalProjection: Boolean,
    )

    @Synchronized
    fun loadModels(synthPath: String, hubertPath: String, rmvpePath: String?): Map<String, Any> {
        closeSessions()
        val synthFile = File(synthPath)
        val hubertFile = File(hubertPath)
        require(synthFile.isFile && synthFile.length() > 0L) { "RVC synthesizer ONNX file is missing." }
        require(hubertFile.isFile && hubertFile.length() > 0L) { "HuBERT ONNX file is missing." }
        val options = OrtSession.SessionOptions().apply {
            setOptimizationLevel(OrtSession.SessionOptions.OptLevel.ALL_OPT)
            setIntraOpNumThreads(2)
            setInterOpNumThreads(1)
        }
        try {
            synthesizer = environment.createSession(synthFile.absolutePath, options)
            hubert = environment.createSession(hubertFile.absolutePath, options)
            val rawMetadata = synthesizer!!.metadata.customMetadata["metadata"]
                ?: error("The synthesizer has no RVC metadata. Import a compatible RVC ONNX model.")
            val json = org.json.JSONObject(rawMetadata)
            val parsed = RvcMetadata(
                sampleRate = json.getInt("samplingRate"),
                hasF0 = json.getBoolean("f0"),
                embeddingChannels = json.getInt("embChannels"),
                embeddingLayer = json.getInt("embOutputLayer"),
                finalProjection = json.optBoolean("useFinalProj", false),
            )
            require(parsed.sampleRate in 16000..48000) { "RVC model sample rate is not supported." }
            require(parsed.embeddingChannels in 1..2048) { "RVC model embedding size is invalid." }
            hubertOutput = when {
                parsed.embeddingLayer == 12 && !parsed.finalProjection -> "unit12"
                parsed.embeddingLayer == 9 && parsed.finalProjection -> "units9"
                parsed.embeddingLayer == 12 && parsed.finalProjection -> "unit12s"
                else -> error("Unsupported RVC HuBERT layer configuration.")
            }
            require(hubertOutput in hubert!!.outputInfo.keys) {
                "HuBERT model does not expose the required $hubertOutput output."
            }
            if (parsed.hasF0) {
                val pitchFile = rmvpePath?.let(::File)
                    ?: error("This RVC voice model requires an RMVPE ONNX model.")
                require(pitchFile.isFile && pitchFile.length() > 0L) { "RMVPE ONNX file is missing." }
                rmvpe = environment.createSession(pitchFile.absolutePath, options)
            }
            metadata = parsed
            cancelled.set(false)
            return mapOf(
                "loaded" to true,
                "sampleRate" to parsed.sampleRate,
                "usesPitch" to parsed.hasF0,
                "embeddingChannels" to parsed.embeddingChannels,
                "engine" to "RVC ONNX Runtime",
                "offline" to true,
            )
        } catch (error: Throwable) {
            closeSessions()
            throw error
        } finally {
            options.close()
        }
    }

    fun convert(
        rawInputPath: String,
        outputPath: String,
        pitchShift: Int = 0,
        speakerId: Long = 0L,
    ): Map<String, Any> {
        cancelled.set(false)
        val model = metadata ?: error("Load an RVC model pack before conversion.")
        val rawFile = File(rawInputPath)
        require(rawFile.isFile && rawFile.length() >= 4L) { "RVC input PCM file is missing." }
        require(rawFile.length() <= 10L * 60L * 16000L * 4L) { "RVC input is longer than 10 minutes." }
        val byteBuffer = ByteBuffer.wrap(rawFile.readBytes()).order(ByteOrder.LITTLE_ENDIAN)
        require(byteBuffer.remaining() % 4 == 0) { "RVC input PCM has an invalid float32 length." }
        val samples = FloatArray(byteBuffer.remaining() / 4) { byteBuffer.float.coerceIn(-1f, 1f) }
        require(samples.size >= 16000) { "Recordings shorter than one second cannot be converted." }

        val chunkFrames = 20 * 16000
        val overlapFrames = 16000
        val stepFrames = chunkFrames - overlapFrames
        var start = 0
        var assembled = FloatArray(0)
        var chunkIndex = 0
        while (start < samples.size) {
            checkNotCancelled()
            val end = min(samples.size, start + chunkFrames)
            val chunk = samples.copyOfRange(start, end)
            val converted = convertChunk(chunk, pitchShift, speakerId)
            assembled = if (assembled.isEmpty()) converted else crossfadeAppend(
                assembled, converted, overlapFrames * model.sampleRate / 16000,
            )
            chunkIndex++
            onProgress(mapOf(
                "stage" to "rvc_conversion",
                "percent" to (end * 100 / samples.size).coerceIn(1, 99),
                "message" to "Converting voice section $chunkIndex · RVC ONNX",
            ))
            if (end >= samples.size) break
            start += stepFrames
        }
        checkNotCancelled()
        val output = File(outputPath)
        output.parentFile?.mkdirs()
        writeWav(output, assembled, model.sampleRate)
        onProgress(mapOf("stage" to "rvc_complete", "percent" to 100, "message" to "RVC voice conversion complete."))
        return mapOf(
            "path" to output.absolutePath,
            "durationMs" to (assembled.size * 1000L / model.sampleRate).toInt(),
            "sampleRate" to model.sampleRate,
            "segments" to chunkIndex,
            "engine" to "RVC ONNX Runtime",
            "offline" to true,
        )
    }

    private fun convertChunk(audio16k: FloatArray, pitchShift: Int, speakerId: Long): FloatArray {
        val model = metadata ?: error("RVC model metadata is not loaded.")
        val hubertSession = hubert ?: error("HuBERT session is not loaded.")
        val synthSession = synthesizer ?: error("RVC synthesizer session is not loaded.")
        val audioTensor = floatTensor(audio16k, longArrayOf(1L, audio16k.size.toLong()))
        val embedding = try {
            run(hubertSession, mapOf("audio" to audioTensor), setOf(hubertOutput)).use { result ->
                val tensor = result.get(hubertOutput).orElseThrow()
                val info = tensor.info as TensorInfo
                require(info.shape.size == 3 && info.shape[0] == 1L) {
                    "HuBERT returned an unexpected embedding shape."
                }
                val channels = info.shape[2].toInt()
                require(channels == model.embeddingChannels) {
                    "HuBERT embedding size does not match this RVC synthesizer."
                }
                tensorFloats(tensor) to info.shape[1].toInt()
            }
        } finally {
            audioTensor.close()
        }
        val sourceFrames = embedding.second
        val channels = model.embeddingChannels
        val doubled = FloatArray(sourceFrames * 2 * channels)
        for (frame in 0 until sourceFrames) {
            val sourceOffset = frame * channels
            val targetOffset = frame * 2 * channels
            System.arraycopy(embedding.first, sourceOffset, doubled, targetOffset, channels)
            System.arraycopy(embedding.first, sourceOffset, doubled, targetOffset + channels, channels)
        }

        val pitchData = if (model.hasF0) {
            val pitchSession = rmvpe ?: error("RMVPE session is not loaded.")
            val wav = floatTensor(audio16k, longArrayOf(1L, audio16k.size.toLong()))
            val threshold = floatTensor(floatArrayOf(0.3f), longArrayOf(1L))
            try {
                val outputName = pitchSession.outputInfo.keys.first()
                run(pitchSession, mapOf("waveform" to wav, "threshold" to threshold), setOf(outputName)).use { result ->
                    val raw = tensorFloats(result.get(outputName).orElseThrow())
                    val factor = 2.0.pow(pitchShift / 12.0).toFloat()
                    val shifted = FloatArray(raw.size) { if (raw[it] > 0f) raw[it] * factor else 0f }
                    shifted to quantizePitch(shifted)
                }
            } finally {
                wav.close()
                threshold.close()
            }
        } else null

        val frameCount = if (pitchData == null) doubled.size / channels
            else min(doubled.size / channels, pitchData.first.size)
        require(frameCount > 0) { "RVC feature alignment produced no frames." }
        val features = if (frameCount == doubled.size / channels) doubled
            else doubled.copyOf(frameCount * channels)
        val inputs = linkedMapOf<String, OnnxTensor>()
        try {
            val featureShape = longArrayOf(1L, frameCount.toLong(), channels.toLong())
            val pitchShape = longArrayOf(1L, frameCount.toLong())
            val featureType = (synthSession.inputInfo["feats"]?.info as? TensorInfo)?.type
            inputs["feats"] = if (featureType == OnnxJavaType.FLOAT16) {
                val half = ShortArray(features.size) { Half.toHalf(features[it]) }
                OnnxTensor.createTensor(environment, ShortBuffer.wrap(half), featureShape, OnnxJavaType.FLOAT16)
            } else {
                floatTensor(features, featureShape)
            }
            inputs["p_len"] = longTensor(longArrayOf(frameCount.toLong()), longArrayOf(1L))
            inputs["sid"] = longTensor(longArrayOf(speakerId), longArrayOf(1L))
            if (pitchData != null) {
                inputs["pitch"] = longTensor(pitchData.second.copyOf(frameCount), pitchShape)
                inputs["pitchf"] = floatTensor(pitchData.first.copyOf(frameCount), pitchShape)
            }
            run(synthSession, inputs, setOf("audio")).use { result ->
                val tensor = result.get("audio").orElseThrow()
                val output = tensorFloats(tensor).map { it.coerceIn(-1f, 1f) }.toFloatArray()
                require(output.isNotEmpty()) { "RVC synthesizer returned empty audio." }
                return output
            }
        } finally {
            inputs.values.forEach { runCatching { it.close() } }
        }
    }

    private fun quantizePitch(f0: FloatArray): LongArray {
        val minMel = 1127f * ln(1f + 50f / 700f)
        val maxMel = 1127f * ln(1f + 1100f / 700f)
        val span = maxMel - minMel
        return LongArray(f0.size) { index ->
            val hz = f0[index]
            val value = if (hz > 0f) {
                val mel = 1127f * ln(1f + hz / 700f)
                (mel - minMel) * 254f / span + 1f
            } else 1f
            value.coerceIn(1f, 255f).roundToInt().toLong()
        }
    }

    private fun crossfadeAppend(previous: FloatArray, next: FloatArray, overlapSamples: Int): FloatArray {
        val overlap = min(overlapSamples, min(previous.size, next.size))
        if (overlap <= 0) return previous + next
        val output = FloatArray(previous.size + next.size - overlap)
        System.arraycopy(previous, 0, output, 0, previous.size - overlap)
        val blendStart = previous.size - overlap
        for (i in 0 until overlap) {
            val mix = (i + 1f) / overlap
            output[blendStart + i] = previous[blendStart + i] * (1f - mix) + next[i] * mix
        }
        System.arraycopy(next, overlap, output, previous.size, next.size - overlap)
        return output
    }

    private fun run(session: OrtSession, inputs: Map<String, OnnxTensor>, outputs: Set<String>): OrtSession.Result {
        checkNotCancelled()
        val options = OrtSession.RunOptions()
        activeRuns.add(options)
        try {
            if (cancelled.get()) options.setTerminate(true)
            return session.run(inputs, outputs, options)
        } catch (error: OrtException) {
            if (cancelled.get()) throw java.util.concurrent.CancellationException("RVC conversion cancelled.")
            throw error
        } finally {
            activeRuns.remove(options)
            options.close()
        }
    }

    private fun floatTensor(data: FloatArray, shape: LongArray): OnnxTensor =
        OnnxTensor.createTensor(environment, FloatBuffer.wrap(data), shape)

    private fun longTensor(data: LongArray, shape: LongArray): OnnxTensor =
        OnnxTensor.createTensor(environment, LongBuffer.wrap(data), shape)

    private fun tensorFloats(value: ai.onnxruntime.OnnxValue): FloatArray {
        val tensor = value as OnnxTensor
        val info = tensor.info as TensorInfo
        return if (info.type == OnnxJavaType.FLOAT16) {
            val buffer = tensor.byteBuffer.asShortBuffer()
            buffer.rewind()
            FloatArray(buffer.remaining()) { Half.toFloat(buffer.get()) }
        } else {
            val buffer = tensor.floatBuffer ?: error("ONNX tensor is not float32.")
            buffer.rewind()
            FloatArray(buffer.remaining()).also(buffer::get)
        }
    }

    private fun checkNotCancelled() {
        if (cancelled.get()) throw java.util.concurrent.CancellationException("RVC conversion cancelled.")
    }

    fun cancel() {
        cancelled.set(true)
        synchronized(activeRuns) {
            activeRuns.toList().forEach { runCatching { it.setTerminate(true) } }
        }
    }

    @Synchronized
    fun close() {
        cancel()
        closeSessions()
    }

    private fun closeSessions() {
        runCatching { synthesizer?.close() }
        runCatching { hubert?.close() }
        runCatching { rmvpe?.close() }
        synthesizer = null
        hubert = null
        rmvpe = null
        metadata = null
    }

    private fun writeWav(file: File, samples: FloatArray, sampleRate: Int) {
        val dataBytes = samples.size * 2
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        header.put("RIFF".toByteArray(Charsets.US_ASCII))
        header.putInt(36 + dataBytes)
        header.put("WAVE".toByteArray(Charsets.US_ASCII))
        header.put("fmt ".toByteArray(Charsets.US_ASCII))
        header.putInt(16)
        header.putShort(1)
        header.putShort(1)
        header.putInt(sampleRate)
        header.putInt(sampleRate * 2)
        header.putShort(2)
        header.putShort(16)
        header.put("data".toByteArray(Charsets.US_ASCII))
        header.putInt(dataBytes)
        BufferedOutputStream(FileOutputStream(file)).use { output ->
            output.write(header.array())
            val pcm = ByteBuffer.allocate(samples.size * 2).order(ByteOrder.LITTLE_ENDIAN)
            samples.forEach { sample ->
                pcm.putShort((sample.coerceIn(-1f, 1f) * 32767f).roundToInt().toShort())
            }
            output.write(pcm.array())
        }
    }
}

package com.example.my_finance

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import ai.onnxruntime.TensorInfo
import java.io.File
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.concurrent.CancellationException
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.max
import kotlin.math.min

// Content ID-owned ONNX inference. No Studio model, engine, or database is used.
class ContentIdPolyphonicTranscriber {
    companion object {
        private const val SAMPLE_RATE = 22050
        private const val WINDOW_SAMPLES = SAMPLE_RATE * 2 - 256
        private const val HOP_SAMPLES = 256
        private const val PITCH_COUNT = 88
        private const val MIDI_OFFSET = 21
        private const val FRAME_THRESHOLD = 0.30f
        private const val ONSET_THRESHOLD = 0.50f
        private const val ENERGY_TOLERANCE = 11
        private const val MIN_NOTE_FRAMES = 11
    }

    private data class NoteEvent(
        val startMs: Int,
        var endMs: Int,
        val pitch: Int,
        var confidence: Double,
    )

    private val cancelled = AtomicBoolean(false)
    fun cancel() { cancelled.set(true) }

    fun transcribe(pcmPath: String, modelPath: String): List<Map<String, Any>> {
        cancelled.set(false)
        val pcmFile = File(pcmPath)
        val modelFile = File(modelPath)
        require(pcmFile.isFile && pcmFile.length() > 0L) { "Composition PCM file is missing or empty." }
        require(modelFile.isFile && modelFile.length() == 230444L) { "Verified Basic Pitch ONNX model is missing." }
        require(pcmFile.length() % 4L == 0L) { "Composition PCM is not aligned to float32 samples." }
        require(pcmFile.length() <= 200L * 1024L * 1024L) { "Decoded composition audio exceeds the 200 MB limit." }

        val bytes = pcmFile.readBytes()
        val source = java.nio.ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer()
        val samples = FloatArray(source.remaining())
        source.get(samples)
        require(samples.isNotEmpty()) { "Composition PCM contains no samples." }

        val environment = OrtEnvironment.getEnvironment()
        val options = OrtSession.SessionOptions()
        options.setIntraOpNumThreads(2)
        val events = mutableListOf<NoteEvent>()
        try {
            environment.createSession(modelFile.absolutePath, options).use { session ->
                val inputName = session.inputNames.firstOrNull()
                    ?: throw IllegalStateException("Basic Pitch model has no input tensor.")
                val noteOutputName = "StatefulPartitionedCall:1"
                val onsetOutputName = "StatefulPartitionedCall:2"
                require(session.outputNames.contains(noteOutputName) && session.outputNames.contains(onsetOutputName)) {
                    "Basic Pitch model has an unsupported output layout."
                }

                var chunkStart = 0
                while (chunkStart < samples.size) {
                    if (cancelled.get() || Thread.currentThread().isInterrupted) {
                        throw CancellationException("Polyphonic transcription cancelled.")
                    }
                    val window = FloatArray(WINDOW_SAMPLES)
                    val count = min(WINDOW_SAMPLES, samples.size - chunkStart)
                    System.arraycopy(samples, chunkStart, window, 0, count)
                    val tensor = OnnxTensor.createTensor(
                        environment,
                        FloatBuffer.wrap(window),
                        longArrayOf(1L, WINDOW_SAMPLES.toLong(), 1L),
                    )
                    try {
                        session.run(mapOf(inputName to tensor)).use { result ->
                            val noteTensor = result.get(noteOutputName).get() as OnnxTensor
                            val onsetTensor = result.get(onsetOutputName).get() as OnnxTensor
                            val noteShape = (noteTensor.info as TensorInfo).shape
                            val onsetShape = (onsetTensor.info as TensorInfo).shape
                            require(noteShape.size == 3 && onsetShape.size == 3 &&
                                noteShape.last().toInt() == PITCH_COUNT &&
                                onsetShape.last().toInt() == PITCH_COUNT) {
                                "Basic Pitch returned an unexpected polyphonic tensor shape."
                            }
                            val frames = min(
                                noteShape[noteShape.size - 2].toInt(),
                                onsetShape[onsetShape.size - 2].toInt(),
                            )
                            val noteValues = noteTensor.floatBuffer
                            val onsetValues = onsetTensor.floatBuffer
                            val baseMs = (chunkStart * 1000.0 / SAMPLE_RATE).toInt()
                            for (pitchIndex in 0 until PITCH_COUNT) {
                                extractPitchEvents(
                                    noteValues, onsetValues, frames, pitchIndex,
                                    baseMs, samples.size, events,
                                )
                            }
                        }
                    } finally {
                        tensor.close()
                    }
                    chunkStart += WINDOW_SAMPLES
                }
            }
        } finally {
            options.close()
        }

        if (cancelled.get()) throw CancellationException("Polyphonic transcription cancelled.")
        return mergeBoundaryNotes(events)
            .sortedWith(compareBy<NoteEvent> { it.startMs }.thenBy { it.pitch })
            .map {
                mapOf(
                    "startMs" to it.startMs,
                    "endMs" to it.endMs,
                    "pitch" to it.pitch,
                    "confidence" to it.confidence,
                )
            }
    }

    private fun extractPitchEvents(
        notes: FloatBuffer,
        onsets: FloatBuffer,
        frameCount: Int,
        pitchIndex: Int,
        baseMs: Int,
        totalSamples: Int,
        output: MutableList<NoteEvent>,
    ) {
        var start = -1
        var below = 0
        var confidenceTotal = 0.0
        var confidenceFrames = 0
        var previousOnset = 0f
        val pitch = pitchIndex + MIDI_OFFSET
        val frameMs = HOP_SAMPLES * 1000.0 / SAMPLE_RATE
        val notePitchCount = notes.capacity() / frameCount
        val onsetPitchCount = onsets.capacity() / frameCount

        fun emit(endFrame: Int) {
            if (start >= 0 && endFrame - start >= MIN_NOTE_FRAMES) {
                val startMs = baseMs + (start * frameMs).toInt()
                val endMs = min(
                    (totalSamples * 1000.0 / SAMPLE_RATE).toInt(),
                    baseMs + (endFrame * frameMs).toInt(),
                )
                if (endMs > startMs) {
                    output.add(NoteEvent(
                        startMs, endMs, pitch,
                        if (confidenceFrames == 0) 0.0 else confidenceTotal / confidenceFrames,
                    ))
                }
            }
            start = -1
            below = 0
            confidenceTotal = 0.0
            confidenceFrames = 0
        }

        for (frame in 0 until frameCount) {
            val activation = notes.get(frame * notePitchCount + pitchIndex)
            val onset = onsets.get(frame * onsetPitchCount + pitchIndex)
            val onsetEdge = onset >= ONSET_THRESHOLD && previousOnset < ONSET_THRESHOLD
            if (start >= 0 && onsetEdge && frame - start >= MIN_NOTE_FRAMES) emit(frame)
            if (activation >= FRAME_THRESHOLD) {
                if (start < 0) start = frame
                below = 0
                confidenceTotal += activation.toDouble()
                confidenceFrames++
            } else if (start >= 0) {
                below++
                if (below > ENERGY_TOLERANCE) emit(frame - below + 1)
            }
            previousOnset = onset
        }
        if (start >= 0) emit(frameCount - below)
    }

    private fun mergeBoundaryNotes(input: List<NoteEvent>): List<NoteEvent> {
        val sorted = input.sortedWith(compareBy<NoteEvent> { it.pitch }.thenBy { it.startMs })
        val merged = mutableListOf<NoteEvent>()
        for (event in sorted) {
            val previous = merged.lastOrNull()
            if (previous != null && previous.pitch == event.pitch &&
                event.startMs - previous.endMs in -35..35) {
                previous.endMs = max(previous.endMs, event.endMs)
                previous.confidence = (previous.confidence + event.confidence) / 2.0
            } else {
                merged.add(event.copy())
            }
        }
        return merged
    }
}

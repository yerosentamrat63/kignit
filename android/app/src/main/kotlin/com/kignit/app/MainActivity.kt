package com.kignit.app

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

class MainActivity : FlutterActivity() {
    private val channelName = "com.kignit.app/audio_decoder"
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    private var previewPlayer: MediaPlayer? = null
    private var previewPreparing = false
    private var previewDurationMs = 0
    private var previewPendingSeekMs: Int? = null
    private var previewLastError: String? = null
    private var previewSource: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "decodeAudioFile" -> {
                        val path = call.argument<String>("path")
                        val targetRate = call.argument<Int>("targetSampleRate") ?: 16000
                        val startMs = call.argument<Number>("startMs")?.toLong()
                        val endMs = call.argument<Number>("endMs")?.toLong()
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "Audio file path is required", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                val decoded = decodeAudioToMonoPcm16(
                                    path = path,
                                    targetSampleRate = targetRate,
                                    startMs = startMs,
                                    endMs = endMs
                                )
                                mainHandler.post { result.success(decoded) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error(
                                        "DECODE_FAILED",
                                        e.message ?: "Failed to decode audio file",
                                        null
                                    )
                                }
                            }
                        }
                    }

                    "startAudioPreview" -> {
                        val source = call.argument<String>("url")
                        val positionMs = call.argument<Number>("positionMs")?.toInt() ?: 0
                        if (source.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "Preview URL or path is required", null)
                            return@setMethodCallHandler
                        }
                        startPreview(source, positionMs, result)
                    }

                    "pauseAudioPreview" -> {
                        try {
                            val player = previewPlayer
                            if (player != null && !previewPreparing && player.isPlaying) {
                                player.pause()
                            }
                            result.success(previewStateMap())
                        } catch (e: Exception) {
                            result.error("PREVIEW_ERROR", e.message, null)
                        }
                    }

                    "seekAudioPreview" -> {
                        val positionMs = call.argument<Number>("positionMs")?.toInt() ?: 0
                        try {
                            val player = previewPlayer
                            if (player == null) {
                                previewPendingSeekMs = positionMs
                            } else if (previewPreparing) {
                                previewPendingSeekMs = positionMs
                            } else {
                                player.seekTo(max(0, positionMs))
                            }
                            result.success(previewStateMap())
                        } catch (e: Exception) {
                            result.error("PREVIEW_ERROR", e.message, null)
                        }
                    }

                    "getAudioPreviewState" -> {
                        result.success(previewStateMap())
                    }

                    "stopAudioPreview" -> {
                        releasePreviewPlayer()
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun startPreview(source: String, positionMs: Int, result: MethodChannel.Result) {
        try {
            val existing = previewPlayer
            if (existing != null && previewSource == source) {
                if (previewPreparing) {
                    previewPendingSeekMs = positionMs
                    result.success(previewStateMap())
                    return
                }
                if (positionMs >= 0) {
                    existing.seekTo(positionMs)
                }
                if (!existing.isPlaying) {
                    existing.start()
                }
                result.success(previewStateMap())
                return
            }

            releasePreviewPlayer()
            previewSource = source
            previewPreparing = true
            previewDurationMs = 0
            previewPendingSeekMs = max(0, positionMs)
            previewLastError = null

            val player = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                setDataSource(source)
                setOnPreparedListener { mp ->
                    previewPreparing = false
                    previewDurationMs = max(0, mp.duration)
                    val seekTarget = previewPendingSeekMs ?: 0
                    previewPendingSeekMs = null
                    if (seekTarget > 0) {
                        mp.seekTo(seekTarget)
                    }
                    mp.start()
                }
                setOnErrorListener { _, what, extra ->
                    previewPreparing = false
                    previewLastError = "Playback error ($what/$extra)"
                    true
                }
                setOnCompletionListener { mp ->
                    try {
                        mp.seekTo(0)
                    } catch (_: Exception) {
                    }
                }
                prepareAsync()
            }
            previewPlayer = player
            result.success(previewStateMap())
        } catch (e: Exception) {
            releasePreviewPlayer()
            previewLastError = e.message ?: "Failed to start preview"
            result.error("PREVIEW_ERROR", previewLastError, null)
        }
    }

    private fun previewStateMap(): Map<String, Any?> {
        val player = previewPlayer
        val pos = try {
            if (player != null && !previewPreparing) max(0, player.currentPosition)
            else previewPendingSeekMs ?: 0
        } catch (_: Exception) {
            0
        }
        val playing = try {
            player != null && !previewPreparing && player.isPlaying
        } catch (_: Exception) {
            false
        }
        return mapOf(
            "playing" to playing,
            "preparing" to previewPreparing,
            "positionMs" to pos,
            "durationMs" to previewDurationMs,
            "error" to previewLastError
        )
    }

    private fun releasePreviewPlayer() {
        previewPreparing = false
        previewDurationMs = 0
        previewPendingSeekMs = null
        previewSource = null
        val player = previewPlayer
        previewPlayer = null
        if (player != null) {
            try {
                if (player.isPlaying) {
                    player.stop()
                }
            } catch (_: Exception) {
            }
            try {
                player.reset()
            } catch (_: Exception) {
            }
            try {
                player.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun decodeAudioToMonoPcm16(
        path: String,
        targetSampleRate: Int,
        startMs: Long? = null,
        endMs: Long? = null
    ): Map<String, Any> {
        val safeTargetRate = max(1000, targetSampleRate)
        val startUs = if (startMs != null && startMs > 0L) startMs * 1000L else null
        val endUs = if (endMs != null && endMs > 0L) endMs * 1000L else null

        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(path)
            var trackIndex = -1
            var inputFormat: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val fmt = extractor.getTrackFormat(i)
                val mime = fmt.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    trackIndex = i
                    inputFormat = fmt
                    break
                }
            }
            if (trackIndex < 0 || inputFormat == null) {
                throw IllegalArgumentException("No audio track found in file")
            }

            extractor.selectTrack(trackIndex)
            if (startUs != null) {
                extractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            }

            val mime = inputFormat.getString(MediaFormat.KEY_MIME) ?: ""
            var srcSampleRate = if (inputFormat.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                inputFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            } else {
                44100
            }
            var srcChannels = if (inputFormat.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                inputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            } else {
                1
            }
            var pcmEncoding = if (inputFormat.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                inputFormat.getInteger(MediaFormat.KEY_PCM_ENCODING)
            } else {
                AudioFormat.ENCODING_PCM_16BIT
            }
            val sourceDurationSec = if (inputFormat.containsKey(MediaFormat.KEY_DURATION)) {
                inputFormat.getLong(MediaFormat.KEY_DURATION).toDouble() / 1_000_000.0
            } else {
                0.0
            }

            val resampler = AntiAliasLinearResampler(safeTargetRate)
            var totalAcceptedFrames = 0L

            if (mime == MediaFormat.MIMETYPE_AUDIO_RAW) {
                val buf = ByteBuffer.allocate(64 * 1024)
                while (true) {
                    buf.clear()
                    val ptsUs = extractor.sampleTime
                    val sampleSize = extractor.readSampleData(buf, 0)
                    if (sampleSize < 0) break
                    if (endUs != null && ptsUs >= 0L && ptsUs > endUs) {
                        break
                    }
                    buf.limit(sampleSize)
                    buf.position(0)
                    val frames = feedMonoSamples(
                        buf = buf,
                        channels = srcChannels,
                        pcmEncoding = pcmEncoding,
                        srcSampleRate = srcSampleRate,
                        ptsUs = ptsUs,
                        startUs = startUs,
                        endUs = endUs,
                        resampler = resampler
                    )
                    totalAcceptedFrames += frames
                    extractor.advance()
                }
            } else {
                codec = MediaCodec.createDecoderByType(mime)
                codec.configure(inputFormat, null, null, 0)
                codec.start()

                val bufferInfo = MediaCodec.BufferInfo()
                var sawInputEos = false
                var sawOutputEos = false

                while (!sawOutputEos) {
                    if (!sawInputEos) {
                        val inIdx = codec.dequeueInputBuffer(10_000L)
                        if (inIdx >= 0) {
                            val inBuf = codec.getInputBuffer(inIdx)
                            if (inBuf != null) {
                                val ptsUs = extractor.sampleTime
                                val sampleSize = extractor.readSampleData(inBuf, 0)
                                val pastEnd = endUs != null && ptsUs >= 0L && ptsUs > endUs + 50_000L
                                if (sampleSize < 0 || pastEnd) {
                                    codec.queueInputBuffer(
                                        inIdx,
                                        0,
                                        0,
                                        0L,
                                        MediaCodec.BUFFER_FLAG_END_OF_STREAM
                                    )
                                    sawInputEos = true
                                } else {
                                    codec.queueInputBuffer(
                                        inIdx,
                                        0,
                                        sampleSize,
                                        ptsUs,
                                        0
                                    )
                                    extractor.advance()
                                }
                            }
                        }
                    }

                    val outIdx = codec.dequeueOutputBuffer(bufferInfo, 10_000L)
                    when {
                        outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                            val outFmt = codec.outputFormat
                            if (outFmt.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                                srcSampleRate = outFmt.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                            }
                            if (outFmt.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                                srcChannels = outFmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                            }
                            if (outFmt.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                                pcmEncoding = outFmt.getInteger(MediaFormat.KEY_PCM_ENCODING)
                            }
                        }

                        outIdx >= 0 -> {
                            val outBuf = codec.getOutputBuffer(outIdx)
                            if (outBuf != null && bufferInfo.size > 0) {
                                outBuf.position(bufferInfo.offset)
                                outBuf.limit(bufferInfo.offset + bufferInfo.size)
                                val frames = feedMonoSamples(
                                    buf = outBuf,
                                    channels = srcChannels,
                                    pcmEncoding = pcmEncoding,
                                    srcSampleRate = srcSampleRate,
                                    ptsUs = bufferInfo.presentationTimeUs,
                                    startUs = startUs,
                                    endUs = endUs,
                                    resampler = resampler
                                )
                                totalAcceptedFrames += frames
                            }
                            codec.releaseOutputBuffer(outIdx, false)
                            if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                                sawOutputEos = true
                            } else if (
                                endUs != null &&
                                bufferInfo.presentationTimeUs > endUs &&
                                bufferInfo.size > 0
                            ) {
                                sawOutputEos = true
                            }
                        }
                    }
                }
            }

            val pcmBytes = resampler.finish()
            val duration = if (srcSampleRate > 0) {
                totalAcceptedFrames.toDouble() / srcSampleRate.toDouble()
            } else {
                sourceDurationSec
            }

            return mapOf(
                "pcm16" to pcmBytes,
                "sampleRate" to safeTargetRate,
                "duration" to duration,
                "sourceDuration" to sourceDurationSec
            )
        } finally {
            try {
                codec?.stop()
            } catch (_: Exception) {
            }
            try {
                codec?.release()
            } catch (_: Exception) {
            }
            try {
                extractor.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun feedMonoSamples(
        buf: ByteBuffer,
        channels: Int,
        pcmEncoding: Int,
        srcSampleRate: Int,
        ptsUs: Long,
        startUs: Long?,
        endUs: Long?,
        resampler: AntiAliasLinearResampler
    ): Long {
        val safeChannels = max(1, channels)
        val safeSrcRate = max(1, srcSampleRate)
        buf.order(ByteOrder.LITTLE_ENDIAN)

        val totalFramesInBuf = when (pcmEncoding) {
            AudioFormat.ENCODING_PCM_FLOAT -> buf.remaining() / (4 * safeChannels)
            AudioFormat.ENCODING_PCM_8BIT -> buf.remaining() / safeChannels
            else -> buf.remaining() / (2 * safeChannels)
        }
        if (totalFramesInBuf <= 0) return 0L

        var skipFrames = 0
        var maxAcceptFrames = totalFramesInBuf
        if (ptsUs >= 0L) {
            if (startUs != null && ptsUs < startUs) {
                skipFrames = (((startUs - ptsUs) * safeSrcRate.toDouble()) / 1_000_000.0).toInt()
                    .coerceIn(0, totalFramesInBuf)
            }
            if (endUs != null) {
                if (ptsUs > endUs) return 0L
                val endOffset = (((endUs - ptsUs) * safeSrcRate.toDouble()) / 1_000_000.0).toInt()
                maxAcceptFrames = min(totalFramesInBuf, max(0, endOffset))
            }
        }
        if (skipFrames >= maxAcceptFrames) return 0L

        var accepted = 0L
        when (pcmEncoding) {
            AudioFormat.ENCODING_PCM_FLOAT -> {
                val fb = buf.asFloatBuffer()
                var idx = 0
                while (fb.remaining() >= safeChannels && idx < maxAcceptFrames) {
                    var sum = 0.0
                    for (ch in 0 until safeChannels) {
                        sum += fb.get().toDouble()
                    }
                    if (idx >= skipFrames) {
                        resampler.push(sum / safeChannels, safeSrcRate)
                        accepted++
                    }
                    idx++
                }
            }

            AudioFormat.ENCODING_PCM_8BIT -> {
                var idx = 0
                while (buf.remaining() >= safeChannels && idx < maxAcceptFrames) {
                    var sum = 0.0
                    for (ch in 0 until safeChannels) {
                        val unsigned = buf.get().toInt() and 0xFF
                        sum += (unsigned - 128) / 128.0
                    }
                    if (idx >= skipFrames) {
                        resampler.push(sum / safeChannels, safeSrcRate)
                        accepted++
                    }
                    idx++
                }
            }

            else -> {
                val sb = buf.asShortBuffer()
                var idx = 0
                while (sb.remaining() >= safeChannels && idx < maxAcceptFrames) {
                    var sum = 0.0
                    for (ch in 0 until safeChannels) {
                        sum += sb.get().toDouble() / 32768.0
                    }
                    if (idx >= skipFrames) {
                        resampler.push(sum / safeChannels, safeSrcRate)
                        accepted++
                    }
                    idx++
                }
            }
        }
        return accepted
    }

    /**
     * 2nd-order Butterworth anti-aliasing low-pass biquad (when downsampling)
     * paired with fractional-phase linear interpolation so 44.1/48 kHz -> 16 kHz
     * avoids aliasing foldback and boxcar phase jitter.
     */
    private class AntiAliasLinearResampler(private val targetRate: Int) {
        private val out = ByteArrayOutputStream()
        private var configuredSrcRate = -1
        private var useLpf = false

        // Biquad coefficients & Direct Form II state
        private var b0 = 1.0
        private var b1 = 0.0
        private var b2 = 0.0
        private var a1 = 0.0
        private var a2 = 0.0
        private var z1 = 0.0
        private var z2 = 0.0

        private var hasFirstSample = false
        private var prevFiltered = 0.0
        private var srcSampleIndex = 0L
        private var nextOutputPos = 0.0

        private fun configureFilter(srcRate: Int) {
            configuredSrcRate = srcRate
            if (srcRate <= targetRate) {
                useLpf = false
                return
            }
            useLpf = true
            val cutoff = 0.42 * targetRate.toDouble()
            val omega = 2.0 * PI * cutoff / srcRate.toDouble()
            val cosW = cos(omega)
            val sinW = sin(omega)
            val alpha = sinW / sqrt(2.0) // Butterworth Q = 0.7071
            val a0 = 1.0 + alpha
            b0 = ((1.0 - cosW) * 0.5) / a0
            b1 = (1.0 - cosW) / a0
            b2 = b0
            a1 = (-2.0 * cosW) / a0
            a2 = (1.0 - alpha) / a0
        }

        private fun applyBiquad(x: Double): Double {
            if (!useLpf) return x
            val y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            return y
        }

        fun push(sample: Double, srcRate: Int) {
            val safeSrc = max(1, srcRate)
            if (safeSrc != configuredSrcRate) {
                configureFilter(safeSrc)
            }
            val filtered = applyBiquad(sample)
            val step = safeSrc.toDouble() / targetRate.toDouble()

            if (!hasFirstSample) {
                hasFirstSample = true
                prevFiltered = filtered
                srcSampleIndex = 0L
                nextOutputPos = 0.0
                emitSample(filtered)
                nextOutputPos += step
                return
            }

            srcSampleIndex++
            val prevIndex = (srcSampleIndex - 1).toDouble()
            val currIndex = srcSampleIndex.toDouble()
            while (nextOutputPos <= currIndex) {
                val frac = (nextOutputPos - prevIndex).coerceIn(0.0, 1.0)
                val interp = prevFiltered + (filtered - prevFiltered) * frac
                emitSample(interp)
                nextOutputPos += step
            }
            prevFiltered = filtered
        }

        fun finish(): ByteArray {
            if (hasFirstSample && nextOutputPos <= srcSampleIndex.toDouble() + 0.5) {
                emitSample(prevFiltered)
            }
            return out.toByteArray()
        }

        private fun emitSample(value: Double) {
            val clamped = value.coerceIn(-1.0, 1.0)
            val pcm = (clamped * 32767.0).roundToInt().coerceIn(-32768, 32767)
            out.write(pcm and 0xFF)
            out.write((pcm ushr 8) and 0xFF)
        }
    }

    override fun onDestroy() {
        releasePreviewPlayer()
        executor.shutdownNow()
        super.onDestroy()
    }
}

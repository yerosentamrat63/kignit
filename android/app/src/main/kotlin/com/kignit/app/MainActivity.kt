package com.kignit.app

import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val channelName = "com.kignit.app/audio_decoder"
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "decodeAudioFile") {
                    val path = call.argument<String>("path")
                    val targetRate = call.argument<Int>("targetSampleRate") ?: 4000
                    if (path.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "Audio file path is required", null)
                        return@setMethodCallHandler
                    }
                    executor.execute {
                        try {
                            val decoded = decodeAudioToMonoPcm16(path, targetRate)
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
                } else if (call.method == "importLegacyPrefs") {
                    result.success(importLegacyPrefsFromFinder())
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun importLegacyPrefsFromFinder(): Map<String, Any?> {
        val result = mutableMapOf<String, Any?>()
        return try {
            val uri = Uri.parse("content://com.kignit.finder.legacy_prefs/all")
            val cursor = contentResolver.query(uri, null, null, null, null) ?: return result
            cursor.use { c ->
                val keyIdx = c.getColumnIndex("key")
                val typeIdx = c.getColumnIndex("type")
                val valIdx = c.getColumnIndex("value")
                while (c.moveToNext()) {
                    val key = c.getString(keyIdx) ?: continue
                    val type = c.getString(typeIdx) ?: "string"
                    val cleanKey = key.removePrefix("flutter.")
                    when (type) {
                        "string" -> result[cleanKey] = c.getString(valIdx)
                        "bool" -> result[cleanKey] = c.getInt(valIdx) != 0
                        "long", "int" -> result[cleanKey] = c.getLong(valIdx)
                    }
                }
            }
            android.util.Log.i("KignitMigration", "Imported ${result.size} legacy keys from com.kignit.finder")
            result
        } catch (_: Exception) {
            result
        }
    }

    private fun decodeAudioToMonoPcm16(
        path: String,
        targetSampleRate: Int
    ): Map<String, Any> {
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

            val downsampler = BlockDownsampler(targetSampleRate)
            var totalSourceFrames = 0L

            if (mime == MediaFormat.MIMETYPE_AUDIO_RAW) {
                val buf = ByteBuffer.allocate(64 * 1024)
                while (true) {
                    buf.clear()
                    val sampleSize = extractor.readSampleData(buf, 0)
                    if (sampleSize < 0) break
                    buf.limit(sampleSize)
                    buf.position(0)
                    val frames = feedMonoSamples(
                        buf = buf,
                        channels = srcChannels,
                        pcmEncoding = pcmEncoding,
                        srcSampleRate = srcSampleRate,
                        downsampler = downsampler
                    )
                    totalSourceFrames += frames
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
                                val sampleSize = extractor.readSampleData(inBuf, 0)
                                if (sampleSize < 0) {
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
                                        extractor.sampleTime,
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
                                    downsampler = downsampler
                                )
                                totalSourceFrames += frames
                            }
                            codec.releaseOutputBuffer(outIdx, false)
                            if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                                sawOutputEos = true
                            }
                        }
                    }
                }
            }

            val pcmBytes = downsampler.finish()
            val duration = if (srcSampleRate > 0) {
                totalSourceFrames.toDouble() / srcSampleRate.toDouble()
            } else {
                0.0
            }

            return mapOf(
                "pcm16" to pcmBytes,
                "sampleRate" to targetSampleRate,
                "duration" to duration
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
        downsampler: BlockDownsampler
    ): Long {
        val safeChannels = max(1, channels)
        buf.order(ByteOrder.LITTLE_ENDIAN)
        var frames = 0L

        when (pcmEncoding) {
            AudioFormat.ENCODING_PCM_FLOAT -> {
                val fb = buf.asFloatBuffer()
                while (fb.remaining() >= safeChannels) {
                    var sum = 0.0
                    for (ch in 0 until safeChannels) {
                        sum += fb.get().toDouble()
                    }
                    downsampler.push(sum / safeChannels, srcSampleRate)
                    frames++
                }
            }

            AudioFormat.ENCODING_PCM_8BIT -> {
                while (buf.remaining() >= safeChannels) {
                    var sum = 0.0
                    for (ch in 0 until safeChannels) {
                        val unsigned = buf.get().toInt() and 0xFF
                        sum += (unsigned - 128) / 128.0
                    }
                    downsampler.push(sum / safeChannels, srcSampleRate)
                    frames++
                }
            }

            else -> {
                val sb = buf.asShortBuffer()
                while (sb.remaining() >= safeChannels) {
                    var sum = 0.0
                    for (ch in 0 until safeChannels) {
                        sum += sb.get().toDouble() / 32768.0
                    }
                    downsampler.push(sum / safeChannels, srcSampleRate)
                    frames++
                }
            }
        }
        return frames
    }

    private class BlockDownsampler(private val targetRate: Int) {
        private val out = ByteArrayOutputStream()
        private var acc = 0.0
        private var count = 0
        private var phase = 0.0

        fun push(sample: Double, srcRate: Int) {
            val safeSrc = max(1, srcRate)
            acc += sample
            count++
            phase += targetRate.toDouble() / safeSrc.toDouble()
            if (phase >= 1.0) {
                phase -= 1.0
                val avg = (acc / count).coerceIn(-1.0, 1.0)
                writeInt16((avg * 32767.0).roundToInt())
                acc = 0.0
                count = 0
            }
        }

        fun finish(): ByteArray {
            if (count > 0) {
                val avg = (acc / count).coerceIn(-1.0, 1.0)
                writeInt16((avg * 32767.0).roundToInt())
                acc = 0.0
                count = 0
            }
            return out.toByteArray()
        }

        private fun writeInt16(value: Int) {
            val clamped = value.coerceIn(-32768, 32767)
            out.write(clamped and 0xFF)
            out.write((clamped ushr 8) and 0xFF)
        }
    }

    override fun onDestroy() {
        executor.shutdownNow()
        super.onDestroy()
    }
}

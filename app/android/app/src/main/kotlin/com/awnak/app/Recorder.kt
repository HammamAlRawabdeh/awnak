package com.awnak.app

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaCodec
import android.media.MediaFormat
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread

/** Records speech as raw 8 kHz sound and packs it as AMR, the only format the watch plays. */
class Recorder(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private companion object {
        const val RATE = 8000
        const val PERMISSION = 7301
    }

    private val main = Handler(Looper.getMainLooper())
    private var asking: MethodChannel.Result? = null
    private var worker: Thread? = null
    private val sound = ByteArrayOutputStream()
    @Volatile private var recording = false

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> when {
                activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED -> start(result)
                asking != null -> result.error("busy", null, null)
                else -> {
                    asking = result
                    activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), PERMISSION)
                }
            }
            "stop" -> thread {
                finish()
                reply(result) { sound.toByteArray() }
            }
            "encode" -> thread { reply(result) { encode(call.arguments as ByteArray) } }
            else -> result.notImplemented()
        }
    }

    fun onPermission(code: Int, granted: IntArray) {
        if (code != PERMISSION) return
        val result = asking ?: return
        asking = null
        if (granted.firstOrNull() == PackageManager.PERMISSION_GRANTED) start(result) else result.error("denied", null, null)
    }

    private fun reply(result: MethodChannel.Result, work: () -> ByteArray) {
        val answer = runCatching(work)
        main.post { answer.fold({ result.success(it) }, { result.error("failed", it.toString(), null) }) }
    }

    private fun start(result: MethodChannel.Result) {
        finish()
        val size = maxOf(AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT), RATE)
        val mic = try {
            AudioRecord(MediaRecorder.AudioSource.MIC, RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, size)
                .also { it.startRecording() }
        } catch (e: Exception) {
            return result.error("failed", e.toString(), null)
        }
        if (mic.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
            mic.release()
            return result.error("failed", "the microphone is in use", null)
        }
        sound.reset()
        recording = true
        worker = thread {
            val part = ByteArray(RATE / 5)
            // The app stops after 10 seconds. This limit is for when it cannot.
            while (recording && sound.size() < RATE * 2 * 15) {
                val read = mic.read(part, 0, part.size)
                if (read <= 0) break
                sound.write(part, 0, read)
            }
            mic.stop()
            mic.release()
        }
        result.success(null)
    }

    fun finish() {
        recording = false
        worker?.join()
        worker = null
    }

    private fun encode(pcm: ByteArray): ByteArray {
        val out = ByteArrayOutputStream().apply { write("#!AMR\n".toByteArray()) }
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AMR_NB, RATE, 1)
        format.setInteger(MediaFormat.KEY_BIT_RATE, 12200)
        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AMR_NB)
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            val info = MediaCodec.BufferInfo()
            var sent = 0
            var allSent = false
            while (true) {
                if (!allSent) {
                    val i = codec.dequeueInputBuffer(10_000)
                    if (i >= 0) {
                        val buffer = codec.getInputBuffer(i)!!
                        val n = minOf(buffer.remaining() and 1.inv(), pcm.size - sent)
                        buffer.put(pcm, sent, n)
                        val time = sent / 2 * 1_000_000L / RATE
                        sent += n
                        allSent = sent >= pcm.size
                        codec.queueInputBuffer(i, 0, n, time, if (allSent) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
                    }
                }
                val o = codec.dequeueOutputBuffer(info, 10_000)
                if (o < 0) continue
                if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                    val data = ByteArray(info.size)
                    codec.getOutputBuffer(o)!!.apply { position(info.offset) }.get(data)
                    out.write(data)
                }
                codec.releaseOutputBuffer(o, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
            }
        } finally {
            codec.release()
        }
        return out.toByteArray()
    }
}

package com.minimeeting.mnr_flutter

import android.content.Context
import android.os.Process
import android.os.SystemClock
import java.io.File
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.TimeUnit
import java.util.zip.ZipInputStream
import org.json.JSONObject
import org.vosk.LibVosk
import org.vosk.LogLevel
import org.vosk.Model
import org.vosk.Recognizer

/** One native model. Local speech and each remote speaker have separate decoders. */
internal class VietnameseSpeech(
    private val context: Context,
    private val status: (String) -> Unit,
    private val result: (Boolean, String) -> Unit,
) : AutoCloseable {
    private data class Input(val key: String, val samples: ShortArray, val time: Long)

    private class Decoder(val recognizer: Recognizer, var last: Long, var loud: Long)

    private val queue = ArrayBlockingQueue<Input>(36)
    @Volatile private var closed = false
    @Volatile private var valid = emptySet<String>()
    private var thread: Thread? = null

    fun sources(keys: Set<String>) {
        valid = keys
    }

    fun offer(key: String, pcm: ShortArray, now: Long) {
        if (closed || key !in valid) return
        if (thread == null) {
            status("loading")
            thread = Thread(::run, "mmr-speech").also { it.start() }
        }
        val input = Input(key, MeetingPcm.speech(pcm), now)
        if (!queue.offer(input)) {
            queue.poll()
            queue.offer(input)
        }
    }

    private fun run() {
        Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
        val decoders = mutableMapOf<String, Decoder>()
        var model: Model? = null
        try {
            val directory = unpack(context)
            if (closed) return
            status("initializing")
            LibVosk.setLogLevel(LogLevel.WARNINGS)
            model = Model(directory.path)
            if (closed) return
            queue.clear()
            status("active")
            while (!closed) {
                val item = queue.poll(150, TimeUnit.MILLISECONDS)
                val now = SystemClock.elapsedRealtime()
                decoders.entries.removeAll { (k, v) ->
                    val remove = k !in valid || now - v.last > 1800
                    if (remove) v.recognizer.close()
                    remove
                }
                if (item == null || item.key !in valid || now - item.time > 720) continue
                val key = item.key
                val loud = !MeetingPcm.quiet(item.samples)
                var decoder = decoders[key]
                if (decoder == null) {
                    if (!loud) continue
                    if (key != "MIC" && decoders.keys.count { it != "MIC" } >= 2) {
                        val idle =
                            decoders.entries
                                .filter { it.key != "MIC" }
                                .minByOrNull { it.value.loud } ?: continue
                        if (now - idle.value.loud < 900) continue
                        decoders.remove(idle.key)?.recognizer?.close()
                    }
                    decoder = Decoder(Recognizer(model, 16000f), item.time, item.time)
                    decoders[key] = decoder
                }
                if (item.time - decoder.last > 180) decoder.recognizer.reset()
                if (loud) decoder.loud = item.time
                decoder.last = item.time
                if (!loud && item.time - decoder.loud > 1300) continue
                if (decoder.recognizer.acceptWaveForm(item.samples, item.samples.size)) {
                    val text = JSONObject(decoder.recognizer.result).optString("text").trim()
                    if (!closed && text.isNotEmpty() && key in valid) result(key == "MIC", text)
                }
            }
        } catch (e: Exception) {
            if (!closed) status("error")
        } catch (e: LinkageError) {
            if (!closed) status("error")
        } finally {
            closed = true
            queue.clear()
            decoders.values.forEach { it.recognizer.close() }
            model?.close()
        }
    }

    override fun close() {
        closed = true
        queue.clear()
        valid = emptySet()
    }

    companion object {
        // The packaged ZIP is verified by verifyVoiceModel. Only model data goes to disk.
        @Synchronized
        fun unpack(context: Context): File {
            val dir = File(context.noBackupFilesDir, "vosk-vn-0.4-efe5c849")
            val marker = File(dir, ".complete")
            if (
                marker.isFile &&
                    File(dir, "am/final.mdl").isFile &&
                    File(dir, "graph/HCLr.fst").isFile
            )
                return dir
            dir.mkdirs()
            marker.delete()
            var total = 0L
            ZipInputStream(context.assets.open("vosk-vn.zip").buffered()).use { zip ->
                while (true) {
                    val entry = zip.nextEntry ?: break
                    if (entry.isDirectory) continue
                    require(entry.name.startsWith("vosk-model-small-vn-0.4/"))
                    val out = File(dir, entry.name.substringAfter('/'))
                    require(out.canonicalPath.startsWith(dir.canonicalPath + "/"))
                    out.parentFile?.mkdirs()
                    total += out.outputStream().buffered().use { zip.copyTo(it) }
                    zip.closeEntry()
                }
            }
            check(total == 53290365L)
            marker.createNewFile()
            return dir
        }
    }
}

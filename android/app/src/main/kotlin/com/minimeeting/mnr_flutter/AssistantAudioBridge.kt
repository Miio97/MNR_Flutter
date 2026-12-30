package com.minimeeting.mnr_flutter

import android.content.Context
import android.os.*
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.audio.LocalAudioTrack
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.ArrayBlockingQueue
import org.webrtc.AudioTrack
import org.webrtc.AudioTrackSink

/** A WebRTC sink owns no hardware. Only the existing local mic has an empty peer id. */
private class SampleTap(
    val source: Map<String, String>,
    val track: AudioTrack,
    val local: LocalAudioTrack?,
) : AudioTrackSink {
    val kind = source.getValue("kind")
    val key = if (local != null) "MIC" else source.getValue("peer") + "/" + source.getValue("id")

    private data class Raw(val time: Long, val pcm: ShortArray, val hz: Int, val channels: Int)

    private val pending = ArrayBlockingQueue<Raw>(20)
    private var partial = ShortArray(0)
    @Volatile private var closed = false
    @Volatile
    var collecting = false
        set(value) {
            if (field == value) return
            if (value && !closed) {
                if (local != null) local.addSink(this) else track.addSink(this)
            } else {
                runCatching {
                    if (local != null) local.removeSink(this)
                    else if (!track.isDisposed) track.removeSink(this)
                }
            }
            field = value
            if (!value) clear()
        }

    @Volatile var dropped = false
    private var muted = false

    fun mute(on: Boolean) {
        if (local == null && !track.isDisposed && muted != on) {
            track.setVolume(if (on) 0.0 else 1.0)
            muted = on
        }
    }

    override fun onData(
        buffer: ByteBuffer,
        bitsPerSample: Int,
        sampleRate: Int,
        channels: Int,
        frames: Int,
        timestamp: Long,
    ) {
        if (
            closed ||
                !collecting ||
                bitsPerSample != 16 ||
                channels !in 1..2 ||
                sampleRate !in 8000..192000 ||
                frames !in 1..(sampleRate / 10) ||
                buffer.remaining() < frames * channels * 2
        )
            return
        val pcm = ShortArray(frames * channels)
        buffer.duplicate().order(ByteOrder.nativeOrder()).asShortBuffer().get(pcm)
        val input = Raw(SystemClock.elapsedRealtime(), pcm, sampleRate, channels)
        if (!pending.offer(input)) {
            pending.poll()
            pending.offer(input)
            dropped = true
        }
    }

    fun next(now: Long): ShortArray? {
        if (!collecting) return null
        while (partial.size < 960) {
            val chunk = pending.poll() ?: return null
            if (now - chunk.time > 200) {
                partial = ShortArray(0)
                dropped = true
                continue
            }
            val pcm = MeetingPcm.resample(chunk.pcm, chunk.hz, chunk.channels)
            partial = if (partial.isEmpty()) pcm else partial + pcm
        }
        val block = if (partial.size == 960) partial else partial.copyOf(960)
        partial = partial.copyOfRange(960, partial.size)
        return block
    }

    fun clear() {
        pending.clear()
        partial = ShortArray(0)
    }

    fun detach() {
        closed = true
        runCatching { mute(false) }
        collecting = false
        clear()
    }
}

internal class AssistantAudioBridge(
    private val engine: FlutterEngine,
    private val context: Context,
) {
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "mmr/assistant")
    private val main = Handler(Looper.getMainLooper())
    private var current: Session? = null

    init {
        channel.setMethodCallHandler { call, result ->
            val id = call.argument<Number>("id")?.toLong()
            val gen = call.argument<Number>("generation")?.toLong()
            if (id == null || gen == null) {
                result.error("INVALID_SESSION", null, null)
                return@setMethodCallHandler
            }
            if (call.method == "configure" && current?.id != id) {
                current?.close()
                val plugin =
                    engine.plugins.get(FlutterWebRTCPlugin::class.java) as? FlutterWebRTCPlugin
                if (plugin == null) {
                    result.error("NO_WEBRTC", null, null)
                    return@setMethodCallHandler
                }
                current = Session(id, plugin)
            }
            val s = current
            if (s?.id == id) {
                if (call.method == "dispose") {
                    current = null
                    s.close()
                } else s.command(call.method, gen, call.arguments as Map<*, *>)
            }
            result.success(null)
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        current?.close()
        current = null
    }

    private inner class Session(val id: Long, val plugin: FlutterWebRTCPlugin) {
        private val thread = HandlerThread("mmr-catchup").apply { start() }
        private val worker = Handler(thread.looper)
        private val power = context.getSystemService(PowerManager::class.java)
        private val inputs = mutableMapOf<String, SampleTap>()
        private val player = MeetingReplay { on -> inputs.values.forEach { it.mute(on) } }
        @Volatile private var closed = false
        @Volatile private var generation = 0L
        private var speech: VietnameseSpeech? = null
        private var next = 0L
        private var epoch = 0L
        private var online = false
        private var storing = false
        private var allowed = false
        private var lastReport = 0L
        private var lastHeat = 0L
        private var hot = false
        private var voice = "off"
        private val clock
            get() = SystemClock.elapsedRealtime()

        private fun event(name: String, args: Map<String, Any>) {
            val g = generation
            main.post {
                if (!closed && current === this && generation == g)
                    channel.invokeMethod(name, args + mapOf("id" to id, "generation" to g))
            }
        }

        private fun report() {
            val ring = player.ring
            event(
                "state",
                mapOf(
                    "storing" to storing,
                    "playing" to player.playing,
                    "replay" to player.replay,
                    "length" to ring.duration,
                    "cursor" to
                        if (player.replay) (player.cursor - ring.first).coerceAtLeast(0) else 0L,
                    "gaps" to ring.gaps,
                    "marks" to ring.markers(),
                ),
            )
            lastReport = clock
        }

        private fun error(text: String) = event("error", mapOf("message" to text))

        private fun voiceState(name: String) {
            voice = name
            event("voice", mapOf("state" to name))
        }

        private fun updateCollection() {
            for (tap in inputs.values) {
                tap.collecting =
                    storing && tap.local == null || speech != null && tap.kind != "SCREEN_AUDIO"
            }
        }

        private fun stopSpeech() {
            speech?.close()
            speech = null
            updateCollection()
        }

        private fun setSpeech(on: Boolean) {
            val keys = inputs.values.filter { it.kind != "SCREEN_AUDIO" }.map { it.key }.toSet()
            if (!on || keys.isEmpty() || hot) {
                stopSpeech()
                voiceState(if (!on) "off" else if (hot) "hot" else "waiting")
            } else {
                if (speech == null) {
                    voiceState("waiting")
                    lateinit var v: VietnameseSpeech
                    v =
                        VietnameseSpeech(
                            context,
                            { state -> worker.post { if (speech === v) voiceState(state) } },
                            { own, text ->
                                worker.post {
                                    if (speech === v && online)
                                        event("speech", mapOf("own" to own, "text" to text))
                                }
                            },
                        )
                    speech = v
                }
                speech?.sources(keys)
                updateCollection()
                voiceState(voice)
            }
        }

        private fun configure(args: Map<*, *>) {
            val newEpoch = (args["epoch"] as Number).toLong()
            val connected = args["online"] == true
            player.speed = (args["speed"] as Number).toFloat()
            player.volume = (args["volume"] as Number).toFloat()
            player.skip = args["skip"] == true
            if (epoch != newEpoch) {
                player.clear()
                inputs.values.forEach { it.clear() }
            }
            epoch = newEpoch
            allowed = args["permitted"] == true && epoch > 0 && epoch % 2 == 1L
            if (!allowed || !connected) {
                player.live()
                if (storing) player.gap()
                if (connected && !allowed) player.clear()
            }
            val record = connected && allowed && args["record"] == true
            if (storing != record) {
                player.finishInput()
                inputs.values.forEach { it.clear() }
            }
            storing = record
            online = connected
            val listen = online && args["speech"] == true
            val self = args["self"]
            @Suppress("UNCHECKED_CAST") val tracks = args["tracks"] as List<Map<String, String>>
            val wanted =
                tracks
                    .filter {
                        val local = it["peer"] == ""
                        online &&
                            !it["id"].isNullOrBlank() &&
                            (if (local) listen && it["source"] == self && it["kind"] == "MIC"
                            else
                                !it["peer"].isNullOrBlank() &&
                                    it["source"] != self &&
                                    (it["kind"] == "AUDIO" && (listen || allowed) ||
                                        it["kind"] == "SCREEN_AUDIO" && allowed))
                    }
                    .associateBy { it.getValue("peer") + "/" + it.getValue("id") }
            inputs.entries.removeAll { (key, tap) ->
                val remove = tap.source != wanted[key] || tap.track.isDisposed
                if (remove) tap.detach()
                remove
            }
            for ((key, source) in wanted) {
                if (inputs.containsKey(key)) continue
                val peer = source.getValue("peer")
                val trackId = source.getValue("id")
                val local =
                    if (peer.isEmpty()) plugin.getLocalTrack(trackId) as? LocalAudioTrack else null
                val track =
                    if (peer.isEmpty()) local?.track else plugin.getTrackForId(trackId, peer)
                if (track !is AudioTrack || track.isDisposed || !track.enabled()) {
                    if (player.replay) player.live()
                    error("Nguồn âm thanh đã thay đổi. Hãy thử lại.")
                    continue
                }
                val tap = SampleTap(source, track, local)
                inputs[key] = tap
                tap.mute(player.replay)
            }
            setSpeech(listen)
        }

        private val loop =
            object : Runnable {
                override fun run() {
                    if (closed) return
                    val now = clock
                    try {
                        if (now - lastHeat >= 3000) {
                            lastHeat = now
                            val over =
                                Build.VERSION.SDK_INT >= 29 &&
                                    power.currentThermalStatus >= PowerManager.THERMAL_STATUS_SEVERE
                            if (over != hot) {
                                hot = over
                                if (hot && speech != null) {
                                    stopSpeech()
                                    voiceState("hot")
                                }
                                if (!hot && voice == "hot") setSpeech(true)
                            }
                        }
                        if (now - next > 200) {
                            if (storing && next != 0L) player.gap()
                            next = now
                        }
                        if (online && now >= next && (storing || speech != null)) {
                            val blocks = ArrayList<ShortArray>()
                            var dropped = false
                            for (tap in inputs.values) {
                                val pcm = tap.next(now) ?: continue
                                if (tap.dropped) {
                                    dropped = true
                                    tap.dropped = false
                                }
                                if (tap.kind != "SCREEN_AUDIO") speech?.offer(tap.key, pcm, now)
                                if (storing && tap.local == null) blocks.add(pcm)
                            }
                            if (storing) {
                                if (dropped) player.gap()
                                if (blocks.isNotEmpty()) player.encode(next, MeetingPcm.mix(blocks))
                            }
                            next += 20
                        } else if (!storing && speech == null) next = now
                        val hadData = player.ring.count > 0
                        val wasReplaying = player.replay
                        player.tick(now)
                        if (
                            hadData && player.ring.count == 0 ||
                                wasReplaying != player.replay ||
                                now - lastReport >= 400 &&
                                    (storing || player.replay || player.ring.count > 0)
                        )
                            report()
                    } catch (e: Exception) {
                        fail()
                    }
                    schedule()
                }
            }

        private fun schedule() {
            worker.removeCallbacks(loop)
            if (closed) return
            if (storing || speech != null || player.playing)
                worker.postDelayed(loop, (next - clock).coerceIn(2, 20))
            else if (player.ring.count > 0 || voice == "hot") worker.postDelayed(loop, 500)
        }

        private fun fail() {
            player.live()
            player.finishInput()
            storing = false
            updateCollection()
            error("Không xử lý được âm thanh nghe bù. Kiểm tra hỗ trợ Opus và thiết bị phát.")
            report()
        }

        fun command(name: String, gen: Long, args: Map<*, *>) {
            worker.post {
                if (closed || gen < generation) return@post
                generation = gen
                val value = args["value"] as? Number
                try {
                    player.ring.trim(clock)
                    when {
                        name == "configure" -> configure(args)
                        name == "clear" -> {
                            storing = false
                            updateCollection()
                            player.clear()
                            inputs.values.forEach { it.clear() }
                        }
                        !online || !allowed -> return@post
                        name == "play" -> player.play(clock)
                        name == "pause" -> player.pause()
                        name == "seek" -> player.seek(value!!.toLong(), clock)
                        name == "live" -> player.live()
                        name == "skip" -> player.skip = value?.toInt() == 1
                        name == "speed" -> player.speed = value!!.toFloat()
                        name == "volume" -> player.volume = value!!.toFloat()
                        name == "mark" && storing ->
                            player.ring.mark(clock, args["label"].toString())
                    }
                    report()
                } catch (e: Exception) {
                    fail()
                }
                schedule()
            }
        }

        fun close() {
            closed = true
            worker.removeCallbacksAndMessages(null)
            worker.post {
                stopSpeech()
                player.clear()
                inputs.values.forEach { it.detach() }
                inputs.clear()
                thread.quitSafely()
            }
        }
    }
}

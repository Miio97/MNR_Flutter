package com.minimeeting.mnr_flutter

import java.util.ArrayDeque
import kotlin.math.abs

/** Mono PCM16, 20 ms per block. No disk or platform dependencies. */
internal object MeetingPcm {
    const val BLOCK = 960

    fun resample(samples: ShortArray, rate: Int, channels: Int): ShortArray {
        require(rate in 8000..192000 && channels in 1..2 && samples.size >= channels)
        val frames = samples.size / channels
        fun mono(i: Int) =
            if (channels == 1) samples[i].toInt()
            else (samples[2 * i].toInt() + samples[2 * i + 1]) / 2
        if (rate == 48000 && channels == 1) return samples
        return ShortArray((frames * 48000 + rate / 2) / rate) {
            val pos = it.toLong() * rate
            val a = (pos / 48000).toInt().coerceAtMost(frames - 1)
            val f = (pos % 48000).toInt()
            ((mono(a) * (48000 - f) + mono(minOf(a + 1, frames - 1)) * f) / 48000).toShort()
        }
    }

    fun speech(block: ShortArray) =
        ShortArray(block.size / 3) {
            val i = it * 3
            ((block[i].toInt() + block[i + 1] + block[i + 2]) / 3).toShort()
        }

    fun mix(blocks: Collection<ShortArray>) =
        ShortArray(BLOCK) { i ->
            var sum = 0
            for (b in blocks) sum += b[i].toInt()
            sum.coerceIn(-32768, 32767).toShort()
        }

    fun quiet(block: ShortArray) = block.none { abs(it.toInt()) > 320 }
}

internal class CatchUpBuffer {
    data class Packet(val time: Long, val data: ByteArray, val quiet: Boolean)

    private class Page(val start: Long) {
        val packets = ArrayList<Packet>(50)
        var size = 0
    }

    private val pages = ArrayDeque<Page>()
    private val marks = ArrayDeque<Pair<Long, String>>()
    var bytes = 0
        private set

    val count
        get() = pages.size

    val first
        get() = pages.peekFirst()?.start ?: 0L

    val end
        get() = pages.peekLast()?.packets?.lastOrNull()?.let { it.time + 20 } ?: 0L

    val duration
        get() = (end - first).coerceAtLeast(0)

    fun append(packet: Packet) {
        if (packet.data.isEmpty() || packet.time < end) return
        if (
            pages.isEmpty() ||
                packet.time - pages.last.start >= 1000 ||
                pages.last.packets.size >= 50
        )
            pages.add(Page(packet.time))
        pages.last.packets.add(packet)
        pages.last.size += packet.data.size
        bytes += packet.data.size
        trim(packet.time + 20)
    }

    fun trim(now: Long) {
        while (
            pages.isNotEmpty() && (now - first > 600000 || bytes > 3000000 || pages.size > 600)
        ) {
            val old = pages.removeFirst()
            bytes -= old.size
            old.packets.forEach { it.data.fill(0) }
        }
        while (marks.isNotEmpty() && (pages.isEmpty() || marks.first.first < first)) marks
            .removeFirst()
    }

    fun clear() {
        pages.forEach { p -> p.packets.forEach { it.data.fill(0) } }
        pages.clear()
        marks.clear()
        bytes = 0
    }

    fun mark(time: Long, label: String) {
        if (pages.isEmpty()) return
        if (marks.size >= 256) marks.removeFirst()
        marks.add(time to label)
    }

    fun markers() =
        marks.map { mapOf("label" to it.second, "offset" to (it.first - first).coerceAtLeast(0)) }

    val gaps
        get() = marks.count { it.second == "Gián đoạn" }

    fun next(time: Long): Packet? {
        for (page in pages) {
            if (page.packets.last().time < time) continue
            return page.packets.firstOrNull { it.time >= time }
        }
        return null
    }
}

package com.minimeeting.mnr_flutter

import android.Manifest
import android.annotation.TargetApi
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.projection.MediaProjection
import android.os.Handler
import android.os.Process
import android.os.SystemClock
import io.flutter.plugin.common.MethodChannel
import org.webrtc.*
import org.webrtc.audio.JavaAudioDeviceModule
import java.util.concurrent.atomic.AtomicBoolean

/** Send-only SCREEN_AUDIO. All peer operations run on main, PCM runs on WebRTC's input thread. */
internal class PlaybackPeer(val id: Int, private val main: Handler, private val failed: () -> Unit) :
    PeerConnection.Observer {
    private var input: AudioRecord? = null
    private var module: JavaAudioDeviceModule? = null
    private var factory: PeerConnectionFactory? = null
    private var source: AudioSource? = null
    private var track: AudioTrack? = null
    private var pc: PeerConnection? = null
    private var offerResult: MethodChannel.Result? = null
    private var answerResult: MethodChannel.Result? = null
    private val stopped = AtomicBoolean()
    private val finishOffer = Runnable {
        val result = offerResult ?: return@Runnable
        val sdp = pc?.localDescription?.description ?: return@Runnable
        offerResult = null
        result.success(sdp)
    }

    @TargetApi(29)
    private fun openInput(context: Context, projection: MediaProjection): AudioRecord {
        check(context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED)
        val capture = AudioPlaybackCaptureConfiguration.Builder(projection)
            .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
            .addMatchingUsage(AudioAttributes.USAGE_GAME)
            .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
            .excludeUid(Process.myUid())
            .build()
        val format = AudioFormat.Builder()
            .setChannelMask(AudioFormat.CHANNEL_IN_MONO)
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setSampleRate(48000)
            .build()
        val min = AudioRecord.getMinBufferSize(48000, format.channelMask, format.encoding)
        check(min > 0)
        val record = AudioRecord.Builder()
            .setAudioFormat(format)
            .setBufferSizeInBytes(maxOf(min * 2, 960 * 8))
            .setAudioPlaybackCaptureConfig(capture)
            .build()
        input = record
        check(record.state == AudioRecord.STATE_INITIALIZED)
        record.startRecording()
        check(record.recordingState == AudioRecord.RECORDSTATE_RECORDING)
        return record
    }

    @TargetApi(29)
    fun offer(context: Context, projection: MediaProjection, ice: List<Map<String, Any?>>,
              relay: Boolean, result: MethodChannel.Result) {
        val record = openInput(context, projection)
        val device = JavaAudioDeviceModule.builder(context)
            .setSampleRate(48000)
            .setUseStereoInput(false)
            .setUseHardwareAcousticEchoCanceler(false)
            .setUseHardwareNoiseSuppressor(false)
            .setAudioBufferCallback { buffer, _, _, _, _, _ ->
                // The external-input mode supplies a zeroed direct buffer every 10 ms.
                // AudioRecord.read starts at offset zero and does not advance position.
                buffer.clear()
                val size = buffer.capacity()
                val n = if (stopped.get()) -1 else try {
                    record.read(buffer, size, AudioRecord.READ_BLOCKING)
                } catch (_: IllegalStateException) { -1 }
                if (n < size) {
                    buffer.position(maxOf(n, 0))
                    while (buffer.hasRemaining()) buffer.put(0)
                    if (n <= 0) {
                        fail()
                        SystemClock.sleep(10)
                    }
                }
                buffer.clear()
                System.nanoTime()
            }
            .createAudioDeviceModule()
        module = device
        // Never open the WebRTC microphone for this peer.
        device.setAudioRecordEnabled(false)
        val owner = PeerConnectionFactory.builder().setAudioDeviceModule(device).createPeerConnectionFactory()
        factory = owner
        val constraints = MediaConstraints()
        for (key in listOf("googEchoCancellation", "googAutoGainControl", "googNoiseSuppression")) {
            constraints.mandatory.add(MediaConstraints.KeyValuePair(key, "false"))
        }
        val audio = owner.createAudioSource(constraints)
        source = audio
        val outgoing = owner.createAudioTrack("playback-$id", audio)
        track = outgoing
        val servers = ice.mapNotNull { spec ->
            val urls = when (val urls = spec["urls"]) {
                is String -> listOf(urls)
                is List<*> -> urls.filterIsInstance<String>()
                else -> emptyList()
            }
            if (urls.isEmpty()) return@mapNotNull null
            PeerConnection.IceServer.builder(urls)
                .setUsername(spec["username"] as? String ?: "")
                .setPassword(spec["credential"] as? String ?: "")
                .createIceServer()
        }
        val config = PeerConnection.RTCConfiguration(servers).apply {
            sdpSemantics = PeerConnection.SdpSemantics.UNIFIED_PLAN
            if (relay) iceTransportsType = PeerConnection.IceTransportsType.RELAY
        }
        val connection = checkNotNull(owner.createPeerConnection(config, this))
        pc = connection
        connection.addTransceiver(outgoing, RtpTransceiver.RtpTransceiverInit(
            RtpTransceiver.RtpTransceiverDirection.SEND_ONLY, listOf("screen-$id")))
        connection.createOffer(Description(false), MediaConstraints())
        offerResult = result
    }

    fun answer(sdp: String, result: MethodChannel.Result) {
        check(answerResult == null)
        checkNotNull(pc).setRemoteDescription(Description(true),
            SessionDescription(SessionDescription.Type.ANSWER, sdp))
        answerResult = result
    }

    private inner class Description(private val remote: Boolean) : SdpObserver {
        override fun onCreateSuccess(description: SessionDescription) {
            main.post {
                if (!stopped.get()) pc?.setLocalDescription(this, description)
            }
        }
        override fun onSetSuccess() {
            main.post {
                if (stopped.get()) return@post
                if (remote) {
                    answerResult?.success(null)
                    answerResult = null
                } else if (offerResult != null) {
                    // Signaling expects one SDP including ICE candidates.
                    main.postDelayed(finishOffer, 4000)
                }
            }
        }
        override fun onCreateFailure(message: String) = fail()
        override fun onSetFailure(message: String) = fail()
    }

    private fun fail() {
        if (stopped.compareAndSet(false, true)) main.post { failed() }
    }

    fun close() {
        stopped.set(true)
        main.removeCallbacks(finishOffer)
        offerResult?.error("SCREEN_PLAYBACK", "Offer cancelled", null)
        answerResult?.error("SCREEN_PLAYBACK", "Answer cancelled", null)
        offerResult = null
        answerResult = null
        runCatching { input?.stop() }
        pc?.dispose()
        pc = null
        track?.dispose()
        source?.dispose()
        factory?.dispose()
        module?.release()
        input?.release()
    }

    override fun onIceGatheringChange(state: PeerConnection.IceGatheringState) {
        if (state == PeerConnection.IceGatheringState.COMPLETE) main.post(finishOffer)
    }
    override fun onConnectionChange(state: PeerConnection.PeerConnectionState) {
        if (state == PeerConnection.PeerConnectionState.FAILED) fail()
    }
    override fun onSignalingChange(state: PeerConnection.SignalingState) {}
    override fun onIceConnectionChange(state: PeerConnection.IceConnectionState) {}
    override fun onIceConnectionReceivingChange(receiving: Boolean) {}
    override fun onIceCandidate(candidate: IceCandidate) {}
    override fun onIceCandidatesRemoved(candidates: Array<out IceCandidate>) {}
    override fun onAddStream(stream: MediaStream) {}
    override fun onRemoveStream(stream: MediaStream) {}
    override fun onDataChannel(channel: DataChannel) {}
    override fun onRenegotiationNeeded() {}
}

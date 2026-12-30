package com.minimeeting.mnr_flutter;

import android.app.Activity;
import android.os.Bundle;
import android.os.SystemClock;
import android.util.Log;
import java.util.Arrays;
import java.util.concurrent.atomic.AtomicBoolean;
import kotlin.Unit;
import org.vosk.LibVosk;
import org.vosk.LogLevel;
import org.vosk.Model;
import org.vosk.Recognizer;

/** Standalone emulator test. Never packaged in the meeting app. */
public final class AssistantProbe extends Activity {
    private static final String TAG = "MMR-AssistantProbe";

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        new Thread(() -> {
            try {
                verifyPcmAndWindow();
                verifyReplay();
                verifyModel();
                Log.i(TAG, "PASS");
            } catch (Throwable e) {
                Log.e(TAG, "FAIL", e);
            } finally {
                runOnUiThread(this::finish);
            }
        }).start();
    }

    private static void check(boolean value) {
        if (!value) throw new AssertionError();
    }

    private static void verifyPcmAndWindow() {
        MeetingPcm pcm = MeetingPcm.INSTANCE;
        short[] stereo = new short[640];
        for (int i=0; i<640; i+=2) {
            stereo[i] = 10000;
            stereo[i+1] = 30000;
        }
        short[] mono = pcm.resample(stereo, 16000, 2);
        check(mono.length == 960 && mono[400] == 20000);
        check(pcm.speech(mono).length == 320);
        check(pcm.mix(Arrays.asList(mono,mono))[450] == 32767);
        check(pcm.quiet(new short[960]) && !pcm.quiet(mono));
        CatchUpBuffer ring = new CatchUpBuffer();
        byte[] first = new byte[]{42};
        for (int i=0; i<7200; i++) {
            long time = i*1000L;
            ring.append(new CatchUpBuffer.Packet(time,i==0?first:new byte[4000],false));
            ring.mark(time,"marker");
            check(ring.getCount()<=600 && ring.getBytes()<=3000000);
        }
        check(first[0]==0 && ring.getCount()==600 && ring.markers().size()==256);
        check(ring.next(0).getTime()==6600000);
        ring.append(new CatchUpBuffer.Packet(7200000,new byte[900000],false));
        check(ring.getBytes()<=3000000 && ring.getFirst()>6600000);
        ring.trim(7800001);
        check(ring.getCount()==0 && ring.next(0)==null && ring.markers().isEmpty());
        Log.i(TAG,"PCM + 7200 pages + byte cap + expiry OK");
    }

    private static long now(){ return SystemClock.elapsedRealtime(); }

    private static void verifyReplay() throws Exception {
        AtomicBoolean muted = new AtomicBoolean();
        MeetingReplay replay = new MeetingReplay(on -> {muted.set(on);return Unit.INSTANCE;});
        replay.setVolume(0f);
        short[] block = new short[960];
        long start=now(), first=0;
        try {
            for (int i=0;i<90;i++) {
                if (i<40) Arrays.fill(block,(short)(i%2==0?800:-800));
                else Arrays.fill(block,(short)0);
                replay.encode(start+20L*i,block);
                if (first==0 && replay.getRing().getCount()>0) first=now()-start;
                Thread.sleep(20);
            }
            check(replay.getRing().getDuration()>=1400);
            replay.gap();
            check(replay.getRing().getGaps()==1);
            Log.i(TAG,"Opus first (ms)="+first+" bytes="+replay.getRing().getBytes());
            for(float speed:new float[]{1f,1.25f,1.5f,2f,2.5f,3f}) {
                replay.setSpeed(speed);
                replay.setSkip(speed>2);
                replay.play(now());
                check(muted.get());
                replay.pause();
                check(muted.get() && !replay.getPlaying());
                replay.seek(120,now());
                replay.play(now());
                long limit=now()+4500;
                long last=now();
                int appended=0;
                while(replay.getPlaying() && now()<limit) {
                    if ((appended<5 || speed==3f) && now()-last>=20) {
                        last=now();
                        replay.encode(last,block);
                        appended++;
                    }
                    replay.tick(now());
                    Thread.sleep(7);
                }
                check(!muted.get() && !replay.getReplay() && appended>0);
                Log.i(TAG,"Playback "+speed+"x OK");
            }
            replay.play(now());
        } finally {
            replay.clear();
        }
        check(!muted.get() && replay.getRing().getBytes()==0);
    }

    private void verifyModel() throws Exception {
        LibVosk.setLogLevel(LogLevel.WARNINGS);
        long started=now();
        String path=VietnameseSpeech.Companion.unpack(this).getPath();
        try(Model model=new Model(path); Recognizer r=new Recognizer(model,16000f)) {
            short[] silence=new short[320];
            for(int i=0;i<50;i++) r.acceptWaveForm(silence,silence.length);
            check(r.getFinalResult()!=null);
        }
        Log.i(TAG,"Vosk VN + recognizer + synthetic input OK (ms)="+(now()-started));
    }
}

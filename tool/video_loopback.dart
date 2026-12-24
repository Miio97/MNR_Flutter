// Manual device test. Both peers are created in the same WebView.
// No authentication, room connection, audio, recording or file output.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:mnr_flutter/services/camera_service.dart';

void main() => runApp(const MaterialApp(home: Probe()));

class Probe extends StatefulWidget {
  const Probe({super.key});
  @override
  State<Probe> createState() => _Probe();
}

class _Probe extends State<Probe> with WidgetsBindingObserver {
  Timer? deadline;
  final trace = <String>[];
  late final c = CameraService(message);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.open().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    deadline?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    c.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) stop();
  }

  void stop() {
    deadline?.cancel();
    c.send('reset');
    c.view?.runJavaScript('window.receiver?.close()');
  }

  void begin() {
    setState(() => started = true);
    deadline = Timer(const Duration(seconds: 45), stop);
    c.start(true);
  }

  bool started = false;
  Future<void> message(Map<String, dynamic> m) async {
    final e = m['event'];
    debugPrint('MMR_PROBE $e ${m['code'] ?? ''}');
    if (!mounted) return;
    setState(() => trace.add('$e ${m['code'] ?? ''}'));
    if (['error', 'probeError', 'closed'].contains(e)) stop();
    if (e == 'ready') {
      await c.send('allowed', true);
      await c.send('recipe', {
        'FILTER': {
          'options': {'brightness': 100},
        },
        'amount': 100,
      });
    }

    if (e == 'camera') {
      await c.send('join', {'self': 'test', 'direct': false, 'iceServers': []});
    }
    if (e == 'signal' && m['type'] == 'VIDEO_PUBLISH') {
      await c.view!.runJavaScript(r"""
      (async()=>{
        const peer = window.receiver = new RTCPeerConnection();
        const video = document.createElement('video');
        video.autoplay=video.muted=video.playsInline=true;
        peer.ontrack=e=>video.srcObject=new MediaStream([e.track]);
        const p=Array.from(pending.keys())[0];
        await peer.setRemoteDescription(tx.localDescription);
        const sdp=await localSdp(peer,true);
        command({op:'reply',data:{id:p,ok:true,body:{sdp}}});
        const wait=ms=>new Promise(ok=>setTimeout(ok,ms));
        await video.play();
        const canvas=document.createElement('canvas');
        const ctx=canvas.getContext('2d',{willReadFrequently:true});
        const avg=()=>{
          ctx.drawImage(video,0,0,32,32);
          const pix=ctx.getImageData(0,0,32,32).data;
          return Math.round(pix.reduce((s,v,i)=>i%4===1?s+v:s,0)/1024);
        };
        await wait(1500);
        const bright=avg();
        await dispatch({op:'recipe',data:{FILTER:{options:{brightness:-100}},amount:100}});
        await wait(1600);
        const dark=avg();
        send({event:'pixels',code:[bright,dark,video.videoWidth,video.videoHeight]});
        await dispatch({op:'recipe',data:{BACKGROUND:{options:{color:'#ff0000'}},amount:100}});
        await wait(8500);
        send({event:'vision',code:[avg(),performance.getEntriesByType('resource').length]});
        peer.close();reset();
        send({event:'closed',code:[local.srcObject===null,tx===null]});
      })().catch(e=>send({event:'probeError',code:e.name}));
      """);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Text(trace.join(' ')),
          if (!started)
            FilledButton(
              onPressed: trace.any((v) => v.startsWith('configured'))
                  ? begin
                  : null,
              child: const Text('Thử camera và WebRTC cục bộ'),
            )
          else
            TextButton(onPressed: stop, child: const Text('Dừng camera')),
          if (c.view != null)
            Expanded(child: WebViewWidget(controller: c.view!)),
        ],
      ),
    ),
  );
}

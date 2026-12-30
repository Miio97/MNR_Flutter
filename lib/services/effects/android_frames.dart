// Android adapter for flutter_webrtc 1.8.0 LocalVideoTrack. JNI references
// never enter the widget tree. Native calls below use the pinned jni ABI.
// ignore_for_file: invalid_use_of_internal_member
import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show PlatformDispatcher;

import 'package:jni/jni.dart';
import 'package:jni/_internal.dart' as bridge;

import 'frame_filter.dart';
import 'jni_methods.dart';

const _trackPath = 'com/cloudwebrtc/webrtc/video/LocalVideoTrack';
const _activityPath = 'com/minimeeting/mnr_flutter/MainActivity';
const _processor =
    r'com/cloudwebrtc/webrtc/video/LocalVideoTrack$ExternalVideoFrameProcessing';
const _frame = 'org/webrtc/VideoFrame';
const _buffer = r'org/webrtc/VideoFrame$Buffer';
const _i420 = r'org/webrtc/VideoFrame$I420Buffer';
const _byte = 'Ljava/nio/ByteBuffer;';

void _ref(JObject object, String action) =>
    method('org/webrtc/RefCounted', action, '()V').call(object, jvoid.type, []);
void _drop(JObject? object) {
  if (object == null) return;
  _ref(object, 'release');
  object.release();
}

final class CameraFrames {
  CameraFrames(this.onFailure);
  void Function(int, bool, double)? onVision;
  final void Function(String) onFailure;
  SendPort? _commands;
  int _serial = 0;
  final _waiting = <int, Completer<void>>{};
  void _finishPending() {
    for (final c in _waiting.values) {
      c.complete();
    }
    _waiting.clear();
  }

  Future<void>? _starting;
  bool _closed = false;
  Future<void> attach(String id) => _starting ??= _attach(id);
  Future<void> _attach(String id) async {
    final engineId = PlatformDispatcher.instance.engineId;
    if (engineId == null) throw StateError('Camera engine unavailable');
    final inbox = ReceivePort();
    final result = Completer<void>();
    inbox.listen((message) {
      if (message is SendPort) {
        _commands = message;
        if (_closed) message.send(null);
        if (!result.isCompleted) result.complete();
      } else if (message case (int time, bool face, double palm)) {
        if (!_closed) onVision?.call(time, face, palm);
      } else if (message is int) {
        _waiting.remove(message)?.complete();
      } else if (message == null) {
        _finishPending();
        inbox.close();
        if (!result.isCompleted) {
          result.completeError(StateError('Không thể gắn bộ lọc.'));
        }
      } else if (!_closed) {
        if (!result.isCompleted) {
          result.completeError(StateError('$message'));
        } else {
          onFailure('$message');
        }
      }
    });
    await Isolate.spawn(
      _run,
      (engineId, id, inbox.sendPort),
      onError: inbox.sendPort,
      onExit: inbox.sendPort,
      debugName: 'mmr-camera',
    );
    await result.future.timeout(const Duration(seconds: 8));
  }

  Future<void> nextFrame() async {
    if (_closed || _commands == null) throw StateError('Camera is closed');
    final id = ++_serial;
    final done = _waiting[id] = Completer<void>();
    _commands!.send(id);
    try {
      await done.future.timeout(const Duration(seconds: 4));
    } finally {
      _waiting.remove(id);
    }
  }

  Future<void> configure(Map<String, dynamic> settings) async {
    if (_closed || _commands == null) return;
    final id = ++_serial;
    final done = _waiting[id] = Completer<void>();
    _commands!.send((id, settings));
    try {
      await done.future.timeout(const Duration(seconds: 5));
    } finally {
      _waiting.remove(id);
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _finishPending();
    _commands?.send(null);
  }
}

// The proxy lives in its own isolate. A camera callback must return before
// texture.toI420() can run on the EGL thread which delivered that callback.
late _Worker _worker;
void _run((int, String, SendPort) input) {
  final output = input.$3;
  final port = ReceivePort();
  try {
    _worker = _Worker(output);
    _worker.bind(input.$1, input.$2);
    port.listen((message) {
      if (message == null) {
        port.close();
        _worker.close();
      } else if (message is int) {
        _worker.nextFrame = message;
      } else {
        final cmd = message as (int, Map<String, dynamic>);
        try {
          _worker.configure(cmd.$2);
          output.send(cmd.$1);
        } catch (e) {
          _worker.problem(e.toString());
        }
      }
    });
    output.send(port.sendPort);
  } catch (e, st) {
    output.send('$e\n$st');
    port.close();
    _worker.close();
  }
}

Pointer<Void> _direct(int _, Pointer<Void> descriptor, Pointer<Void> args) =>
    _call(
      bridge.MethodInvocation.fromAddresses(
        0,
        descriptor.address,
        args.address,
      ),
    );

Pointer<Void> _call(bridge.MethodInvocation call) {
  final signature = call.methodDescriptor.toDartString(releaseOriginal: true);
  assert(signature.startsWith('onFrame('));
  final frame = call.args![0]!;
  try {
    final result = _worker.process(frame);
    if (!identical(frame, result)) frame.release();
    return result.reference.toPointer();
  } catch (e, st) {
    _worker.problem('$e\n$st');
    return frame.reference.toPointer();
  }
}

final class _Worker {
  _Worker(this.out);
  final SendPort out;
  late final RawReceivePort callbacks;
  JObject? track, proxy, ready;
  bool processing = false, closed = false, reported = false;
  int version = 0;
  late final filter = FrameFilter(
    problem,
    onVision: (ms, face, palm) {
      if (!closed) out.send((ms, face, palm));
    },
  );
  void bind(int engineId, String id) {
    final activity = jclass(_activityPath);
    final name = id.toJString();
    try {
      track = activity
          .staticMethodId('cameraTrack', '(JLjava/lang/String;)L$_trackPath;')
          .call(activity, JObject.type, [engineId, name]);
    } finally {
      name.release();
    }
    callbacks = RawReceivePort((dynamic data) {
      if (data == null) {
        callbacks.close();
        return;
      }
      final call = bridge.MethodInvocation.fromMessage(data as List<dynamic>);
      final result = _call(call);
      call.args?.release();
      bridge.ProtectedJniExtensions.returnResult(call.result, result);
    });
    final impl = JImplementer();
    impl.add(
      _processor.replaceAll('/', '.'),
      callbacks,
      Pointer.fromFunction(_direct),
      [],
    );
    proxy = impl.implement<JObject>();
    method(
      _trackPath,
      'addProcessor',
      '(L$_processor;)V',
    ).call(track!, jvoid.type, [proxy]);
  }

  void problem(String error) {
    if (!reported && !closed) {
      reported = true;
      out.send(error);
    }
  }

  void configure(Map<String, dynamic> settings) {
    version++;
    _drop(ready);
    ready = null;
    reported = false;
    filter.configure(settings);
  }

  int? nextFrame;
  JObject process(JObject frame) {
    if (nextFrame case final id?) {
      nextFrame = null;
      out.send(id);
    }
    if (closed || !filter.active) return frame;
    if (filter.observationOnly && !filter.wantsSample) return frame;
    if (!processing) {
      processing = true;
      _ref(frame, 'retain');
      final copy = frame.as(JObject.type);
      final expected = version;
      Timer.run(() {
        try {
          if (closed || version != expected) return;
          final result = _convert(copy);
          if (filter.observationOnly) {
            _drop(result);
            return;
          }
          _drop(ready);
          ready = result;
        } catch (e, st) {
          problem('$e\n$st');
        } finally {
          _drop(copy);
          processing = false;
        }
      });
    }
    final output = ready;
    if (output != null) {
      ready = null;
      return output;
    }
    if (!filter.privateBackground) return frame;
    final w = method(
      _frame,
      'getRotatedWidth',
      '()I',
    ).call(frame, jint.type, []);
    final h = method(
      _frame,
      'getRotatedHeight',
      '()I',
    ).call(frame, jint.type, []);
    return _allocate(frame, w, h, (planes) {
      planes.black();
    });
  }

  JObject _convert(JObject frame) {
    final buffer = method(
      _frame,
      'getBuffer',
      '()L$_buffer;',
    ).call(frame, JObject.type, []);
    try {
      final source = method(
        _buffer,
        'toI420',
        '()L$_i420;',
      ).call(buffer, JObject.type, []);
      try {
        final rotation = method(
          _frame,
          'getRotation',
          '()I',
        ).call(frame, jint.type, []);
        final width = method(
          _buffer,
          'getWidth',
          '()I',
        ).call(source, jint.type, []);
        final height = method(
          _buffer,
          'getHeight',
          '()I',
        ).call(source, jint.type, []);
        final portrait = rotation % 180 != 0;
        return _allocate(
          frame,
          portrait ? height : width,
          portrait ? width : height,
          (dest) {
            final src = _Planes(source);
            try {
              final helper = jclass('org/webrtc/YuvHelper');
              final sig = "(${'${_byte}I' * 6}III)V";
              helper.staticMethodId('I420Rotate', sig).call(
                helper,
                jvoid.type,
                [...src.arguments, ...dest.arguments, width, height, rotation],
              );
              filter.apply(
                dest.data,
                timestamp: method(
                  _frame,
                  'getTimestampNs',
                  '()J',
                ).call(frame, jlong.type, []),
              );
            } finally {
              src.release();
            }
          },
        );
      } finally {
        _drop(source);
      }
    } finally {
      buffer.release();
    }
  }

  JObject _allocate(
    JObject original,
    int w,
    int h,
    void Function(_Planes) fill,
  ) {
    final klass = jclass('org/webrtc/JavaI420Buffer');
    final buffer = klass
        .staticMethodId('allocate', '(II)Lorg/webrtc/JavaI420Buffer;')
        .call(klass, JObject.type, [w, h]);
    try {
      final planes = _Planes(buffer, w, h);
      try {
        fill(planes);
      } finally {
        planes.release();
      }
      final ts = method(
        _frame,
        'getTimestampNs',
        '()J',
      ).call(original, jlong.type, []);
      return jclass(_frame)
          .constructorId('(L$_buffer;IJ)V')
          .call(jclass(_frame), [buffer, 0, ts]);
    } catch (_) {
      _ref(buffer, 'release');
      rethrow;
    } finally {
      buffer.release();
    }
  }

  void close() {
    if (closed) return;
    closed = true;
    _drop(ready);
    ready = null;
    filter.close();
    final local = track, callback = proxy;
    if (local == null || callback == null) {
      track?.release();
      return;
    }
    // Do not wait on the capture lock in the callback isolate.
    final pair = (
      local.reference.toPointer().address,
      callback.reference.toPointer().address,
    );
    Isolate.run(() => _detach(pair)).whenComplete(callbacks.close);
  }
}

void _detach((int, int) refs) {
  final track = JObject.fromReference(
    JGlobalReference(Pointer.fromAddress(refs.$1)),
  );
  final proxy = JObject.fromReference(
    JGlobalReference(Pointer.fromAddress(refs.$2)),
  );
  try {
    method(
      _trackPath,
      'removeProcessor',
      '(L$_processor;)V',
    ).call(track, jvoid.type, [proxy]);
  } finally {
    proxy.release();
    track.release();
  }
}

final class _Planes {
  _Planes(JObject source, [int? width, int? height]) {
    for (final suffix in ['Y', 'U', 'V']) {
      final b = method(
        _i420,
        'getData$suffix',
        '()$_byte',
      ).call(source, JObject.type, []);
      final stride = method(
        _i420,
        'getStride$suffix',
        '()I',
      ).call(source, jint.type, []);
      arguments.addAll([b, stride]);
      buffers.add(b);
    }
    if (width != null && height != null) {
      Uint8List plane(JObject buf) => Jni.env
          .GetDirectBufferAddress(buf.reference.pointer)
          .cast<Uint8>()
          .asTypedList(Jni.env.GetDirectBufferCapacity(buf.reference.pointer));
      data = YuvFrame(
        width,
        height,
        plane(buffers[0]),
        plane(buffers[1]),
        plane(buffers[2]),
      );
    }
  }
  final buffers = <JObject>[];
  final arguments = <Object>[];
  late final YuvFrame data;
  void black() => data.black();
  void release() {
    for (final buffer in buffers) {
      buffer.release();
    }
  }
}

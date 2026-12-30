import 'dart:isolate';
import 'dart:typed_data';

import 'package:jni/jni.dart';
import 'package:jni_flutter/jni_flutter.dart';

import 'jni_methods.dart';

typedef Landmark = ({double x, double y, double visibility});
typedef VisionRequest = ({
  int width,
  int height,
  Uint8List pixels,
  bool pose,
  bool hands,
  bool face,
});

class VisionResult {
  VisionResult(this.width, this.height);
  final int width, height;
  Float32List? mask;
  final pose = <int, Landmark>{}, face = <int, Landmark>{};
  final hands = <Map<int, Landmark>>[];
  final labels = <String>{};
  final scores = <String, double>{};
  double openPalm = 0;
}

const _mp = 'com/google/mediapipe';
const _image = '$_mp/framework/image/MPImage';
const _base = '$_mp/tasks/core/BaseOptions';
const _container = '$_mp/tasks/components/containers';
const _optional = 'java/util/Optional';
const _list = 'java/util/List';
const _pose = 'PoseLandmarker',
    _face = 'FaceLandmarker',
    _hand = 'GestureRecognizer';

/// Synchronous Tasks Vision calls run on a separate isolate. Never enqueue a
/// second inference while one is in progress.
void runVision(SendPort output) {
  final input = ReceivePort();
  final tasks = VisionTasks();
  output.send(input.sendPort);
  input.listen((data) {
    if (data == null) {
      input.close();
      tasks.close();
      return;
    }
    try {
      output.send(tasks.detect(data as VisionRequest));
    } catch (e, st) {
      output.send('$e\n$st');
    }
  });
}

String _path(String name) => '$_mp/tasks/vision/${name.toLowerCase()}/$name';

class VisionTasks {
  final _tasks = <String, JObject>{};
  JObject _open(String name) => using((arena) {
    final path = _path(name), options = '$path\$${name}Options';
    final builder = '$options\$Builder';
    const baseBuilder = '$_base\$Builder';
    JObject makeBuilder(String cls) =>
        jclass(cls)
            .staticMethodId('builder', '()L$cls\$Builder;')
            .call(jclass(cls), JObject.type, [])
          ..releasedBy(arena);
    void set(JObject obj, String cls, String key, String sig, Object arg) {
      method(
        cls,
        'set$key',
        '($sig)L$cls;',
      ).call(obj, JObject.type, [arg]).release();
    }

    final file = switch (name) {
      _pose => 'pose_landmarker_lite',
      _hand => 'gesture_recognizer',
      _ => 'face_landmarker',
    };
    final asset = 'flutter_assets/assets/effects/models/$file.task'.toJString()
      ..releasedBy(arena);
    final b = makeBuilder(_base);
    set(b, baseBuilder, 'ModelAssetPath', 'Ljava/lang/String;', asset);
    final base = method(
      baseBuilder,
      'build',
      '()L$_base;',
    ).call(b, JObject.type, [])..releasedBy(arena);
    final ob = makeBuilder(options);
    set(ob, builder, 'BaseOptions', 'L$_base;', base);
    if (name == _face) set(ob, builder, 'OutputFaceBlendshapes', 'Z', true);
    if (name == _pose) set(ob, builder, 'OutputSegmentationMasks', 'Z', true);
    if (name == _hand) {
      set(
        ob,
        builder,
        'NumHands',
        'Ljava/lang/Integer;',
        2.toJInteger()..releasedBy(arena),
      );
    }
    final built = method(
      builder,
      'build',
      '()L$options;',
    ).call(ob, JObject.type, [])..releasedBy(arena);
    final context = androidApplicationContext..releasedBy(arena);
    return jclass(path)
        .staticMethodId(
          'createFromOptions',
          '(Landroid/content/Context;L$options;)L$path;',
        )
        .call(jclass(path), JObject.type, [context, built]);
  });

  VisionResult detect(VisionRequest request) => using((arena) {
    const imageBuilder = '$_mp/framework/image/ByteBufferImageBuilder';
    final buffer = JByteBuffer.fromList(request.pixels)..releasedBy(arena);
    final builder =
        jclass(imageBuilder).constructorId('(Ljava/nio/ByteBuffer;III)V').call(
          jclass(imageBuilder),
          [buffer, request.width, request.height, 1],
        )..releasedBy(arena);
    final image = method(
      imageBuilder,
      'build',
      '()L$_image;',
    ).call(builder, JObject.type, [])..releasedBy(arena);
    final output = VisionResult(request.width, request.height);
    try {
      for (final name in [
        if (request.pose) _pose,
        if (request.hands) _hand,
        if (request.face) _face,
      ]) {
        final task = _tasks.putIfAbsent(name, () => _open(name));
        final path = _path(name), result = '${path}Result';
        final obj = method(
          path,
          name == _hand ? 'recognize' : 'detect',
          '(L$_image;)L$result;',
        ).call(task, JObject.type, [image])..releasedBy(arena);
        _Reader(arena, output).read(name, result, obj);
      }
      return output;
    } finally {
      _closeImage(image);
    }
  });
  void close() {
    for (final entry in _tasks.entries) {
      try {
        method(
          _path(entry.key),
          'close',
          '()V',
        ).call(entry.value, jvoid.type, []);
      } finally {
        entry.value.release();
      }
    }
    _tasks.clear();
  }
}

void _closeImage(JObject image) =>
    method(_image, 'close', '()V').call(image, jvoid.type, []);

class _Reader {
  _Reader(this.arena, this.out);
  final Arena arena;
  final VisionResult out;
  JObject _get(JObject o, String c, String key, String type) =>
      method(c, key, '()L$type;').call(o, JObject.type, [])..releasedBy(arena);
  JObject? _value(JObject o) =>
      method(_optional, 'isPresent', '()Z').call(o, jboolean.type, [])
      ? _get(o, _optional, 'get', 'java/lang/Object')
      : null;
  int _length(JObject list) =>
      method(_list, 'size', '()I').call(list, jint.type, []);
  JObject _at(JObject list, int i) => method(
    _list,
    'get',
    '(I)Ljava/lang/Object;',
  ).call(list, JObject.type, [i])..releasedBy(arena);
  double _float(JObject o, String cls, String key) =>
      method(cls, key, '()F').call(o, jfloat.type, []);
  void _points(
    JObject list,
    List<int> indices,
    Map<int, Landmark> dest, {
    bool pose = false,
  }) {
    const cls = '$_container/NormalizedLandmark';
    for (final i in indices) {
      final point = _at(list, i);
      final vis = pose
          ? _value(_get(point, cls, 'visibility', _optional))
          : null;
      dest[i] = (
        x: _float(point, cls, 'x'),
        y: _float(point, cls, 'y'),
        visibility: vis == null
            ? 1.0
            : _float(vis, 'java/lang/Float', 'floatValue'),
      );
    }
  }

  void _categories(JObject? groups, {bool gesture = false}) {
    if (groups == null) return;
    const cls = '$_container/Category';
    final count = _length(groups);
    for (int i = 0; i < count; i++) {
      final group = _at(groups, i);
      final size = _length(group);
      for (int j = 0; j < size; j++) {
        final item = _at(group, j);
        final key = method(
          cls,
          'categoryName',
          '()Ljava/lang/String;',
        ).call(item, JString.type, []).toDartString(releaseOriginal: true);
        final score = _float(item, cls, 'score');
        if (!gesture) {
          out.scores[key] = score;
        } else {
          if (score >= .6) out.labels.add(key);
          if (key == 'Open_Palm' && score > out.openPalm) out.openPalm = score;
          break;
        }
      }
    }
  }

  void read(String name, String result, JObject obj) {
    final groups = _get(
      obj,
      result,
      name == _face ? 'faceLandmarks' : 'landmarks',
      _list,
    );
    final count = _length(groups);
    if (name == _hand) {
      for (int i = 0; i < count; i++) {
        final hand = <int, Landmark>{};
        _points(_at(groups, i), [0, 4, 8, 9, 12, 16, 20], hand);
        out.hands.add(hand);
      }
      _categories(_get(obj, result, 'gestures', _list), gesture: true);
    } else if (name == _face && count > 0) {
      _points(_at(groups, 0), [1, 33, 133, 362, 263, 13, 14], out.face);
      _categories(_value(_get(obj, result, 'faceBlendshapes', _optional)));
    } else if (name == _pose) {
      if (count > 0) {
        _points(
          _at(groups, 0),
          [0, 2, 5, 11, 12, 13, 14, 15, 16],
          out.pose,
          pose: true,
        );
      }
      final masks = _value(_get(obj, result, 'segmentationMasks', _optional));
      if (masks == null || _length(masks) == 0) return;
      final mask = _at(masks, 0);
      try {
        final extractor = jclass('$_mp/framework/image/ByteBufferExtractor');
        final buffer =
            extractor
                .staticMethodId('extract', '(L$_image;)Ljava/nio/ByteBuffer;')
                .call(extractor, JByteBuffer.type, [mask])
              ..releasedBy(arena);
        final n = out.width * out.height;
        final bytes = buffer.asUint8List();
        if (bytes.length >= n * 4) {
          out.mask = Float32List.fromList(
            Float32List.view(bytes.buffer, bytes.offsetInBytes, n),
          );
        }
      } finally {
        _closeImage(mask);
      }
    }
  }
}

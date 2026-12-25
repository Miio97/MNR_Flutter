import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:mnr_flutter/services/audio_service.dart';

final class _Audio implements AudioRoutingGateway {
  final changes = StreamController<void>.broadcast(sync: true);
  final inputs = ['microphone-bottom', 'microphone-back'];
  final outputs = ['speaker', 'earpiece'];
  final routes = <String>[];
  final opened = <String?>[];
  final switched = <String>[];
  Completer<void>? readingOutputs;
  bool rejectRoute = false;

  @override
  Stream<void> get deviceChanges => changes.stream;

  @override
  Future<List<MediaDeviceOption>> enumerateAudioInputs() async => [
    for (final id in inputs)
      MediaDeviceOption(deviceId: id, label: AudioService.inputLabel(id)),
  ];

  @override
  Future<List<MediaDeviceOption>> enumerateAudioOutputs() async {
    await readingOutputs?.future;
    return [
      for (final id in outputs)
        MediaDeviceOption(deviceId: id, label: AudioService.outputLabel(id)),
    ];
  }

  @override
  Future<void> selectAudioOutput(String deviceId) async {
    if (rejectRoute) throw StateError('Disconnected');
    routes.add(deviceId);
  }

  @override
  Future<void> setSpeakerphoneOn(bool enabled) async {
    routes.add(enabled ? 'speaker' : 'auto');
  }

  @override
  Future<MediaStream?> openAudioStream({String? deviceId}) async {
    opened.add(deviceId);
    return null;
  }

  @override
  Future<void> selectAudioInput(String deviceId) async {
    switched.add(deviceId);
  }

  @override
  Future<void> stopStream(MediaStream? stream) async {}
}

void main() {
  late _Audio gateway;
  setUp(() {
    gateway = _Audio();
    addTearDown(gateway.changes.close);
  });

  AudioService create({String? input, String? output}) {
    final audio = AudioService(
      gateway: gateway,
      initialInputId: input,
      initialOutputId: output,
    );
    addTearDown(audio.dispose);
    return audio;
  }

  test('Chọn mic tích hợp theo loại hoặc từng mic trên máy', () async {
    gateway.inputs.insert(0, 'bluetooth');
    final audio = create(input: 'builtin', output: 'auto');
    await audio.refreshDevices();
    expect(audio.selectedDeviceId, 'microphone-bottom');
    expect(audio.devices.map((d) => d.label), [
      'Mic Bluetooth',
      'Mic trên máy',
    ]);
    expect(
      AudioService.inputLabel('builtin'),
      isNot(AudioService.inputLabel('microphone-')),
    );
    await audio.selectDevice('microphone-back');
    expect(audio.selectedDevice?.label, 'Mic sau');
    expect(gateway.opened, isEmpty);
    expect(gateway.routes, isEmpty);
    await audio.enable();
    expect(gateway.opened, ['microphone-back']);
    await audio.selectDevice('bluetooth');
    expect(gateway.switched, ['bluetooth']);
    expect(gateway.opened, hasLength(1));
  });

  test('Tắt loa ngoài trở về đầu ra đã chọn, độc lập với mic', () async {
    gateway.inputs.addAll(['wired-headset', 'bluetooth']);
    gateway.outputs.addAll(['wired-headset', 'bluetooth']);
    final audio = create(input: 'bluetooth', output: 'wired-headset');
    expect(audio.speakerphoneOn, isFalse);
    await audio.applyOutput();
    await audio.toggleSpeakerphone();
    await audio.toggleSpeakerphone();
    expect(gateway.routes, ['wired-headset', 'speaker', 'wired-headset']);
    expect(gateway.opened, isEmpty);
    await audio.enable();
    expect(gateway.opened, ['bluetooth']);
    expect(gateway.routes.last, 'wired-headset');
  });

  test('Ưu tiên loa thoại ngay cả khi đang kết nối tai nghe', () async {
    gateway.outputs.add('bluetooth');
    gateway.inputs.add('bluetooth');
    final audio = create(output: 'earpiece');
    await audio.enable();
    expect(gateway.opened, ['microphone-bottom']);
    expect(gateway.routes, ['earpiece']);
  });

  test('Rút và kết nối lại tai nghe không cần mở thêm luồng thu', () async {
    final audio = create(input: 'bluetooth', output: 'bluetooth');
    await audio.enable();
    expect(gateway.opened, ['microphone-bottom']);
    expect(gateway.routes, ['earpiece']);
    gateway.inputs.add('bluetooth');
    gateway.outputs.add('bluetooth');
    gateway.changes.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(audio.selectedDeviceId, 'bluetooth');
    expect(gateway.switched, ['bluetooth']);
    // Sự kiện do AudioSwitch vừa chuyển đầu ra không được lặp lại lệnh chọn.
    gateway.changes.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(gateway.routes, ['earpiece', 'bluetooth']);
    gateway.inputs.remove('bluetooth');
    gateway.outputs.remove('bluetooth');
    gateway.changes.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(gateway.switched.last, 'microphone-bottom');
    expect(gateway.routes.last, 'earpiece');
    expect(gateway.opened, hasLength(1));
    await audio.releaseAll();
    expect(gateway.changes.hasListener, isFalse);
  });

  test('Đầu ra từ chối chuyển thì dùng định tuyến tự động', () async {
    gateway.rejectRoute = true;
    final audio = create(output: 'earpiece');
    await audio.applyOutput();
    expect(gateway.routes, ['auto']);
    expect(gateway.opened, isEmpty);
  });

  test('Bỏ qua kết quả chậm khi bật loa ngoài hoặc đã rời phòng', () async {
    final audio = create(output: 'earpiece');
    gateway.readingOutputs = Completer<void>();
    final first = audio.applyOutput();
    await audio.setSpeakerphone(true);
    gateway.readingOutputs!.complete();
    await first;
    expect(gateway.routes, ['speaker']);
    gateway.readingOutputs = Completer<void>();
    final second = audio.setSpeakerphone(false);
    await audio.releaseAll();
    gateway.readingOutputs!.complete();
    await second;
    expect(gateway.routes, ['speaker']);
    expect(gateway.changes.hasListener, isFalse);
  });
}

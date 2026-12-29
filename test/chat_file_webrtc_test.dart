import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/api/api_client.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/api/connection_state.dart';
import 'package:mnr_flutter/api/file_api.dart';
import 'package:mnr_flutter/api/media_api.dart';
import 'package:mnr_flutter/api/signaling_client.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/chat_controller.dart';
import 'package:mnr_flutter/controller/file_controller.dart';
import 'package:mnr_flutter/controller/mock_meeting_controller.dart';
import 'package:mnr_flutter/model/meeting_file.dart';
import 'package:mnr_flutter/services/file_service.dart';
import 'package:mnr_flutter/services/media_publisher.dart';
import 'package:mnr_flutter/services/room_session_service.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/services/webrtc_service.dart';
import 'package:mnr_flutter/ui/components/meeting_toolbar.dart';
import 'package:mnr_flutter/ui/components/meeting_widgets.dart';
import 'package:mnr_flutter/ui/overlays/chat_file_drawer.dart';
import 'package:mnr_flutter/ui/screens/meeting_screen.dart';

final class _FakeSignal implements SignalGateway {
  ServerConnectionState _state = ServerConnectionState.connected;
  final _states = StreamController<ServerConnectionState>.broadcast();
  final _events = StreamController<SignalEvent>.broadcast();
  JsonMap? welcomeCaps = const {
    'rtcFiles': true,
    'serverFiles': true,
    'fileBackup': false,
  };
  final List<(String, JsonMap, String?)> requests = [];

  Future<JsonMap> Function(
    String type,
    JsonMap body,
    String? roomId,
    String? expected,
  )?
  onRequest;

  @override
  ServerConnectionState get state => _state;

  @override
  bool get connected => _state == ServerConnectionState.connected;

  @override
  Stream<ServerConnectionState> get states => _states.stream;

  @override
  JsonMap? get capabilities => welcomeCaps;

  void setState(ServerConnectionState next) {
    _state = next;
    _states.add(next);
  }

  void emit(String type, JsonMap body, {String? roomId, int? revision}) {
    _events.add(SignalEvent.create(type, roomId, revision, body));
  }

  @override
  StreamSubscription<SignalEvent> onEvent(
    String type,
    void Function(SignalEvent) handler, {
    String? roomId,
  }) {
    return _events.stream
        .where((e) => e.type == type && (roomId == null || e.roomId == roomId))
        .listen(handler);
  }

  @override
  Future<JsonMap> request(
    String type,
    JsonMap body, {
    String? roomId,
    String? id,
    String? expected,
    Duration? timeout,
  }) async {
    requests.add((type, body, roomId));
    if (!connected) throw const ApiException('CONNECTION_CLOSED');
    if (onRequest != null) {
      return onRequest!(type, body, roomId, expected);
    }
    return const {'ok': true};
  }

  Future<void> dispose() async {
    await _states.close();
    await _events.close();
  }
}

JsonMap _joinedPayload({String roomId = 'r_71', int dbId = 71}) => {
  'join': {
    'selfParticipantId': 'p_me',
    'room': {
      'roomId': roomId,
      'joinCode': 'MMR-ABCDEFGHJKLMNPQR',
      'name': 'Phòng kiểm thử',
      'status': 'ACTIVE',
      'locked': false,
      'capacity': 0,
      'hostParticipantId': 'p_me',
      'revision': 1,
      'participants': [
        {
          'participantId': 'p_me',
          'displayName': 'Hiếu Học',
          'role': 'HOST',
          'mediaState': {
            'micRequested': false,
            'cameraRequested': false,
            'shareRequested': false,
            'audioPublishing': false,
            'videoPublishing': false,
            'sharePublishing': false,
          },
          'stickersAllowed': true,
        },
      ],
      'collaborationRoom': {
        'id': dbId,
        'name': 'Phòng kiểm thử',
        'code': 'MMR-ABCDEFGHJKLMNPQR',
        'hostId': 9,
        'createdAt': '2026-05-05T08:00:00.000Z',
        'status': 'DANG_HOAT_DONG',
        'locked': false,
        'capacity': 0,
        'people': 1,
        'participants': [
          {'userId': 9, 'displayName': 'Hiếu Học', 'role': 'CHU_PHONG'},
        ],
      },
      'roomType': 'MEETING',
    },
  },
};

final class _FakeFilePicker implements MeetingFilePicker {
  List<PickedLocalFile> nextFiles = const [];
  int pickCalls = 0;

  @override
  Future<List<PickedLocalFile>> pickFiles() async {
    pickCalls++;
    return nextFiles;
  }
}

final class _FakeFileExporter implements MeetingFileExporter {
  final List<(String, String)> exported = [];

  @override
  Future<void> exportFile({
    required String filePath,
    required String fileName,
    String? mimeType,
    Rect? sharePositionOrigin,
  }) async {
    exported.add((filePath, fileName));
  }
}

/// Cặp P2P giả lập kết nối DataChannel trong bộ nhớ giữa bên chia sẻ và bên tải.
final class _InMemoryP2pBus implements P2pPeerGateway {
  _MemPeer? latestDownloader;
  _MemPeer? latestSender;

  @override
  Future<P2pTransferPeer> createPeer({
    required List<dynamic> stunIceServers,
  }) async {
    // Đảm bảo không có TURN relay nào lọt qua bộ lọc STUN-only.
    for (final s in stunIceServers) {
      final urls = (s as Map)['urls'];
      expect('$urls', isNot(contains('turn:')));
    }
    return _MemPeer(this);
  }
}

final class _MemPeer implements P2pTransferPeer {
  _MemPeer(this.bus);
  final _InMemoryP2pBus bus;

  void Function(Uint8List)? _onBinary;
  void Function(String)? _onText;
  void Function()? _onOpen;
  void Function()? _onClosed;
  _MemPeer? _remote;
  bool closed = false;

  @override
  Future<String> createOfferSdp({
    required void Function(Uint8List chunk) onBinaryChunk,
    required void Function() onOpen,
    required void Function() onClosed,
  }) async {
    _onBinary = onBinaryChunk;
    _onOpen = onOpen;
    _onClosed = onClosed;
    bus.latestDownloader = this;
    return 'v=0\r\ns=p2p-offer\r\n';
  }

  @override
  Future<String> acceptOfferAndCreateAnswerSdp(
    String offerSdp, {
    required void Function(String textRequest) onTextRequest,
    required void Function() onClosed,
  }) async {
    _onText = onTextRequest;
    _onClosed = onClosed;
    bus.latestSender = this;
    _remote = bus.latestDownloader;
    bus.latestDownloader?._remote = this;
    return 'v=0\r\ns=p2p-answer\r\n';
  }

  @override
  Future<void> applyAnswerSdp(String answerSdp) async {
    scheduleMicrotask(() => _onOpen?.call());
  }

  @override
  Future<void> sendText(String text) async {
    final peer = _remote;
    if (peer == null || peer.closed) throw const ApiException('CONNECTION_CLOSED');
    scheduleMicrotask(() => peer._onText?.call(text));
  }

  @override
  Future<void> sendBinary(Uint8List bytes) async {
    final peer = _remote;
    if (peer == null || peer.closed) throw const ApiException('CONNECTION_CLOSED');
    scheduleMicrotask(() => peer._onBinary?.call(bytes));
  }

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    final peer = _remote;
    _remote = null;
    peer?._onClosed?.call();
  }
}

class _SlowGatheringPeer extends Fake implements RTCPeerConnection {
  @override
  Function(RTCIceGatheringState)? onIceGatheringState;
  @override
  Function(RTCIceCandidate)? onIceCandidate;

  @override
  RTCIceGatheringState get iceGatheringState =>
      RTCIceGatheringState.RTCIceGatheringStateGathering;

  @override
  Future<RTCSessionDescription> createOffer([
    Map<String, dynamic>? constraints,
  ]) async => RTCSessionDescription('v=0\r\ns=initial\r\n', 'offer');

  @override
  Future<void> setLocalDescription(RTCSessionDescription description) async {
    // Mô phỏng máy thật Android: trả candidate nhưng giữ trạng thái Gathering >12s.
    scheduleMicrotask(() {
      onIceCandidate?.call(
        RTCIceCandidate('candidate:1 1 udp 2122260223 192.168.1.10 50000 typ host', '0', 0),
      );
    });
  }

  @override
  Future<RTCSessionDescription?> getLocalDescription() async =>
      RTCSessionDescription(
        'v=0\r\na=candidate:1 1 udp 2122260223 192.168.1.10 50000 typ host\r\n',
        'offer',
      );
}

Uint8List _hexToBytes(String hex) {
  final clean = hex.trim();
  final out = Uint8List(clean.length ~/ 2);
  for (int i = 0; i < out.length; i++) {
    out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

String _bytesToHex(Uint8List bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('ChatApi & ChatController (không dữ liệu mẫu, chống trùng & phục hồi)', () {
    test('Khởi tạo rỗng, phân trang beforeId, push trước ACK, ACK trước push, trùng nội dung khác ID, timeout hỏi CHAT_STATUS & retry giữ clientMessageId', () async {
      final signal = _FakeSignal();
      final session = SessionService(
        AppConfig(baseUrl: 'https://demo.test'),
        client: MockClient((req) async {
          if (req.url.path == '/api/v1/config') {
            return http.Response(
              jsonEncode({
                'serverFiles': true,
                'maxWebFileBytes': 104857600,
                'maxWebStoredFileBytes': 0,
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{"error":"NOT_FOUND"}', 404);
        }),
      );
      final roomSession = RoomSessionService(session: session, signal: signal);
      addTearDown(() async {
        roomSession.dispose();
        session.dispose();
        await signal.dispose();
      });

      var sendAttempt = 0;
      String? firstAttemptClientId;

      signal.onRequest = (type, body, roomId, expected) async {
        return switch (type) {
          'JOIN_ROOM' => _joinedPayload(),
          'CHAT_HISTORY' =>
            body['beforeId'] == 10
                ? {
                    'messages': [
                      {
                        'id': 8,
                        'userId': 2,
                        'displayName': 'An',
                        'content': 'Tin cũ hơn',
                        'sentAt': '2026-05-05T07:58:00.000Z',
                      },
                    ],
                  }
                : {
                    'messages': [
                      {
                        'id': 10,
                        'userId': 2,
                        'displayName': 'An',
                        'content': 'Chào buổi sáng',
                        'sentAt': '2026-05-05T08:00:00.000Z',
                      },
                      {
                        'id': 11,
                        'userId': 3,
                        'displayName': 'Bình',
                        'content': 'Chào buổi sáng',
                        'sentAt': '2026-05-05T08:00:05.000Z',
                      },
                    ],
                  },
          'CHAT_SEND' => () {
            sendAttempt++;
            final cid = body['clientMessageId'] as String;
            if (sendAttempt == 1) {
              // Trường hợp 1: Push của chính mình tới TRƯỚC ACK
              signal.emit(
                'CHAT_MESSAGE',
                {
                  'id': 12,
                  'userId': 0,
                  'displayName': 'Bạn',
                  'content': body['content'],
                  'sentAt': '2026-05-05T08:01:00.000Z',
                  'clientMessageId': cid,
                },
                roomId: 'r_71',
              );
              return {
                'ok': true,
                'id': 12,
                'clientMessageId': cid,
                'sentAt': '2026-05-05T08:01:00.000Z',
              };
            }
            if (sendAttempt == 2) {
              // Trường hợp 2: ACK tới TRƯỚC Push
              return {
                'ok': true,
                'id': 13,
                'clientMessageId': cid,
                'sentAt': '2026-05-05T08:02:00.000Z',
              };
            }
            if (sendAttempt == 3) {
              // Trường hợp 3: Timeout và CHAT_STATUS chưa thấy -> cho phép retry giữ nguyên clientMessageId
              firstAttemptClientId = cid;
              throw const ApiException('TIMEOUT');
            }
            // Lần retry thứ 4: giữ đúng clientMessageId cũ!
            expect(cid, firstAttemptClientId);
            return {
              'ok': true,
              'id': 14,
              'clientMessageId': cid,
              'sentAt': '2026-05-05T08:03:00.000Z',
            };
          }(),
          'CHAT_STATUS' => {
            'messages': const [],
          },
          _ => const {'ok': true},
        };
      };

      final chat = ChatController(roomSession: roomSession, pageSize: 2);
      addTearDown(chat.dispose);

      // Trước khi vào phòng: hoàn toàn rỗng, không có dữ liệu mẫu
      expect(chat.entries, isEmpty);

      await roomSession.joinRoom(roomId: 'r_71', joinCode: 'MMR-ABCDEFGHJKLMNPQR');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Hai tin có cùng nội dung "Chào buổi sáng" nhưng ID 10 và 11 khác nhau vẫn giữ đủ 2 tin
      expect(chat.entries.map((e) => e.serverId), [10, 11]);
      chat.pin(11);
      expect(chat.pinned?.serverId,11);
      chat.pin(999);
      expect(chat.pinned?.serverId,11);
      expect(chat.hasMoreHistory, isTrue);

      // Phân trang cũ với beforeId = 10
      await chat.loadMoreHistory();
      expect(chat.entries.map((e) => e.serverId), [8, 10, 11]);
      expect(chat.pinned?.serverId,11);
      chat.pin(null);
      expect(chat.pinned,isNull);
      expect(chat.hasMoreHistory, isFalse);

      // 1. Push trước ACK -> không bị nhân đôi tin ID 12
      await chat.send('Tin push trước ACK');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(chat.entries.where((e) => e.serverId == 12), hasLength(1));

      // 2. ACK trước Push -> sau đó push ID 13 tới cũng không nhân đôi
      await chat.send('Tin ACK trước push');
      signal.emit(
        'CHAT_MESSAGE',
        {
          'id': 13,
          'userId': 0,
          'displayName': 'Bạn',
          'content': 'Tin ACK trước push',
          'sentAt': '2026-05-05T08:02:00.000Z',
        },
        roomId: 'r_71',
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(chat.entries.where((e) => e.serverId == 13), hasLength(1));

      // 3. Tin từ người khác khi đóng panel -> tăng unreadCount; mở panel -> về 0
      signal.emit(
        'CHAT_MESSAGE',
        {
          'id': 15,
          'userId': 99,
          'displayName': 'Đồng đội',
          'content': 'Bạn ơi!',
          'sentAt': '2026-05-05T08:02:30.000Z',
        },
        roomId: 'r_71',
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(chat.unreadCount, 1);
      chat.setPanelOpen(true);
      expect(chat.unreadCount, 0);

      // 4. Timeout -> hỏi CHAT_STATUS (rỗng) -> trạng thái uncertain -> bấm retry giữ nguyên clientMessageId
      await chat.send('Tin bị timeout');
      final uncertain = chat.entries.last;
      expect(uncertain.state, ChatDeliveryState.uncertain);
      expect(uncertain.clientMessageId, firstAttemptClientId);

      await chat.retry(firstAttemptClientId!);
      expect(chat.entries.any((e) => e.serverId == 14), isTrue);
      expect(chat.entries.where((e) => e.state != ChatDeliveryState.sent), isEmpty);

      // 5. Đóng phòng -> xóa sạch nháp & lịch sử phiên cũ
      signal.emit('ROOM_CLOSED', const {}, roomId: 'r_71');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(chat.entries, isEmpty);
    });
  });

  group('MMRF v1 Binary Codec, FileService & P2P WebRTC DataChannel', () {
    test('Khớp chính xác mẫu mmrf-list.hex và giải mã an toàn khi khung bị cắt ở byte 31 + tên tiếng Việt', () async {
      final sampleHex = File(
        'docs/api/examples/requests/mmrf-list.hex',
      ).readAsStringSync().trim();
      final sampleBytes = _hexToBytes(sampleHex);

      final decoded = await MmrfFrame.decodeStream(
        Stream.value(sampleBytes),
        expectedUuid: '12345678-1234-4234-8234-123456789abc',
      ).single;

      expect(decoded.type, MmrfType.fileList);
      expect(decoded.uuid, '12345678-1234-4234-8234-123456789abc');
      expect(decoded.header, {'roomId': 71, 'afterId': 0});
      expect(_bytesToHex(decoded.encode()), sampleHex);

      // Tạo chuỗi 2 khung: tên tiếng Việt UTF-8 + dữ liệu nhị phân, cắt nhỏ ở byte 31
      final uuid = MmrfFrame.generateUuid();
      final f1 = MmrfFrame(
        type: MmrfType.uploadInit,
        uuid: uuid,
        header: {'originalName': 'Báo cáo quý 4 - Tiếng Việt.pdf'},
      ).encode();
      final f2 = MmrfFrame(
        type: MmrfType.uploadChunk,
        uuid: uuid,
        header: {'offset': 0},
        payload: Uint8List.fromList([1, 2, 3, 4, 5]),
      ).encode();
      final combined = Uint8List.fromList([...f1, ...f2]);

      Stream<List<int>> splitAt31() async* {
        yield combined.sublist(0, 31); // Cắt ngay byte 31 của header 32 byte!
        yield combined.sublist(31, f1.length + 7);
        yield combined.sublist(f1.length + 7);
      }

      final frames = await MmrfFrame.decodeStream(
        splitAt31(),
        expectedUuid: uuid,
      ).toList();
      expect(frames, hasLength(2));
      expect(frames[0].header['originalName'], 'Báo cáo quý 4 - Tiếng Việt.pdf');
      expect(frames[1].payload, [1, 2, 3, 4, 5]);

      // Khung type 14 (ERROR) ném đúng mã lỗi ngay cả trên HTTP 200
      final errBytes = MmrfFrame(
        type: MmrfType.error,
        uuid: uuid,
        header: {'code': 'CHECKSUM_MISMATCH', 'message': 'Sai mã băm'},
      ).encode();
      await expectLater(
        MmrfFrame.decodeStream(Stream.value(errBytes)).toList(),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'CHECKSUM_MISMATCH'),
        ),
      );
    });

    test('Upload MMRF nối tiếp (13 TRANSFER_STATUS -> gửi phần còn thiếu) và Download MMRF kiểm tra SHA-256 + lọc tên độc hại', () async {
      final tempDir = await Directory.systemTemp.createTemp('mmr_file_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final contentBytes = Uint8List.fromList(
        List<int>.generate(2500, (i) => i % 251),
      );
      final expectedSha = sha256.convert(contentBytes).toString().toLowerCase();
      final sourceFile = File('${tempDir.path}/tai_lieu.bin');
      await sourceFile.writeAsBytes(contentBytes);

      final receivedChunksOffsets = <int>[];
      final signal = _FakeSignal();
      addTearDown(signal.dispose);

      final httpClient = MockClient.streaming((request, bodyStream) async {
        final reqBytes = await bodyStream.toBytes();
        final reqFrames = await MmrfFrame.decodeStream(
          Stream.value(reqBytes),
        ).toList();
        final first = reqFrames.first;

        if (first.type == MmrfType.transferStatus) {
          // Giả lập máy chủ đã nhận trước 1000 byte
          final resp = MmrfFrame(
            type: MmrfType.transferStatus,
            uuid: first.uuid,
            header: {'status': 'PAUSED', 'offset': 1000},
          ).encode();
          return http.StreamedResponse(
            Stream.value(resp),
            200,
            headers: {'content-type': ApiClient.transferType},
          );
        }

        if (first.type == MmrfType.uploadInit) {
          for (final f in reqFrames.where((f) => f.type == MmrfType.uploadChunk)) {
            receivedChunksOffsets.add(f.header['offset'] as int);
          }
          final accept = MmrfFrame(
            type: MmrfType.uploadAccept,
            uuid: first.uuid,
            header: {'offset': 1000, 'chunkSize': 65536},
          ).encode();
          final complete = MmrfFrame(
            type: MmrfType.uploadComplete,
            uuid: first.uuid,
            header: {
              'id': 88,
              'roomId': 71,
              'userId': 9,
              'senderName': 'Học',
              'originalName': '../../tai_lieu.bin',
              'mimeType': 'application/octet-stream',
              'sizeBytes': contentBytes.length,
              'checksum': expectedSha,
              'createdAt': '2026-05-05T08:10:00.000Z',
            },
          ).encode();
          return http.StreamedResponse(
            Stream.value(Uint8List.fromList([...accept, ...complete])),
            200,
            headers: {'content-type': ApiClient.transferType},
          );
        }

        if (first.type == MmrfType.downloadRequest) {
          final accept = MmrfFrame(
            type: MmrfType.downloadAccept,
            uuid: first.uuid,
            header: {
              'offset': 0,
              'chunkSize': 1024,
              'file': {'id': 88, 'checksum': expectedSha},
            },
          ).encode();
          final c1 = MmrfFrame(
            type: MmrfType.downloadChunk,
            uuid: first.uuid,
            header: {'offset': 0},
            payload: contentBytes.sublist(0, 1500),
          ).encode();
          final c2 = MmrfFrame(
            type: MmrfType.downloadChunk,
            uuid: first.uuid,
            header: {'offset': 1500},
            payload: contentBytes.sublist(1500),
          ).encode();
          final done = MmrfFrame(
            type: MmrfType.downloadComplete,
            uuid: first.uuid,
            header: {'id': 88},
          ).encode();
          return http.StreamedResponse(
            Stream.value(Uint8List.fromList([...accept, ...c1, ...c2, ...done])),
            200,
            headers: {'content-type': ApiClient.transferType},
          );
        }

        throw StateError('Unexpected MMRF frame ${first.type}');
      });

      final api = ApiClient(
        AppConfig(baseUrl: 'https://demo.test:9443'),
        clientInfo: () async => 'test',
        client: httpClient,
      );
      addTearDown(api.close);

      final fileApi = FileApi(api: api, signal: signal);
      final svc = FileService(
        fileApi: fileApi,
        baseDirectoryProvider: () async => tempDir,
      );

      final uploaded = await svc.uploadViaMmrf(
        uuid: MmrfFrame.generateUuid(),
        databaseRoomId: 71,
        roomIdentity: 'r_71',
        sourceFile: sourceFile,
        originalName: 'tai_lieu.bin',
        mimeType: 'application/octet-stream',
        sizeBytes: contentBytes.length,
        checksum: expectedSha,
        chunkSize: 1024,
        resume: true,
      );

      // Vì server báo offset=1000 nên chỉ gửi tiếp từ byte 1000 và 2024!
      expect(receivedChunksOffsets, [1000, 2024]);
      expect(uploaded.id, 88);

      final downloadedFile = await svc.downloadViaMmrf(
        roomIdentity: 'r_71',
        file: uploaded,
      );
      expect(await downloadedFile.readAsBytes(), contentBytes);
      // Tên tệp '../../tai_lieu.bin' đã được làm sạch, nằm gọn trong thư mục downloads
      expect(downloadedFile.path, contains('downloads'));
      expect(downloadedFile.path, isNot(contains('..')));
    });

    test('P2P WebRTC DataChannel: lọc bỏ candidate relay, tự chọn P2P khi maxWebStoredFileBytes=0 và truyền khối 16 KiB khớp SHA-256', () async {
      final rawSdp = [
        'v=0',
        'a=candidate:1 1 udp 2122260223 192.168.1.5 54000 typ host',
        'a=candidate:2 1 udp 1686052607 203.0.113.5 54001 typ srflx',
        'a=candidate:3 1 udp 41885439 198.51.100.1 60000 typ relay raddr 0.0.0.0 rport 0',
        '',
      ].join('\r\n');
      final cleaned = FileService.stripRelayCandidates(rawSdp);
      expect(cleaned, contains('typ host'));
      expect(cleaned, contains('typ srflx'));
      expect(cleaned, isNot(contains('typ relay')));

      final tempDir = await Directory.systemTemp.createTemp('mmr_p2p_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      // Tạo tệp 40000 byte (> 2 khối 16384 byte) để kiểm tra truyền nhiều khối P2P
      final payload = Uint8List.fromList(
        List<int>.generate(40000, (i) => (i * 7) & 0xFF),
      );
      final sha = sha256.convert(payload).toString().toLowerCase();
      final srcFile = File('${tempDir.path}/anh_lon.png');
      await srcFile.writeAsBytes(payload);

      final bus = _InMemoryP2pBus();
      final picker = _FakeFilePicker()
        ..nextFiles = [PickedLocalFile(path: srcFile.path, name: 'anh_lon.png')];
      final exporter = _FakeFileExporter();

      final senderSignal = _FakeSignal();
      final receiverSignal = _FakeSignal();

      final configClient = MockClient((req) async {
        // Cấu hình giống hệt máy chủ DuckDNS: maxWebStoredFileBytes = 0
        return http.Response(
          jsonEncode({
            'protocolVersion': 1,
            'signalingUrl': 'wss://demo.test/signaling',
            'serverFiles': true,
            'maxWebFileBytes': 536870912,
            'maxWebStoredFileBytes': 0,
          }),
          200,
        );
      });

      final senderSession = SessionService(
        AppConfig(baseUrl: 'https://demo.test'),
        client: configClient,
      );
      final receiverSession = SessionService(
        AppConfig(baseUrl: 'https://demo.test'),
        client: configClient,
      );
      final senderRoom = RoomSessionService(
        session: senderSession,
        signal: senderSignal,
      );
      final receiverRoom = RoomSessionService(
        session: receiverSession,
        signal: receiverSignal,
      );

      MeetingFile? sharedFileMeta;

      senderSignal.onRequest = (type, body, roomId, expected) async {
        return switch (type) {
          'JOIN_ROOM' => _joinedPayload(),
          'FILES_WATCH' => {'files': const [], 'version': 1, 'more': false},
          'ICE_CONFIG' => {
            'iceServers': [
              {'urls': 'stun:stun.demo.test:3478'},
              {
                'urls': 'turn:turn.demo.test:3478',
                'username': 'u',
                'credential': 'p',
              },
            ],
          },
          'P2P_RTC_SHARE' => () {
            sharedFileMeta = MeetingFile.fromJson({
              'id': 55,
              'roomId': 71,
              'userId': 9,
              'senderName': 'Học',
              'originalName': body['name'],
              'mimeType': body['mimeType'],
              'sizeBytes': body['sizeBytes'],
              'checksum': body['checksum'],
              'createdAt': '2026-05-05T09:00:00.000Z',
              'transport': 'rtc',
            });
            return {'file': sharedFileMeta!.toJson()};
          }(),
          'P2P_RTC_ANSWER' => () {
            // Chuyển tiếp SDP trả lời sang bên tải như server thật
            receiverSignal.emit(
              'P2P_RTC_ANSWER',
              {
                'transferId': body['transferId'],
                'fileId': body['fileId'],
                'sdp': body['sdp'],
              },
              roomId: 'r_71',
            );
            return const {'ok': true};
          }(),
          _ => const {'ok': true},
        };
      };

      receiverSignal.onRequest = (type, body, roomId, expected) async {
        return switch (type) {
          'JOIN_ROOM' => _joinedPayload(),
          'FILES_WATCH' => {'files': const [], 'version': 1, 'more': false},
          'ICE_CONFIG' => {
            'iceServers': [
              {'urls': 'stun:stun.demo.test:3478'},
              {'urls': 'turn:turn.demo.test:3478'},
            ],
          },
          'P2P_RTC_OFFER' => () {
            senderSignal.emit(
              'P2P_RTC_OFFER',
              {
                'transferId': body['transferId'],
                'fileId': body['fileId'],
                'sdp': body['sdp'],
                'participantId': 'p_receiver',
              },
              roomId: 'r_71',
            );
            return const {'ok': true};
          }(),
          _ => const {'ok': true},
        };
      };

      final senderApi = FileApi(api: senderSession.api, signal: senderSignal);
      final receiverApi = FileApi(
        api: receiverSession.api,
        signal: receiverSignal,
      );
      final senderFc = FileController(
        roomSession: senderRoom,
        fileApi: senderApi,
        fileService: FileService(
          fileApi: senderApi,
          picker: picker,
          exporter: exporter,
          p2pGateway: bus,
          baseDirectoryProvider: () async => tempDir,
        ),
      );
      final receiverFc = FileController(
        roomSession: receiverRoom,
        fileApi: receiverApi,
        fileService: FileService(
          fileApi: receiverApi,
          exporter: exporter,
          p2pGateway: bus,
          baseDirectoryProvider: () async => tempDir,
        ),
      );

      addTearDown(() async {
        senderFc.dispose();
        receiverFc.dispose();
        senderRoom.dispose();
        receiverRoom.dispose();
        senderSession.dispose();
        receiverSession.dispose();
        await senderSignal.dispose();
        await receiverSignal.dispose();
      });

      await senderRoom.joinRoom(roomId: 'r_71', joinCode: 'MMR-ABCDEFGHJKLMNPQR');
      await receiverRoom.joinRoom(
        roomId: 'r_71',
        joinCode: 'MMR-ABCDEFGHJKLMNPQR',
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      // Bên gửi bấm chọn tệp -> tự dùng P2P_RTC_SHARE vì maxWebStoredFileBytes == 0
      final notice = await senderFc.pickAndSendFiles();
      expect(notice, isNull);
      expect(picker.pickCalls, 1);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(sharedFileMeta, isNotNull);
      expect(sharedFileMeta!.checksum, sha);
      expect(senderFc.files.single.catalogKey, 'rtc:55');

      // Đẩy FILES_DELTA sang bên nhận
      receiverSignal.emit(
        'FILES_DELTA',
        {
          'baseVersion': 1,
          'version': 2,
          'added': [sharedFileMeta!.toJson()],
          'removed': const [],
        },
        roomId: 'r_71',
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(receiverFc.files.single.catalogKey, 'rtc:55');
      expect(receiverFc.unreadCount, 1);

      // Bên nhận bấm tải tệp -> tải qua 3 khối 16384+16384+7232 byte trên DataChannel, khớp SHA-256 và xuất ra hệ điều hành!
      await receiverFc.downloadAndExport(receiverFc.files.single);
      expect(exporter.exported, hasLength(1));
      final savedBytes = await File(exporter.exported.single.$1).readAsBytes();
      expect(savedBytes, payload);
    });
  });

  group('WebRTC real-device fixes & 3/4 slide-over UI', () {
    test('completeSdp chốt SDP sau khi gom candidate mà không nổ TimeoutException 12s, và WebRtcService fallback HTTP /ice + VIDEO_STATE', () async {
      final slowPc = _SlowGatheringPeer();
      final sdp = await completeSdp(slowPc);
      expect(sdp, contains('typ host'));

      final signal = _FakeSignal();
      addTearDown(signal.dispose);
      final calls = <String>[];
      signal.onRequest = (type, body, roomId, expected) async {
        calls.add(type);
        return switch (type) {
          'ICE_CONFIG' => throw const ApiException('UNKNOWN_OPERATION'),
          'MEDIA_WATCH' => const {'ok': true},
          'VIDEO_STATE' => {
            'sources': {'p_other': 'pub_other_v1'},
          },
          'VIDEO_SUBSCRIBE' => {
            'transport': 'tx_v1',
            'sdp': 'v=0\r\ns=sfu-ans\r\n',
          },
          _ => const {'sources': {}},
        };
      };

      var httpIceCalled = false;
      final rtc = WebRtcService(
        MediaApi(signal, 'r_71'),
        fetchHttpIce: () async {
          httpIceCalled = true;
          return {
            'iceServers': [
              {'urls': 'stun:stun.demo.test:3478'},
            ],
          };
        },
        onPublishError: (_) {},
      );
      addTearDown(rtc.leaveMedia);

      await rtc.join('p_me', false);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(httpIceCalled, isTrue);
      expect(calls, contains('VIDEO_STATE'));
      expect(calls, contains('VIDEO_SUBSCRIBE'));
      expect(rtc.hasRemoteVideo('p_other'), isTrue);
    });

    testWidgets('Thanh công cụ 6 nút hiển thị chấm đỏ tin mới, mở card trượt 3/4 gửi chat & gửi tệp thật', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      final tempDir = Directory.systemTemp.createTempSync('mmr_ui_drawer_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });
      final sampleFile = File('${tempDir.path}/ghi_chu.txt')
        ..writeAsStringSync('Xin chào từ tệp thật!');

      final signal = _FakeSignal();
      final session = SessionService(
        AppConfig(baseUrl: 'https://demo.test'),
        client: MockClient((req) async {
          if (req.url.path == '/api/v1/config') {
            return http.Response(
              jsonEncode({
                'serverFiles': true,
                'maxWebFileBytes': 104857600,
                'maxWebStoredFileBytes': 0,
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{"error":"NOT_FOUND"}', 404);
        }),
      );
      final roomSession = RoomSessionService(session: session, signal: signal);
      final picker = _FakeFilePicker()
        ..nextFiles = [
          PickedLocalFile(path: sampleFile.path, name: 'ghi_chu.txt'),
        ];

      signal.onRequest = (type, body, roomId, expected) async {
        return switch (type) {
          'JOIN_ROOM' => _joinedPayload(),
          'CHAT_HISTORY' => {'messages': const []},
          'CHAT_SEND' => {
            'ok': true,
            'id': 101,
            'clientMessageId': body['clientMessageId'],
            'sentAt': '2026-05-05T10:00:00.000Z',
          },
          'FILES_WATCH' => {'files': const [], 'version': 1, 'more': false},
          'P2P_RTC_SHARE' => {
            'file': {
              'id': 77,
              'roomId': 71,
              'userId': 9,
              'senderName': 'Hiếu Học',
              'originalName': body['name'],
              'mimeType': body['mimeType'],
              'sizeBytes': body['sizeBytes'],
              'checksum': body['checksum'],
              'createdAt': '2026-05-05T10:00:01.000Z',
              'transport': 'rtc',
            },
          },
          _ => const {'ok': true},
        };
      };

      final chat = ChatController(roomSession: roomSession);
      final fileApi = FileApi(api: session.api, signal: signal);
      final files = FileController(
        roomSession: roomSession,
        fileApi: fileApi,
        fileService: FileService(
          fileApi: fileApi,
          picker: picker,
          baseDirectoryProvider: () async => tempDir,
        ),
      );
      addTearDown(() async {
        files.dispose();
        chat.dispose();
        roomSession.dispose();
        session.dispose();
        await signal.dispose();
      });

      await roomSession.joinRoom(roomId: 'r_71', joinCode: 'MMR-ABCDEFGHJKLMNPQR');

      await t.pumpWidget(
        MaterialApp(
          theme: meetingTheme(),
          home: MeetingScreen(
            demo: RoomDemo.team,
            roomSession: roomSession,
            chatController: chat,
            fileController: files,
          ),
        ),
      );
      await t.pumpAndSettle();

      // Tin mới đến từ người khác -> hiện badge số 1 trên nút Chat của thanh công cụ
      signal.emit(
        'CHAT_MESSAGE',
        {
          'id': 100,
          'userId': 42,
          'displayName': 'Minh',
          'content': 'Mọi người nghe rõ không?',
          'sentAt': '2026-05-05T09:59:00.000Z',
        },
        roomId: 'r_71',
      );
      await t.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(MeetingToolbar),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      // Bấm nút Chat trên thanh công cụ -> trượt card 3/4 ra và xóa badge chưa đọc
      await t.tap(find.text('Chat'));
      await t.pumpAndSettle();
      expect(find.byType(ChatFileDrawer), findsOneWidget);
      expect(find.text('Mọi người nghe rõ không?'), findsOneWidget);
      expect(chat.unreadCount, 0);

      await t.tap(find.byTooltip('Tìm tin nhắn'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, 'nguoi nghe ro');
      await t.pumpAndSettle();
      expect(find.text('Mọi người nghe rõ không?'), findsOneWidget);
      await t.tap(find.byTooltip('Dừng tìm kiếm'));
      await t.pumpAndSettle();
      await t.longPress(find.text('Mọi người nghe rõ không?'));
      await t.pumpAndSettle();
      await t.tap(find.text('Trả lời bằng trích dẫn'));
      await t.pumpAndSettle();
      final input = t.widget<TextField>(find.byType(TextField));
      expect(input.controller!.text, contains('Minh «Mọi người nghe rõ không?»'));
      expect(chat.entries, hasLength(1));

      // Gửi tin nhắn thật
      await t.enterText(find.byType(TextField), 'Nghe rất rõ!');
      await t.tap(find.byTooltip('Gửi'));
      await t.pumpAndSettle();
      expect(find.text('Nghe rất rõ!'), findsOneWidget);

      // Chuyển sang tab Tệp chia sẻ ngay trên card 3/4 và bấm Chọn tệp từ thiết bị
      await t.tap(find.text('Tệp chia sẻ'));
      await t.pumpAndSettle();
      await t.tap(find.text('Chọn tệp từ thiết bị'));
      await t.pump();
      // Đọc tệp thật và tính SHA-256 chạy trên dart:io cần xen kẽ runAsync + pump.
      for (int i = 0; i < 20 && files.files.isEmpty; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
      await t.pumpAndSettle();

      expect(picker.pickCalls, 1);
      expect(find.text('ghi_chu.txt'), findsOneWidget);
    });
  });
}

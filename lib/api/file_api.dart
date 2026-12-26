import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../model/meeting_file.dart';
import 'api_client.dart';
import 'api_exception.dart';
import 'signaling_client.dart';

/// Mã loại khung nhị phân MMRF v1 (`POST /api/v1/transfers`).
abstract final class MmrfType {
  static const int uploadInit = 1;
  static const int uploadAccept = 2;
  static const int uploadChunk = 3;
  static const int uploadComplete = 4;
  static const int downloadRequest = 6;
  static const int downloadAccept = 7;
  static const int downloadChunk = 8;
  static const int downloadComplete = 9;
  static const int fileAvailable = 11;
  static const int transferCancel = 12;
  static const int transferStatus = 13;
  static const int error = 14;
  static const int fileList = 19;
}

/// Một khung nhị phân MMRF v1 gồm header 32 byte, JSON UTF-8 và payload tùy chọn.
final class MmrfFrame {
  static const int magic = 0x4D4D5246; // 'MMRF'
  static const int protocolVersion = 1;
  static const int fixedHeaderBytes = 32;
  static const int minHeaderJsonBytes = 2;
  static const int maxHeaderJsonBytes = 16384;
  static const int maxPayloadBytes = 262144;
  static const int maxJsonDepth = 16;

  final int type;
  final String uuid;
  final Map<String, dynamic> header;
  final Uint8List payload;

  MmrfFrame({
    required this.type,
    required this.uuid,
    Map<String, dynamic>? header,
    Uint8List? payload,
  }) : header = header ?? const {},
       payload = payload ?? Uint8List(0);

  /// Tạo UUID v4 chữ thường chuẩn `xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx`.
  static String generateUuid([Random? random]) {
    final rng = random ?? Random.secure();
    final bytes = Uint8List.fromList(
      List<int>.generate(16, (_) => rng.nextInt(256)),
    );
    bytes[6] = (bytes[6] & 0x0F) | 0x40;
    bytes[8] = (bytes[8] & 0x3F) | 0x80;
    return bytesToUuid(bytes);
  }

  /// Chuyển chuỗi UUID sang 16 byte nhị phân (8 byte cao rồi 8 byte thấp).
  static Uint8List uuidToBytes(String uuid) {
    final normalized = uuid.trim().toLowerCase();
    if (!RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    ).hasMatch(normalized)) {
      throw const ApiException('INVALID_UUID');
    }
    final hex = normalized.replaceAll('-', '');
    final out = Uint8List(16);
    for (int i = 0; i < 16; i++) {
      out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  /// Chuyển 16 byte nhị phân sang chuỗi UUID chữ thường chuẩn.
  static String bytesToUuid(Uint8List bytes) {
    if (bytes.length != 16) throw const ApiException('INVALID_UUID');
    final hex = StringBuffer();
    for (int i = 0; i < 16; i++) {
      if (i == 4 || i == 6 || i == 8 || i == 10) hex.write('-');
      hex.write(bytes[i].toRadixString(16).padLeft(2, '0'));
    }
    return hex.toString();
  }

  static void _checkDepth(Object? value, int depth) {
    if (depth > maxJsonDepth) {
      throw const ApiException('JSON_DEPTH');
    }
    if (value is Map) {
      for (final v in value.values) {
        _checkDepth(v, depth + 1);
      }
    } else if (value is List) {
      for (final v in value) {
        _checkDepth(v, depth + 1);
      }
    }
  }

  /// Mã hóa khung MMRF thành mảng byte big-endian theo đặc tả `file_transfer.md`.
  Uint8List encode() {
    if (type < 0 || type > 0xFFFF) {
      throw const ApiException('INVALID_MMRF_FRAME');
    }
    if (payload.isNotEmpty &&
        type != MmrfType.uploadChunk &&
        type != MmrfType.downloadChunk) {
      throw const ApiException('INVALID_MMRF_PAYLOAD');
    }
    _checkDepth(header, 1);
    final headerBytes = utf8.encode(jsonEncode(header));
    final h = headerBytes.length;
    final p = payload.length;
    if (h < minHeaderJsonBytes ||
        h > maxHeaderJsonBytes ||
        p < 0 ||
        p > maxPayloadBytes) {
      throw const ApiException('INVALID_MMRF_LENGTH');
    }
    final uuidBytes = uuidToBytes(uuid);
    final out = Uint8List(fixedHeaderBytes + h + p);
    final bd = ByteData.sublistView(out);
    bd.setUint32(0, magic, Endian.big);
    bd.setUint16(4, protocolVersion, Endian.big);
    bd.setUint16(6, type, Endian.big);
    bd.setInt32(8, h, Endian.big);
    bd.setInt32(12, p, Endian.big);
    out.setRange(16, 32, uuidBytes);
    out.setRange(32, 32 + h, headerBytes);
    if (p > 0) {
      out.setRange(32 + h, 32 + h + p, payload);
    }
    return out;
  }

  /// Giải mã luồng byte HTTP thành từng [MmrfFrame].
  /// Xử lý an toàn trường hợp một khung bị cắt ở bất kỳ byte nào (ví dụ byte 31),
  /// kiểm tra độ dài H, P trước khi cấp phát và đối chiếu [expectedUuid].
  /// Nếu gặp khung `type == 14` (`ERROR`), ném [ApiException] ngay lập tức.
  static Stream<MmrfFrame> decodeStream(
    Stream<List<int>> chunks, {
    String? expectedUuid,
  }) async* {
    final targetUuid = expectedUuid?.trim().toLowerCase();
    var buffer = Uint8List(0);
    var readOffset = 0;

    void compactIfNeeded() {
      if (readOffset == 0) return;
      if (readOffset == buffer.length) {
        buffer = Uint8List(0);
        readOffset = 0;
      } else if (readOffset >= 65536 || readOffset > buffer.length ~/ 2) {
        buffer = Uint8List.fromList(buffer.sublist(readOffset));
        readOffset = 0;
      }
    }

    await for (final part in chunks) {
      if (part.isEmpty) continue;
      final remaining = buffer.length - readOffset;
      final merged = Uint8List(remaining + part.length);
      if (remaining > 0) {
        merged.setRange(0, remaining, buffer, readOffset);
      }
      merged.setRange(remaining, remaining + part.length, part);
      buffer = merged;
      readOffset = 0;

      while (buffer.length - readOffset >= fixedHeaderBytes) {
        final bd = ByteData.sublistView(
          buffer,
          readOffset,
          readOffset + fixedHeaderBytes,
        );
        final magicVal = bd.getUint32(0, Endian.big);
        final ver = bd.getUint16(4, Endian.big);
        final frameType = bd.getUint16(6, Endian.big);
        final h = bd.getInt32(8, Endian.big);
        final p = bd.getInt32(12, Endian.big);

        if (magicVal != magic || ver != protocolVersion) {
          throw const ApiException('INVALID_MMRF_FRAME');
        }
        if (h < minHeaderJsonBytes ||
            h > maxHeaderJsonBytes ||
            p < 0 ||
            p > maxPayloadBytes) {
          throw const ApiException('INVALID_MMRF_LENGTH');
        }
        if (p > 0 &&
            frameType != MmrfType.uploadChunk &&
            frameType != MmrfType.downloadChunk) {
          throw const ApiException('INVALID_MMRF_PAYLOAD');
        }

        final totalFrameBytes = fixedHeaderBytes + h + p;
        if (buffer.length - readOffset < totalFrameBytes) {
          // Chưa đủ byte cho H + P, đợi phần tiếp theo của stream HTTP.
          break;
        }

        final uuidBytes = Uint8List.sublistView(
          buffer,
          readOffset + 16,
          readOffset + 32,
        );
        final frameUuid = bytesToUuid(uuidBytes);
        if (targetUuid != null && frameUuid != targetUuid) {
          throw const ApiException('UUID_MISMATCH');
        }

        final headerStart = readOffset + fixedHeaderBytes;
        final payloadStart = headerStart + h;
        final frameEnd = payloadStart + p;

        Map<String, dynamic> headerMap;
        try {
          final decoded = jsonDecode(
            utf8.decode(Uint8List.sublistView(buffer, headerStart, payloadStart)),
          );
          if (decoded is! Map<String, dynamic>) {
            throw const FormatException('MMRF header must be JSON object');
          }
          _checkDepth(decoded, 1);
          headerMap = decoded;
        } on ApiException {
          rethrow;
        } catch (_) {
          throw const ApiException('INVALID_MMRF_HEADER');
        }

        final payloadCopy = p == 0
            ? Uint8List(0)
            : Uint8List.fromList(
                Uint8List.sublistView(buffer, payloadStart, frameEnd),
              );
        readOffset = frameEnd;

        if (frameType == MmrfType.error) {
          final code = headerMap['code'];
          final msg = headerMap['message'];
          throw ApiException(
            code is String && code.isNotEmpty ? code : 'TRANSFER_ERROR',
            message: msg is String ? msg : '',
          );
        }

        yield MmrfFrame(
          type: frameType,
          uuid: frameUuid,
          header: headerMap,
          payload: payloadCopy,
        );
      }
      compactIfNeeded();
    }

    if (buffer.length - readOffset != 0) {
      throw const ApiException('INCOMPLETE_MMRF_FRAME');
    }
  }
}

/// Kết quả hỏi `TRANSFER_STATUS` (type 13) trước khi tiếp tục một lượt upload dở.
final class TransferStatusReply {
  final String status;
  final int offset;
  final MeetingFile? completedFile;

  const TransferStatusReply({
    required this.status,
    required this.offset,
    this.completedFile,
  });

  bool get isCompleted => completedFile != null || status == 'COMPLETED';
}

/// Sự kiện đề nghị tải tệp trực tiếp qua WebRTC DataChannel (`P2P_RTC_OFFER`).
final class P2pFileOfferEvent {
  final String transferId;
  final int fileId;
  final String? shareId;
  final String? participantId;
  final String sdp;

  const P2pFileOfferEvent({
    required this.transferId,
    required this.fileId,
    this.shareId,
    this.participantId,
    required this.sdp,
  });

  factory P2pFileOfferEvent.fromJson(Map<String, dynamic> json) =>
      P2pFileOfferEvent(
        transferId: json['transferId'] as String,
        fileId: json['fileId'] as int,
        shareId: json['shareId'] as String?,
        participantId: json['participantId'] as String?,
        sdp: json['sdp'] as String,
      );
}

/// Sự kiện trả lời SDP cho lượt tải tệp P2P (`P2P_RTC_ANSWER`).
final class P2pFileAnswerEvent {
  final String transferId;
  final int fileId;
  final String? participantId;
  final String sdp;

  const P2pFileAnswerEvent({
    required this.transferId,
    required this.fileId,
    this.participantId,
    required this.sdp,
  });

  factory P2pFileAnswerEvent.fromJson(Map<String, dynamic> json) =>
      P2pFileAnswerEvent(
        transferId: json['transferId'] as String,
        fileId: json['fileId'] as int,
        participantId: json['participantId'] as String?,
        sdp: json['sdp'] as String,
      );
}

/// Lớp giao tiếp danh mục tệp WSS (`FILES_WATCH`, `FILES_DELTA`, `FILES_RESYNC`),
/// khung nhị phân MMRF v1 (`POST /api/v1/transfers`) và tín hiệu P2P DataChannel (`P2P_RTC_*`).
final class FileApi {
  FileApi({required this._api, required this._signal});

  final ApiClient _api;
  final SignalGateway _signal;

  ApiClient get apiClient => _api;
  SignalGateway get signal => _signal;

  // ---------------------------------------------------------------------------
  // 1. Danh mục tệp thời gian thực qua WSS
  // ---------------------------------------------------------------------------

  /// Theo dõi và tải một trang danh mục tệp (`FILES_WATCH` -> `FILES_SNAPSHOT`).
  /// Trang đầu gửi `offset: 0`. Các trang sau gửi kèm `offset: next, version: version`.
  Future<FilePage> watchFiles({
    required String roomId,
    int offset = 0,
    int? version,
  }) async {
    final body = await _signal.request(
      'FILES_WATCH',
      <String, dynamic>{
        'offset': offset,
        'version': ?version,
      },
      roomId: roomId,
      expected: 'FILES_SNAPSHOT',
    );
    return _parse(() => FilePage.fromJson(body));
  }

  StreamSubscription<SignalEvent> onFilesDelta(
    String roomId,
    void Function(FileDelta delta) onDelta, {
    void Function(Object error)? onParseError,
  }) {
    return _signal.onEvent(
      'FILES_DELTA',
      (event) {
        try {
          onDelta(FileDelta.fromJson(event.body));
        } catch (e) {
          onParseError?.call(e);
        }
      },
      roomId: roomId,
    );
  }

  StreamSubscription<SignalEvent> onFilesResync(
    String roomId,
    void Function() onResync,
  ) => _signal.onEvent('FILES_RESYNC', (_) => onResync(), roomId: roomId);

  // ---------------------------------------------------------------------------
  // 2. Đường truyền nhị phân MMRF v1 qua HTTPS (/api/v1/transfers)
  // ---------------------------------------------------------------------------

  /// Truyền một luồng khung MMRF (`1 -> 3... -> 4`) và nhận phản hồi cuối (`UPLOAD_COMPLETE`).
  Future<MeetingFile> uploadMmrfStream({
    required String uuid,
    required Stream<Uint8List> encodedFrames,
    int? contentLength,
  }) async {
    final responseBytes = _api.transferStream(
      encodedFrames,
      contentLength: contentLength,
    );
    MmrfFrame? completed;
    await for (final frame in MmrfFrame.decodeStream(
      responseBytes,
      expectedUuid: uuid,
    )) {
      if (frame.type == MmrfType.uploadComplete) {
        completed = frame;
      }
    }
    if (completed == null) {
      throw const ApiException('INCOMPLETE_TRANSFER');
    }
    return _parseFileFromHeader(completed.header);
  }

  /// Mở luồng tải tệp MMRF (`6 DOWNLOAD_REQUEST -> 7 -> 8... -> 9`).
  Stream<MmrfFrame> downloadMmrfStream({
    required String uuid,
    required int fileId,
    required int offset,
    required String checksum,
    String? prefixChecksum,
  }) {
    if (offset > 0 && (prefixChecksum == null || prefixChecksum.isEmpty)) {
      throw const ApiException('INVALID_REQUEST');
    }
    final req = MmrfFrame(
      type: MmrfType.downloadRequest,
      uuid: uuid,
      header: <String, dynamic>{
        'fileId': fileId,
        'offset': offset,
        'checksum': checksum,
        'prefixChecksum': ?prefixChecksum,
      },
    ).encode();
    final raw = _api.downloadStream(req);
    return MmrfFrame.decodeStream(raw, expectedUuid: uuid);
  }

  /// Hỏi trạng thái một lượt upload MMRF dở dang (`13 TRANSFER_STATUS`).
  Future<TransferStatusReply> queryTransferStatus(String uuid) async {
    final req = MmrfFrame(type: MmrfType.transferStatus, uuid: uuid).encode();
    final frames = await MmrfFrame.decodeStream(
      _api.downloadStream(req),
      expectedUuid: uuid,
    ).toList();
    if (frames.isEmpty) {
      throw const ApiException('INVALID_RESPONSE');
    }
    final last = frames.last;
    if (last.type == MmrfType.uploadComplete) {
      return TransferStatusReply(
        status: 'COMPLETED',
        offset: 0,
        completedFile: _parseFileFromHeader(last.header),
      );
    }
    final status = last.header['status'] as String? ?? 'UNKNOWN';
    final offset = last.header['offset'] as int? ?? 0;
    return TransferStatusReply(status: status, offset: offset);
  }

  /// Hủy một lượt upload MMRF đang dở (`12 TRANSFER_CANCEL`).
  Future<void> cancelTransfer(String uuid) async {
    final req = MmrfFrame(type: MmrfType.transferCancel, uuid: uuid).encode();
    await MmrfFrame.decodeStream(
      _api.downloadStream(req),
      expectedUuid: uuid,
    ).drain<void>();
  }

  /// Lấy danh sách tệp lưu trên máy chủ qua MMRF (`19 FILE_LIST -> 11 FILE_AVAILABLE`).
  Future<List<MeetingFile>> listServerFiles({
    required int databaseRoomId,
    int afterId = 0,
  }) async {
    final uuid = MmrfFrame.generateUuid();
    final req = MmrfFrame(
      type: MmrfType.fileList,
      uuid: uuid,
      header: {'roomId': databaseRoomId, 'afterId': afterId},
    ).encode();
    final frames = await MmrfFrame.decodeStream(
      _api.downloadStream(req),
      expectedUuid: uuid,
    ).toList();
    if (frames.isEmpty || frames.last.type != MmrfType.fileAvailable) {
      throw const ApiException('INVALID_RESPONSE');
    }
    return _parse(() {
      final rawList = frames.last.header['files'] as List? ?? const [];
      return List.unmodifiable(
        rawList.cast<Map<String, dynamic>>().map(MeetingFile.fromJson),
      );
    });
  }

  // ---------------------------------------------------------------------------
  // 3. Đường chia sẻ tệp trực tiếp P2P qua WebRTC DataChannel (`P2P_RTC_*`)
  // ---------------------------------------------------------------------------

  /// Đăng ký chia sẻ một tệp cục bộ lên danh mục phòng (`P2P_RTC_SHARE` -> `P2P_FILE_REPLY`).
  Future<MeetingFile> shareP2pFile({
    required String roomId,
    required String shareId,
    required String name,
    required String mimeType,
    required int sizeBytes,
    required String checksum,
  }) async {
    final body = await _signal.request(
      'P2P_RTC_SHARE',
      <String, dynamic>{
        'shareId': shareId.toLowerCase(),
        'name': name,
        'mimeType': mimeType,
        'sizeBytes': sizeBytes,
        'checksum': checksum.toLowerCase(),
      },
      roomId: roomId,
      expected: 'P2P_FILE_REPLY',
    );
    return _parse(() {
      final raw = body['file'];
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('Missing file in P2P_FILE_REPLY');
      }
      return MeetingFile.fromJson({
        'transport': 'rtc',
        ...raw,
      });
    });
  }

  /// Ngừng chia sẻ tệp P2P (`P2P_RTC_UNSHARE`).
  Future<void> unshareP2pFile({
    required String roomId,
    required String shareId,
  }) async {
    await _signal.request(
      'P2P_RTC_UNSHARE',
      {'shareId': shareId.toLowerCase()},
      roomId: roomId,
      expected: 'P2P_FILE_REPLY',
    );
  }

  /// Gửi đề nghị tải tệp P2P (`P2P_RTC_OFFER`).
  Future<Map<String, dynamic>> sendP2pOffer({
    required String roomId,
    required String transferId,
    required int fileId,
    required String sdp,
  }) {
    if (sdp.length > 24000) {
      throw const ApiException('FRAME_LIMIT');
    }
    return _signal.request(
      'P2P_RTC_OFFER',
      <String, dynamic>{
        'transferId': transferId.toLowerCase(),
        'fileId': fileId,
        'sdp': sdp,
      },
      roomId: roomId,
      expected: 'P2P_FILE_REPLY',
    );
  }

  /// Người chia sẻ gửi SDP trả lời cho người tải (`P2P_RTC_ANSWER`).
  Future<void> sendP2pAnswer({
    required String roomId,
    required String transferId,
    required int fileId,
    required String sdp,
    String? targetParticipantId,
  }) async {
    if (sdp.length > 24000) {
      throw const ApiException('FRAME_LIMIT');
    }
    await _signal.request(
      'P2P_RTC_ANSWER',
      <String, dynamic>{
        'transferId': transferId.toLowerCase(),
        'fileId': fileId,
        'sdp': sdp,
        'targetParticipantId': ?targetParticipantId,
        'participantId': ?targetParticipantId,
      },
      roomId: roomId,
      expected: 'P2P_FILE_REPLY',
    );
  }

  StreamSubscription<SignalEvent> onP2pOffer(
    String roomId,
    void Function(P2pFileOfferEvent offer) onOffer, {
    void Function(Object error)? onParseError,
  }) {
    return _signal.onEvent(
      'P2P_RTC_OFFER',
      (event) {
        try {
          onOffer(P2pFileOfferEvent.fromJson(event.body));
        } catch (e) {
          onParseError?.call(e);
        }
      },
      roomId: roomId,
    );
  }

  StreamSubscription<SignalEvent> onP2pAnswer(
    String roomId,
    void Function(P2pFileAnswerEvent answer) onAnswer, {
    void Function(Object error)? onParseError,
  }) {
    return _signal.onEvent(
      'P2P_RTC_ANSWER',
      (event) {
        try {
          onAnswer(P2pFileAnswerEvent.fromJson(event.body));
        } catch (e) {
          onParseError?.call(e);
        }
      },
      roomId: roomId,
    );
  }

  StreamSubscription<SignalEvent> onP2pUnavailable(
    String roomId,
    void Function(Map<String, dynamic> body) onUnavailable,
  ) => _signal.onEvent(
    'P2P_FILE_UNAVAILABLE',
    (event) => onUnavailable(event.body),
    roomId: roomId,
  );

  static MeetingFile _parseFileFromHeader(Map<String, dynamic> header) {
    return _parse(() {
      final raw = header['file'] is Map<String, dynamic>
          ? header['file'] as Map<String, dynamic>
          : header;
      return MeetingFile.fromJson({'transport': 'server', ...raw});
    });
  }

  static T _parse<T>(T Function() parser) {
    try {
      return parser();
    } on FormatException {
      throw const ApiException('INVALID_RESPONSE');
    } on TypeError {
      throw const ApiException('INVALID_RESPONSE');
    }
  }
}

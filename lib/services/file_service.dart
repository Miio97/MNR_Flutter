import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../api/api_exception.dart';
import '../api/file_api.dart';
import '../model/meeting_file.dart';

/// Tệp cục bộ được người dùng chọn từ trình chọn tệp của hệ điều hành.
final class PickedLocalFile {
  final String path;
  final String name;

  const PickedLocalFile({required this.path, required this.name});
}

/// Cổng mở hộp thoại chọn tệp gốc theo từng hệ điều hành (Android / iOS / Desktop).
abstract interface class MeetingFilePicker {
  Future<List<PickedLocalFile>> pickFiles();
}

final class SystemMeetingFilePicker implements MeetingFilePicker {
  const SystemMeetingFilePicker();

  @override
  Future<List<PickedLocalFile>> pickFiles() async {
    final pickedList = await FilePicker.pickFiles(
      dialogTitle: 'Chọn tệp để gửi vào phòng họp',
      type: FileType.any,
    );
    final results = <PickedLocalFile>[];
    for (final item in pickedList) {
      final filePath = item.path;
      if (filePath == null || filePath.trim().isEmpty) continue;
      final display = item.name.trim().isNotEmpty
          ? item.name.trim()
          : p.basename(filePath);
      results.add(PickedLocalFile(path: filePath, name: display));
    }
    return results;
  }
}

/// Cổng xuất / lưu / mở tệp đã tải về qua giao diện gốc của hệ điều hành.
abstract interface class MeetingFileExporter {
  Future<void> exportFile({
    required String filePath,
    required String fileName,
    String? mimeType,
    Rect? sharePositionOrigin,
  });
}

final class SystemMeetingFileExporter implements MeetingFileExporter {
  const SystemMeetingFileExporter();

  @override
  Future<void> exportFile({
    required String filePath,
    required String fileName,
    String? mimeType,
    Rect? sharePositionOrigin,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(
            filePath,
            mimeType: mimeType,
            name: fileName,
          ),
        ],
        title: fileName,
        subject: fileName,
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
  }
}

/// Token hủy một lượt truyền tệp MMRF hoặc P2P đang chạy.
final class FileCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void onCancel(void Function() cb) {
    if (_cancelled) {
      cb();
    } else {
      _listeners.add(cb);
    }
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final cb in List<void Function()>.from(_listeners)) {
      try {
        cb();
      } catch (_) {}
    }
    _listeners.clear();
  }
}

/// Kênh truyền dữ liệu P2P trừu tượng hóa `RTCDataChannel` để chạy thật qua WebRTC
/// và kiểm thử đơn vị không phụ thuộc plugin gốc.
abstract interface class P2pTransferPeer {
  Future<String> createOfferSdp({
    required void Function(Uint8List chunk) onBinaryChunk,
    required void Function() onOpen,
    required void Function() onClosed,
  });
  Future<void> applyAnswerSdp(String answerSdp);
  Future<String> acceptOfferAndCreateAnswerSdp(
    String offerSdp, {
    required void Function(String textRequest) onTextRequest,
    required void Function() onClosed,
  });
  Future<void> sendText(String text);
  Future<void> sendBinary(Uint8List bytes);
  Future<void> close();
}

abstract interface class P2pPeerGateway {
  Future<P2pTransferPeer> createPeer({required List<dynamic> stunIceServers});
}

final class _WebRtcP2pTransferPeer implements P2pTransferPeer {
  _WebRtcP2pTransferPeer(this._pc);

  final RTCPeerConnection _pc;
  RTCDataChannel? _channel;
  bool _closed = false;

  void _bindChannel(
    RTCDataChannel ch, {
    void Function(Uint8List chunk)? onBinaryChunk,
    void Function(String textRequest)? onTextRequest,
    void Function()? onOpen,
    void Function()? onClosed,
  }) {
    _channel = ch;
    ch.onDataChannelState = (state) {
      if (_closed) return;
      if (state == RTCDataChannelState.RTCDataChannelOpen) {
        onOpen?.call();
      } else if (state == RTCDataChannelState.RTCDataChannelClosed) {
        onClosed?.call();
      }
    };
    ch.onMessage = (RTCDataChannelMessage msg) {
      if (_closed) return;
      if (msg.isBinary) {
        onBinaryChunk?.call(msg.binary);
      } else {
        onTextRequest?.call(msg.text);
      }
    };
    if (ch.state == RTCDataChannelState.RTCDataChannelOpen) {
      onOpen?.call();
    }
  }

  Future<String> _gatherNonRelaySdp({required bool answer}) async {
    final complete = Completer<void>();
    Timer? settleTimer;
    _pc.onIceGatheringState = (state) {
      if (state == RTCIceGatheringState.RTCIceGatheringStateComplete &&
          !complete.isCompleted) {
        complete.complete();
      }
    };
    _pc.onIceCandidate = (_) {
      settleTimer?.cancel();
      settleTimer = Timer(const Duration(milliseconds: 900), () {
        if (!complete.isCompleted) complete.complete();
      });
    };

    final desc = answer ? await _pc.createAnswer() : await _pc.createOffer();
    await _pc.setLocalDescription(desc);
    if (_pc.iceGatheringState !=
        RTCIceGatheringState.RTCIceGatheringStateComplete) {
      await complete.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () {},
      );
    }
    settleTimer?.cancel();
    final rawSdp = (await _pc.getLocalDescription())?.sdp ?? desc.sdp ?? '';
    final stripped = FileService.stripRelayCandidates(rawSdp);
    if (stripped.isEmpty || stripped.length > 24000) {
      throw const ApiException('FRAME_LIMIT');
    }
    return stripped;
  }

  @override
  Future<String> createOfferSdp({
    required void Function(Uint8List chunk) onBinaryChunk,
    required void Function() onOpen,
    required void Function() onClosed,
  }) async {
    final init = RTCDataChannelInit()..ordered = true;
    final ch = await _pc.createDataChannel('mmr-file-v1', init);
    _bindChannel(
      ch,
      onBinaryChunk: onBinaryChunk,
      onOpen: onOpen,
      onClosed: onClosed,
    );
    return _gatherNonRelaySdp(answer: false);
  }

  @override
  Future<void> applyAnswerSdp(String answerSdp) async {
    await _pc.setRemoteDescription(
      RTCSessionDescription(
        FileService.stripRelayCandidates(answerSdp),
        'answer',
      ),
    );
  }

  @override
  Future<String> acceptOfferAndCreateAnswerSdp(
    String offerSdp, {
    required void Function(String textRequest) onTextRequest,
    required void Function() onClosed,
  }) async {
    _pc.onDataChannel = (ch) {
      if (ch.label == 'mmr-file-v1') {
        _bindChannel(ch, onTextRequest: onTextRequest, onClosed: onClosed);
      }
    };
    await _pc.setRemoteDescription(
      RTCSessionDescription(
        FileService.stripRelayCandidates(offerSdp),
        'offer',
      ),
    );
    return _gatherNonRelaySdp(answer: true);
  }

  @override
  Future<void> sendText(String text) async {
    final ch = _channel;
    if (_closed || ch == null) throw const ApiException('CONNECTION_CLOSED');
    await ch.send(RTCDataChannelMessage(text));
  }

  @override
  Future<void> sendBinary(Uint8List bytes) async {
    final ch = _channel;
    if (_closed || ch == null) throw const ApiException('CONNECTION_CLOSED');
    await ch.send(RTCDataChannelMessage.fromBinary(bytes));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _channel?.close();
    } catch (_) {}
    try {
      await _pc.close();
    } catch (_) {}
    try {
      await _pc.dispose();
    } catch (_) {}
  }
}

final class _DefaultP2pPeerGateway implements P2pPeerGateway {
  const _DefaultP2pPeerGateway();

  @override
  Future<P2pTransferPeer> createPeer({
    required List<dynamic> stunIceServers,
  }) async {
    final pc = await createPeerConnection({
      'iceServers': stunIceServers,
      'sdpSemantics': 'unified-plan',
    });
    return _WebRtcP2pTransferPeer(pc);
  }
}

/// Thông tin tệp nguồn đang được máy này chia sẻ trực tiếp qua `P2P_RTC_SHARE`.
final class LocalP2pShare {
  final String shareId;
  final MeetingFile metadata;
  final String localPath;

  const LocalP2pShare({
    required this.shareId,
    required this.metadata,
    required this.localPath,
  });
}

/// Dịch vụ xử lý băm SHA-256 theo luồng, đóng khung MMRF upload/resume/download,
/// truyền tệp trực tiếp qua WebRTC DataChannel (`mmr-file-v1`) và quản lý tệp tạm an toàn.
final class FileService {
  FileService({
    required this.fileApi,
    MeetingFilePicker? picker,
    MeetingFileExporter? exporter,
    P2pPeerGateway? p2pGateway,
    Future<Directory> Function()? baseDirectoryProvider,
  }) : picker = picker ?? const SystemMeetingFilePicker(),
       exporter = exporter ?? const SystemMeetingFileExporter(),
       _p2pGateway = p2pGateway ?? const _DefaultP2pPeerGateway(),
       _baseDirProvider = baseDirectoryProvider ?? getApplicationSupportDirectory;

  static const int defaultMmrfChunkBytes = 65536;
  static const int p2pChunkBytes = 16384;
  static const int maxNameChars = 255;
  static const int maxMimeChars = 100;

  final FileApi fileApi;
  final MeetingFilePicker picker;
  final MeetingFileExporter exporter;
  final P2pPeerGateway _p2pGateway;
  final Future<Directory> Function() _baseDirProvider;

  final Map<String, LocalP2pShare> _sharesById = {};
  final Map<int, LocalP2pShare> _sharesByFileId = {};
  final Map<String, P2pTransferPeer> _activeP2pSenders = {};
  final Map<String, Completer<P2pFileAnswerEvent>> _pendingP2pAnswers = {};

  List<LocalP2pShare> get activeShares =>
      List.unmodifiable(_sharesById.values);

  bool isOwnedShare(MeetingFile file) =>
      file.transport == 'rtc' && _sharesByFileId.containsKey(file.id);

  LocalP2pShare? shareForFileId(int fileId) => _sharesByFileId[fileId];

  /// Loại bỏ mọi dòng `a=candidate:... typ relay` trong SDP theo đúng yêu cầu của
  /// backend đối với đường truyền tệp P2P (`docs/api/file_transfer.md`).
  static String stripRelayCandidates(String sdp) {
    final lines = sdp.split('\r\n');
    final filtered = <String>[];
    for (final line in lines) {
      if ((line.startsWith('a=candidate:') ||
              line.startsWith('candidate:')) &&
          RegExp(r'\btyp\s+relay\b').hasMatch(line)) {
        continue;
      }
      filtered.add(line);
    }
    return filtered.join('\r\n');
  }

  /// Chỉ giữ lại máy chủ `stun:` cho kênh P2P DataChannel để không sinh candidate relay.
  static List<Map<String, dynamic>> filterStunOnlyIce(List<dynamic> rawServers) {
    final out = <Map<String, dynamic>>[];
    for (final item in rawServers) {
      if (item is! Map) continue;
      final urls = item['urls'];
      final stunUrls = <String>[];
      if (urls is String && urls.toLowerCase().startsWith('stun:')) {
        stunUrls.add(urls);
      } else if (urls is Iterable) {
        for (final u in urls) {
          if (u is String && u.toLowerCase().startsWith('stun:')) {
            stunUrls.add(u);
          }
        }
      }
      if (stunUrls.isNotEmpty) {
        out.add({'urls': stunUrls});
      }
    }
    return out;
  }

  /// Làm sạch `originalName` để không bao giờ chứa ký tự nhảy thư mục (`..`, `/`, `\`).
  static String sanitizeFileName(String rawName) {
    var base = rawName
        .replaceAll('\\', '_')
        .replaceAll('/', '_')
        .replaceAll(RegExp(r'[\x00-\x1F\x7F<>:"|?*]'), '_')
        .replaceAll(RegExp(r'\.{2,}'), '_')
        .trim();
    while (base.startsWith('.')) {
      base = base.substring(1).trim();
    }
    if (base.isEmpty || base == '.' || base == '..') {
      base = 'tep_chia_se';
    }
    if (base.length > 180) {
      final ext = p.extension(base);
      final stem = p.basenameWithoutExtension(base);
      final allowedStem = max(1, 180 - ext.length);
      base = '${stem.substring(0, min(stem.length, allowedStem))}$ext';
    }
    return base;
  }

  /// Đoán MIME an toàn theo phần mở rộng (tối đa 100 ký tự).
  static String guessMimeType(String fileName) {
    final ext = p.extension(fileName).toLowerCase();
    final mime = switch (ext) {
      '.pdf' => 'application/pdf',
      '.png' => 'image/png',
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.webp' => 'image/webp',
      '.gif' => 'image/gif',
      '.svg' => 'image/svg+xml',
      '.mp4' => 'video/mp4',
      '.webm' => 'video/webm',
      '.mp3' => 'audio/mpeg',
      '.wav' => 'audio/wav',
      '.m4a' => 'audio/mp4',
      '.txt' => 'text/plain',
      '.md' => 'text/markdown',
      '.csv' => 'text/csv',
      '.json' => 'application/json',
      '.zip' => 'application/zip',
      '.doc' => 'application/msword',
      '.docx' =>
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      '.xls' => 'application/vnd.ms-excel',
      '.xlsx' =>
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      '.ppt' => 'application/vnd.ms-powerpoint',
      '.pptx' =>
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      _ => 'application/octet-stream',
    };
    return mime.length <= maxMimeChars ? mime : 'application/octet-stream';
  }

  /// Tính SHA-256 theo luồng (64 ký tự hex thường) mà không nạp cả tệp vào RAM.
  /// Nếu truyền [maxBytes], chỉ tính từ byte 0 đến trước [maxBytes] (dùng cho `prefixChecksum`).
  Future<String> computeSha256(File file, {int? maxBytes}) async {
    final stream = maxBytes == null ? file.openRead() : file.openRead(0, maxBytes);
    final digest = await sha256.bind(stream).first;
    return digest.toString().toLowerCase();
  }

  Future<Directory> _sessionDir(String subFolder, String roomIdentity) async {
    final base = await _baseDirProvider();
    final safeRoom = roomIdentity.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final dir = Directory(p.join(base.path, 'mmr_files', subFolder, safeRoom));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _allocateUniqueDownloadFile(
    String roomIdentity,
    String originalName,
  ) async {
    final dir = await _sessionDir('downloads', roomIdentity);
    final safe = sanitizeFileName(originalName);
    final stem = p.basenameWithoutExtension(safe);
    final ext = p.extension(safe);
    var candidate = File(p.join(dir.path, safe));
    var counter = 1;
    while (await candidate.exists()) {
      candidate = File(p.join(dir.path, '$stem ($counter)$ext'));
      counter++;
    }
    return candidate;
  }

  // ---------------------------------------------------------------------------
  // Upload & Tiếp tục qua MMRF HTTPS (/api/v1/transfers)
  // ---------------------------------------------------------------------------

  /// Gửi tệp lên máy chủ qua khung MMRF (`1 UPLOAD_INIT -> 3 UPLOAD_CHUNK... -> 4 UPLOAD_COMPLETE`).
  /// Nếu [resume] là `true`, hỏi `13 TRANSFER_STATUS` trước để chỉ gửi phần byte còn thiếu.
  Future<MeetingFile> uploadViaMmrf({
    required String uuid,
    required int databaseRoomId,
    required String roomIdentity,
    required File sourceFile,
    required String originalName,
    required String mimeType,
    required int sizeBytes,
    required String checksum,
    int chunkSize = defaultMmrfChunkBytes,
    bool resume = false,
    FileCancelToken? cancelToken,
    void Function(int sentBytes, int totalBytes)? onProgress,
  }) async {
    final safeChunk = chunkSize.clamp(1024, MmrfFrame.maxPayloadBytes);
    var startOffset = 0;

    if (resume) {
      final status = await fileApi.queryTransferStatus(uuid);
      if (status.isCompleted && status.completedFile != null) {
        onProgress?.call(sizeBytes, sizeBytes);
        return status.completedFile!;
      }
      if (status.offset > 0 && status.offset <= sizeBytes) {
        startOffset = status.offset;
      }
    }

    if (cancelToken?.isCancelled == true) {
      throw const ApiException('CANCELLED');
    }

    final displayName = originalName.length > maxNameChars
        ? originalName.substring(0, maxNameChars)
        : originalName;

    Stream<Uint8List> frameStream() async* {
      final initFrame = MmrfFrame(
        type: MmrfType.uploadInit,
        uuid: uuid,
        header: <String, dynamic>{
          'roomId': databaseRoomId,
          'roomIdentity': roomIdentity,
          'originalName': displayName,
          'mimeType': mimeType,
          'sizeBytes': sizeBytes,
          'checksum': checksum,
        },
      ).encode();
      yield initFrame;

      var offset = startOffset;
      onProgress?.call(offset, sizeBytes);

      if (offset < sizeBytes) {
        final reader = await sourceFile.open(mode: FileMode.read);
        try {
          await reader.setPosition(offset);
          while (offset < sizeBytes) {
            if (cancelToken?.isCancelled == true) {
              throw const ApiException('CANCELLED');
            }
            final toRead = min(safeChunk, sizeBytes - offset);
            final bytes = await reader.read(toRead);
            if (bytes.isEmpty) {
              throw const ApiException('FILE_CHANGED');
            }
            final chunkFrame = MmrfFrame(
              type: MmrfType.uploadChunk,
              uuid: uuid,
              header: {'offset': offset},
              payload: bytes,
            ).encode();
            offset += bytes.length;
            yield chunkFrame;
            onProgress?.call(offset, sizeBytes);
          }
        } finally {
          await reader.close();
        }
      }

      if (cancelToken?.isCancelled == true) {
        throw const ApiException('CANCELLED');
      }

      yield MmrfFrame(type: MmrfType.uploadComplete, uuid: uuid).encode();
    }

    try {
      return await fileApi.uploadMmrfStream(
        uuid: uuid,
        encodedFrames: frameStream(),
      );
    } catch (e) {
      if (cancelToken?.isCancelled == true) {
        unawaited(fileApi.cancelTransfer(uuid).catchError((Object _) {}));
        throw const ApiException('CANCELLED');
      }
      rethrow;
    }
  }

  /// Hủy một lượt upload MMRF đang dở trên máy chủ (`12 TRANSFER_CANCEL`).
  Future<void> cancelMmrfUpload(String uuid) async {
    try {
      await fileApi.cancelTransfer(uuid);
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Download qua MMRF HTTPS (/api/v1/transfers)
  // ---------------------------------------------------------------------------

  /// Tải tệp từ máy chủ qua MMRF (`6 -> 7 -> 8... -> 9`), hỗ trợ nối tiếp `.part`
  /// trong cùng phiên họp kèm `prefixChecksum` và kiểm tra SHA-256 toàn phần.
  Future<File> downloadViaMmrf({
    required String roomIdentity,
    required MeetingFile file,
    FileCancelToken? cancelToken,
    void Function(int receivedBytes, int totalBytes)? onProgress,
  }) async {
    final expectedChecksum = (file.checksum ?? '').toLowerCase();
    final tempDir = await _sessionDir('partial', roomIdentity);
    final partFile = File(p.join(tempDir.path, 'mmrf_${file.id}.part'));

    Future<File> attempt({required bool allowResume}) async {
      var startOffset = 0;
      String? prefixSha;

      if (allowResume && await partFile.exists()) {
        final existingLen = await partFile.length();
        if (existingLen > 0 && existingLen < file.sizeBytes) {
          startOffset = existingLen;
          prefixSha = await computeSha256(partFile, maxBytes: existingLen);
        } else if (existingLen >= file.sizeBytes) {
          await partFile.delete();
        }
      } else if (await partFile.exists()) {
        await partFile.delete();
      }

      final uuid = MmrfFrame.generateUuid();
      final stream = fileApi.downloadMmrfStream(
        uuid: uuid,
        fileId: file.id,
        offset: startOffset,
        checksum: expectedChecksum,
        prefixChecksum: prefixSha,
      );

      final sink = partFile.openWrite(
        mode: startOffset > 0 ? FileMode.append : FileMode.writeOnly,
      );
      var currentOffset = startOffset;
      var gotAccept = false;
      var gotComplete = false;
      onProgress?.call(currentOffset, file.sizeBytes);

      try {
        await for (final frame in stream) {
          if (cancelToken?.isCancelled == true) {
            throw const ApiException('CANCELLED');
          }
          if (frame.type == MmrfType.downloadAccept) {
            final meta = frame.header['file'];
            if (meta is Map<String, dynamic>) {
              if (meta['id'] != file.id) {
                throw const ApiException('INVALID_RESPONSE');
              }
              final srvSum = (meta['checksum'] as String?)?.toLowerCase();
              if (expectedChecksum.isNotEmpty &&
                  srvSum != null &&
                  srvSum.isNotEmpty &&
                  srvSum != expectedChecksum) {
                throw const ApiException('CHECKSUM_MISMATCH');
              }
            }
            final acceptedOffset = frame.header['offset'] as int? ?? startOffset;
            if (acceptedOffset != currentOffset) {
              throw const ApiException('INVALID_OFFSET');
            }
            gotAccept = true;
          } else if (frame.type == MmrfType.downloadChunk) {
            if (!gotAccept) throw const ApiException('INVALID_RESPONSE');
            final chunkOffset = frame.header['offset'] as int? ?? -1;
            if (chunkOffset != currentOffset) {
              throw const ApiException('INVALID_OFFSET');
            }
            sink.add(frame.payload);
            currentOffset += frame.payload.length;
            onProgress?.call(currentOffset, file.sizeBytes);
          } else if (frame.type == MmrfType.downloadComplete) {
            gotComplete = true;
            break;
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
      }

      if (!gotComplete || currentOffset != file.sizeBytes) {
        throw const ApiException('INCOMPLETE_TRANSFER');
      }

      if (expectedChecksum.isNotEmpty) {
        final actualChecksum = await computeSha256(partFile);
        if (actualChecksum != expectedChecksum) {
          await partFile.delete();
          throw const ApiException('CHECKSUM_MISMATCH');
        }
      }

      final finalFile = await _allocateUniqueDownloadFile(
        roomIdentity,
        file.originalName,
      );
      await partFile.rename(finalFile.path);
      return finalFile;
    }

    try {
      return await attempt(allowResume: true);
    } on ApiException catch (e) {
      if (e.code == 'PREFIX_MISMATCH' || e.code == 'INVALID_OFFSET') {
        if (await partFile.exists()) {
          await partFile.delete();
        }
        return attempt(allowResume: false);
      }
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Chia sẻ & Tải tệp trực tiếp qua WebRTC DataChannel (P2P_RTC_*)
  // ---------------------------------------------------------------------------

  /// Đăng ký chia sẻ tệp cục bộ qua `P2P_RTC_SHARE` và lưu đường dẫn nguồn để phục vụ peer tải.
  Future<LocalP2pShare> shareViaP2p({
    required String roomId,
    required File sourceFile,
    required String originalName,
    required String mimeType,
    required int sizeBytes,
    required String checksum,
  }) async {
    final shareId = MmrfFrame.generateUuid();
    final displayName = originalName.length > maxNameChars
        ? originalName.substring(0, maxNameChars)
        : originalName;
    final meta = await fileApi.shareP2pFile(
      roomId: roomId,
      shareId: shareId,
      name: displayName,
      mimeType: mimeType,
      sizeBytes: sizeBytes,
      checksum: checksum,
    );
    final share = LocalP2pShare(
      shareId: shareId,
      metadata: meta,
      localPath: sourceFile.path,
    );
    _sharesById[shareId] = share;
    _sharesByFileId[meta.id] = share;
    return share;
  }

  /// Ngừng chia sẻ một tệp P2P cụ thể (`P2P_RTC_UNSHARE`).
  Future<void> unshareP2p({
    required String roomId,
    required int fileId,
  }) async {
    final share = _sharesByFileId.remove(fileId);
    if (share == null) return;
    _sharesById.remove(share.shareId);
    await fileApi.unshareP2pFile(roomId: roomId, shareId: share.shareId);
  }

  /// Ghi nhận `P2P_RTC_ANSWER` đẩy tới cho lượt tải đang chờ.
  void handleIncomingP2pAnswer(P2pFileAnswerEvent event) {
    final pending = _pendingP2pAnswers.remove(event.transferId.toLowerCase());
    if (pending != null && !pending.isCompleted) {
      pending.complete(event);
    }
  }

  /// Phục vụ một yêu cầu `P2P_RTC_OFFER` từ thành viên khác muốn tải tệp mình đang chia sẻ.
  Future<void> handleIncomingP2pOffer({
    required String roomId,
    required P2pFileOfferEvent offer,
    required List<dynamic> rawIceServers,
  }) async {
    final share =
        (offer.shareId != null ? _sharesById[offer.shareId!] : null) ??
        _sharesByFileId[offer.fileId];
    if (share == null) return;

    final source = File(share.localPath);
    if (!await source.exists()) return;

    final stunOnly = filterStunOnlyIce(rawIceServers);
    final peer = await _p2pGateway.createPeer(stunIceServers: stunOnly);
    final transferKey = offer.transferId.toLowerCase();
    await _activeP2pSenders.remove(transferKey)?.close();
    _activeP2pSenders[transferKey] = peer;

    RandomAccessFile? raf;
    Future<void> cleanup() async {
      _activeP2pSenders.remove(transferKey);
      try {
        await raf?.close();
      } catch (_) {}
      raf = null;
      await peer.close();
    }

    try {
      raf = await source.open(mode: FileMode.read);
      final totalSize = share.metadata.sizeBytes;

      final answerSdp = await peer.acceptOfferAndCreateAnswerSdp(
        offer.sdp,
        onClosed: () => unawaited(cleanup()),
        onTextRequest: (text) async {
          final requestedOffset = int.tryParse(text.trim());
          if (requestedOffset == null ||
              requestedOffset < 0 ||
              requestedOffset >= totalSize ||
              raf == null) {
            return;
          }
          try {
            final len = min(p2pChunkBytes, totalSize - requestedOffset);
            await raf!.setPosition(requestedOffset);
            final chunk = await raf!.read(len);
            await peer.sendBinary(chunk);
          } catch (_) {
            await cleanup();
          }
        },
      );

      await fileApi.sendP2pAnswer(
        roomId: roomId,
        transferId: transferKey,
        fileId: offer.fileId,
        sdp: answerSdp,
        targetParticipantId: offer.participantId,
      );
    } catch (_) {
      await cleanup();
    }
  }

  /// Tải tệp `rtc:*` từ người chia sẻ qua kênh WebRTC DataChannel `mmr-file-v1`.
  Future<File> downloadViaP2p({
    required String roomId,
    required MeetingFile file,
    required List<dynamic> rawIceServers,
    FileCancelToken? cancelToken,
    void Function(int receivedBytes, int totalBytes)? onProgress,
  }) async {
    final transferId = MmrfFrame.generateUuid();
    final stunOnly = filterStunOnlyIce(rawIceServers);
    final peer = await _p2pGateway.createPeer(stunIceServers: stunOnly);
    final tempDir = await _sessionDir('partial', roomId);
    final partFile = File(p.join(tempDir.path, 'rtc_${file.id}_$transferId.part'));
    final sink = partFile.openWrite(mode: FileMode.writeOnly);

    final done = Completer<void>();
    final channelOpened = Completer<void>();
    final answerCompleter = Completer<P2pFileAnswerEvent>();
    _pendingP2pAnswers[transferId] = answerCompleter;

    var received = 0;

    cancelToken?.onCancel(() {
      if (!done.isCompleted) {
        done.completeError(const ApiException('CANCELLED'));
      }
    });

    try {
      final offerSdp = await peer.createOfferSdp(
        onOpen: () {
          if (!channelOpened.isCompleted) channelOpened.complete();
        },
        onClosed: () {
          if (!done.isCompleted && received < file.sizeBytes) {
            done.completeError(const ApiException('P2P_FILE_UNAVAILABLE'));
          }
        },
        onBinaryChunk: (chunk) {
          if (done.isCompleted) return;
          if (chunk.isEmpty || received + chunk.length > file.sizeBytes) {
            done.completeError(const ApiException('INVALID_RESPONSE'));
            return;
          }
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, file.sizeBytes);
          if (received == file.sizeBytes) {
            done.complete();
          } else {
            unawaited(
              peer.sendText('$received').catchError((Object e) {
                if (!done.isCompleted) {
                  done.completeError(const ApiException('CONNECTION_CLOSED'));
                }
              }),
            );
          }
        },
      );

      final offerReply = await fileApi.sendP2pOffer(
        roomId: roomId,
        transferId: transferId,
        fileId: file.id,
        sdp: offerSdp,
      );

      // Nếu máy chủ trả trực tiếp sdp trong reply hoặc đẩy qua sự kiện P2P_RTC_ANSWER:
      final inlineSdp = offerReply['sdp'] as String?;
      final answerSdp = (inlineSdp != null && inlineSdp.isNotEmpty)
          ? inlineSdp
          : (await answerCompleter.future.timeout(
              const Duration(seconds: 15),
            )).sdp;

      await peer.applyAnswerSdp(answerSdp);
      await channelOpened.future.timeout(const Duration(seconds: 12));

      onProgress?.call(0, file.sizeBytes);
      if (file.sizeBytes == 0) {
        if (!done.isCompleted) done.complete();
      } else {
        await peer.sendText('0');
      }

      await done.future.timeout(const Duration(minutes: 5));
      await sink.flush();
      await sink.close();

      final expectedChecksum = (file.checksum ?? '').toLowerCase();
      if (expectedChecksum.isNotEmpty) {
        final actual = await computeSha256(partFile);
        if (actual != expectedChecksum) {
          await partFile.delete();
          throw const ApiException('CHECKSUM_MISMATCH');
        }
      }

      final finalFile = await _allocateUniqueDownloadFile(
        roomId,
        file.originalName,
      );
      await partFile.rename(finalFile.path);
      return finalFile;
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      if (await partFile.exists()) {
        try {
          await partFile.delete();
        } catch (_) {}
      }
      if (e is TimeoutException) {
        throw const ApiException('TIMEOUT');
      }
      rethrow;
    } finally {
      _pendingP2pAnswers.remove(transferId);
      await peer.close();
    }
  }

  /// Dọn toàn bộ các kênh P2P, chia sẻ cục bộ và tệp tạm của phiên phòng vừa đóng.
  Future<void> clearRoomSession({String? roomId, bool notifyServer = true}) async {
    if (notifyServer && roomId != null && fileApi.signal.connected) {
      for (final share in _sharesById.values.toList()) {
        try {
          await fileApi.unshareP2pFile(roomId: roomId, shareId: share.shareId);
        } catch (_) {}
      }
    }
    _sharesById.clear();
    _sharesByFileId.clear();

    for (final c in _pendingP2pAnswers.values) {
      if (!c.isCompleted) {
        c.completeError(const ApiException('CONNECTION_CLOSED'));
      }
    }
    _pendingP2pAnswers.clear();

    final peers = _activeP2pSenders.values.toList();
    _activeP2pSenders.clear();
    for (final peer in peers) {
      await peer.close();
    }
  }
}

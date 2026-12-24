part of 'mock_meeting_controller.dart';

// Only the meeting payloads from docs/api/examples/responses/ws-*.json.
// The preview runs offline. Tests compare these values with the source files.

const _joinSample = <String, dynamic>{
  'selfParticipantId': 'p_demo',
  'room': {
    'roomId': 'r_demo',
    'joinCode': 'MMR-ABCDEFGHJKLMNPQR',
    'name': 'Họp thử',
    'status': 'ACTIVE',
    'locked': false,
    'capacity': 0,
    'hostParticipantId': 'p_demo',
    'revision': 12,
    'participants': [
      {
        'participantId': 'p_demo',
        'displayName': 'Ngọc',
        'role': 'HOST',
        'mediaState': {
          'micRequested': false,
          'cameraRequested': true,
          'shareRequested': false,
          'audioPublishing': false,
          'videoPublishing': false,
          'sharePublishing': false,
        },
        'stickersAllowed': false,
      },
    ],
    'collaborationRoom': {
      'id': 71,
      'name': 'Họp thử',
      'code': 'MMR-ABCDEFGHJKLMNPQR',
      'hostId': 9,
      'createdAt': '2026-05-05T08:00:00.123Z',
      'status': 'DANG_HOAT_DONG',
      'locked': false,
      'capacity': 0,
      'people': 1,
      'participants': [
        {'userId': 9, 'displayName': 'Ngọc', 'role': 'CHU_PHONG'},
      ],
      'roomType': 'MEETING',
    },
    'roomType': 'MEETING',
  },
};

const _admissionSample = <String, dynamic>{
  'roomId': 'r_demo',
  'version': 5,
  'state': {
    'success': true,
    'code': 'OK',
    'message': '',
    'room': {
      'id': 71,
      'name': 'Họp thử',
      'code': 'MMR-ABCDEFGHJKLMNPQR',
      'capacity': 20,
      'locked': false,
      'approval': true,
      'closed': false,
    },
    'ticket': 'p_demo',
    'members': [],
    'waiting': [
      {
        'userId': 10,
        'name': 'Minh',
        'host': false,
        'microphone': false,
        'camera': false,
      },
    ],
    'pending': false,
  },
};

const _historySample = <String, dynamic>{
  'messages': [
    {
      'id': 1,
      'userId': 9,
      'displayName': 'Ngọc',
      'content': 'Xin chào!',
      'sentAt': '2026-05-05T08:00:00.123Z',
    },
  ],
};

const _messageSample = <String, dynamic>{
  'id': 1,
  'userId': 9,
  'displayName': 'Ngọc',
  'content': 'Xin chào!',
  'sentAt': '2026-05-05T08:00:00.123Z',
  'clientMessageId': 'client_1',
};

const _filesSample = <String, dynamic>{
  'files': [
    {
      'id': 44,
      'roomId': 71,
      'userId': 9,
      'senderName': 'Ngọc',
      'originalName': 'ảnh.png',
      'mimeType': 'image/png',
      'sizeBytes': 70000,
      'checksum':
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      'createdAt': '2026-05-05T08:00:00.123Z',
      'transport': 'server',
    },
    {
      'id': 44,
      'roomId': 71,
      'userId': 9,
      'senderName': 'Ngọc',
      'originalName': 'ảnh.png',
      'mimeType': 'image/png',
      'sizeBytes': 70000,
      'checksum':
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      'createdAt': '2026-05-05T08:00:00.123Z',
      'transport': 'rtc',
    },
  ],
  'version': 1,
  'next': 2,
  'more': false,
};

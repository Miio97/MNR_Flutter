import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnr_flutter/api/api_client.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/api/connection_state.dart';
import 'package:mnr_flutter/api/signaling_client.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/game_controller.dart';
import 'package:mnr_flutter/services/room_session_service.dart';
import 'package:mnr_flutter/services/session_service.dart';

JsonMap _idle(int revision, {bool open = false}) => {
  'revision': revision,
  'session': open ? revision : 0,
  'players': [],
  'seconds': 0,
  'startsAt': 0,
  'winner': -1,
  'serverTime': 10000,
};

const _round = <String, dynamic>{
  'revision': 2,
  'session': 1,
  'kind': 'DUCKS',
  'players': [
    {'participantId': 'p_khoa', 'name': 'Khoa'},
    {'participantId': 'p_demo', 'name': 'Ngọc'},
  ],
  'seconds': 8,
  'startsAt': 10600,
  'winner': 1,
  'serverTime': 10000,
};

class _Signal implements SignalGateway {
  final JsonMap joined = jsonDecode(
    File('docs/api/examples/responses/ws-join.json').readAsStringSync(),
  )['body'];
  final events = StreamController<SignalEvent>.broadcast(sync: true);
  final calls =
      <({String type, JsonMap body, String? room, String? expected})>[];
  JsonMap snapshot = _idle(0);
  Future<JsonMap> Function()? write;
  int refreshes = 0;

  @override
  ServerConnectionState get state => ServerConnectionState.connected;
  @override
  bool get connected => true;
  @override
  Stream<ServerConnectionState> get states => const Stream.empty();
  @override
  JsonMap? get capabilities => null;

  @override
  StreamSubscription<SignalEvent> onEvent(
    String type,
    void Function(SignalEvent) handler, {
    String? roomId,
  }) => events.stream
      .where((e) => e.type == type && (roomId == null || roomId == e.roomId))
      .listen(handler);

  void push(JsonMap body, {String room = 'r_demo'}) {
    events.add(SignalEvent.create('GAME_CHANGED', room, null, body));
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
    if (type == 'JOIN_ROOM' || type == 'RESUME_ROOM') return joined;
    if (type == 'GET_ROOM') {
      refreshes++;
      return {'room': joined['join']['room']};
    }
    if (type != 'INTERACTION_SYNC' && !type.startsWith('GAME_')) return {};
    calls.add((type: type, body: body, room: roomId, expected: expected));
    if (type == 'INTERACTION_SYNC') return {'game': snapshot};
    return write!();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Signal signal;
  late RoomSessionService room;
  late GameController game;

  Future<void> join({bool host = true, JsonMap? initial}) async {
    final session = SessionService(
      AppConfig(baseUrl: 'https://example.invalid'),
    );
    signal = _Signal();
    if (initial != null) signal.snapshot = initial;
    final join = signal.joined['join'] as JsonMap;
    final participants = join['room']['participants'] as List;
    participants.add({
      ...participants.first as JsonMap,
      'participantId': 'p_khoa',
      'displayName': 'Khoa',
      'role': 'MEMBER',
    });
    if (!host) join['selfParticipantId'] = 'p_khoa';
    room = RoomSessionService(session: session, signal: signal);
    await room.joinRoom(roomId: 'r_demo', joinCode: 'MMR-ABCDEFGHJKLMNPQR');
    game = GameController(room);
    addTearDown(() async {
      game.dispose();
      room.dispose();
      session.dispose();
      await signal.events.close();
    });
    await Future<void>.delayed(Duration.zero);
  }

  test(
    'Chủ phòng dùng revision riêng của game và giữ thứ tự người chơi',
    () async {
      await join();
      expect(signal.calls.single.body, {'includeBoard': false});
      expect(room.room!.revision, 12);
      final opening = Completer<JsonMap>();
      signal.write = () => opening.future;
      final first = game.open();
      expect(game.busy, isTrue);
      expect(game.state!.isOpen, isFalse);
      expect(await game.open(), isFalse);
      opening.complete(_idle(1, open: true));
      expect(await first, isTrue);
      signal.write = () async => _round;
      expect(
        await game.start(
          kind: GameKind.ducks,
          seconds: 8,
          players: game.players.reversed.toList(),
        ),
        isTrue,
      );
      expect(game.state!.players[game.state!.winner].name, 'Ngọc');
      expect(game.running, isTrue);
      expect(
        await game.start(
          kind: GameKind.wheel,
          seconds: 3,
          players: game.players,
        ),
        isFalse,
      );
      signal.write = () async => _idle(3);
      expect(await game.close(), isTrue);
      expect(game.state!.isOpen, isFalse);
      expect(game.running, isFalse);
      expect(signal.calls.map((c) => c.type), [
        'INTERACTION_SYNC',
        'GAME_OPEN',
        'GAME_START',
        'GAME_CLOSE',
      ]);
      expect(
        signal.calls.every(
          (c) => c.expected == 'INTERACTION_REPLY' && c.room == 'r_demo',
        ),
        isTrue,
      );
      expect(signal.calls[1].body, {'revision': 0});
      expect(signal.calls[2].body, {
        'revision': 1,
        'kind': 'DUCKS',
        'seconds': 8,
        'players': _round['players'],
      });
      expect(signal.calls.last.body, {'revision': 2});
    },
  );

  test('Vào muộn, thành viên chỉ xem và bỏ push cũ hoặc khác phòng', () async {
    await join(host: false, initial: {..._round, 'serverTime': 14600});
    expect(game.progress, closeTo(0.5, 0.1));
    expect(game.running, isTrue);
    expect(await game.close(), isFalse);
    signal.push(_idle(1));
    signal.push(_idle(5), room: 'r_other');
    expect(game.state!.revision, 2);
    signal.push(_idle(3));
    expect(game.running, isFalse);
    expect(await game.open(), isFalse);
    signal.push(_idle(4, open: true));
    expect(
      await game.start(kind: GameKind.ducks, seconds: 8, players: game.players),
      isFalse,
    );
    expect(signal.calls, hasLength(1));
  });

  test('Không gửi thời lượng, tên hoặc danh sách thành viên sai', () async {
    await join(initial: _idle(1, open: true));
    final members = game.players;
    Future<bool> start(List<GamePlayer> players, [int seconds = 1]) =>
        game.start(kind: GameKind.roulette, seconds: seconds, players: players);
    expect(await start(members, 0), isFalse);
    expect(await start(members, 61), isFalse);
    expect(await start([members.first]), isFalse);
    expect(await start([members.first, members.first]), isFalse);
    expect(
      await start([
        members.first,
        const GamePlayer(participantId: 'p_out', name: 'A'),
      ]),
      isFalse,
    );
    for (final name in [' ', 'a\nb', 'a' * 101]) {
      expect(
        await start([
          members.first,
          GamePlayer(participantId: 'p_khoa', name: name),
        ]),
        isFalse,
      );
    }
    expect(signal.calls, hasLength(1));
    signal.write = () async => throw const ApiException('GAME_PLAYERS');
    expect(await start(members, 60), isFalse);
    expect(signal.refreshes, 1);
    expect(game.error, contains('chọn lại'));
    expect(signal.calls, hasLength(2));
  });

  test('Lỗi GAME_CHANGED đồng bộ lại và không lặp lệnh ghi', () async {
    await join();
    signal.write = () async => throw const ApiException('GAME_CHANGED');
    signal.snapshot = _round;
    expect(await game.open(), isFalse);
    expect(game.state!.revision, 2);
    expect(game.error, isNotNull);
    expect(signal.calls.map((c) => c.type), [
      'INTERACTION_SYNC',
      'GAME_OPEN',
      'INTERACTION_SYNC',
    ]);
  });

  test(
    'Resume cùng phòng làm mất hiệu lực phản hồi cũ và đồng bộ lại',
    () async {
      await join();
      final lateReply = Completer<JsonMap>();
      signal.write = () => lateReply.future;
      final first = game.open();
      signal.snapshot = _round;
      await room.resumeRoom();
      await Future<void>.delayed(Duration.zero);
      expect(signal.calls.last.type, 'INTERACTION_SYNC');
      lateReply.complete(_idle(9));
      expect(await first, isFalse);
      expect(game.state!.revision, 2);
      room.clear();
      signal.push(_round);
      expect(game.state, isNull);
      expect(game.running, isFalse);
    },
  );

  test('Tiến độ theo đồng hồ server và từ chối winner ngoài danh sách', () {
    final state = GameState.fromJson(_round);
    expect(state.progressAt(10000), 0);
    expect(state.remainingAt(10000), 8600);
    expect(state.progressAt(14600), 0.5);
    expect(state.progressAt(20000), 1);
    expect(state.remainingAt(20000), 0);
    expect(
      () => GameState.fromJson({..._round, 'winner': 2}),
      throwsFormatException,
    );
  });
}

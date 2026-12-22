import 'dart:async';

import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:get/get.dart' hide Response, FormData, MultipartFile;

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:election/api_client.dart';
import 'package:election/realtime/sse.dart';
import 'package:election/controllers/realtime_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/mock_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('SSE parses fragmented UTF-8 Arabic, CRLF, multiline JSON, comments, IDs and multiple events', () async {
    final messages = <SseMessage>[];
    final parser = SseParser(messages.add);
    final bytes = utf8.encode(
      ': heartbeat\r\nid: 123\r\nevent: nomination.updated\r\ndata: {"name":\r\ndata: "انتخاب"}\r\n\r\ndata: {}\n\n',
    );
    await for (final chunk in Stream.fromIterable(
      bytes.map((byte) => [byte]),
    ).transform(utf8.decoder)) {
      parser.add(chunk);
    }
    expect(messages.length, 2);
    expect(messages.first.event, 'nomination.updated');
    expect(messages.first.id, '123');
    expect(jsonDecode(messages.first.data)['name'], 'انتخاب');
    expect(messages.last.event, 'message');
    expect(messages.last.id, '123');
    expect(() => parser.add('x' * 65537), throwsFormatException);
  });

  test('transport streams with bearer and App Check headers on the configured origin', () async {
    final client = createApiClient(
      baseUrl: 'http://127.0.0.1:4000',
      appToken: 'unused',
      tokenProvider: (_) async => 'offline-token',
      isAuthenticated: () => true,
      appCheckTokenProvider: (_) async => 'offline-app-check',
    );
    client.httpClientAdapter = MockApiAdapter((request) {
      expect(request.uri.origin, 'http://127.0.0.1:4000');
      expect(request.uri.query, isEmpty);
      expect(request.headers['Authorization'], 'Bearer offline-token');
      expect(request.headers['X-Firebase-AppCheck'], 'offline-app-check');
      expect(request.headers['Accept'], 'text/event-stream');
      return ResponseBody(
        Stream<Uint8List>.fromIterable([
          Uint8List.fromList(
            utf8.encode('event: realtime.ready\ndata: {}\n\n'),
          ),
        ]),
        200,
        headers: {
          'content-type': ['text/event-stream'],
        },
      );
    });
    final response = await client.get<ResponseBody>(
      '/api/appapi/realtime/',
      options: Options(responseType: ResponseType.stream),
    );
    final frames = <SseMessage>[];
    final parser = SseParser(frames.add);
    await for (final chunk in response.data!.stream.cast<List<int>>().transform(
      utf8.decoder,
    )) {
      parser.add(chunk);
    }
    expect(frames.single.event, 'realtime.ready');
    client.close(force: true);
  });

  test('stream accepts disabled backend and rejects unexpected JSON without weakening REST validation', () async {
    final client = createApiClient(
      baseUrl: 'http://127.0.0.1:4000',
      appToken: 'unused',
      tokenProvider: (_) async => 'offline-token',
      isAuthenticated: () => true,
    );
    final adapter = MockApiAdapter((_) => ResponseBody.fromString('', 204));
    client.httpClientAdapter = adapter;
    expect(
      (await client.get(
        '/api/appapi/realtime/',
        options: Options(responseType: ResponseType.stream),
      )).statusCode,
      204,
    );
    adapter.respond = (_) => ok({});
    await expectLater(
      client.get(
        '/api/appapi/realtime/',
        options: Options(responseType: ResponseType.stream),
      ),
      throwsA(isA<DioException>()),
    );
    adapter.respond = (_) => jsonResponse({'wrong': 'contract'});
    await expectLater(
      client.get('/api/appapi/user/'),
      throwsA(isA<DioException>()),
    );
    client.close(force: true);
  });

  test('private completion refreshes profiles without fetching results or editing ballot selections', () {
    expect(realtimeResources['voting.completed'], {'user', 'profiles'});
    expect(realtimeResources['nomination.updated'], contains('voters'));
    expect(
      realtimeResources['delegation.updated'],
      containsAll(['profiles', 'voters']),
    );
    expect(
      realtimeResources['election.reset'],
      containsAll(['settings', 'profiles', 'voters', 'polls']),
    );
    expect(
      realtimeResources.keys,
      isNot(contains('staff.notification.created')),
    );
  });
  test('event voter refresh cancels an older snapshot without overwriting the fresh response', () async {
    Get.testMode = true;
    Get.put<AuthenController>(MockAuth());
    final original = Api.dioClient.httpClientAdapter;
    final delayed = Completer<ResponseBody>();
    var requests = 0;
    final adapter = MockApiAdapter(
      (_) => ++requests == 1 ? delayed.future : ok([]),
    );
    Api.dioClient.httpClientAdapter = adapter;
    final controller = Get.put(VoterController());
    try {
      final obsolete = controller.getVoters();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(await controller.getVoters(force: true), true);
      expect(requests, 2);
      delayed.complete(
        ok([
          {'_id': 'stale', 'fullName': 'Old snapshot'},
        ]),
      );
      await obsolete;
      expect(controller.voters!.data, isEmpty);
    } finally {
      if (!delayed.isCompleted) delayed.complete(ok([]));
      SessionEpoch.bump();
      Get.reset();
      Api.dioClient.httpClientAdapter = original;
    }
  });

  test('event settings refresh waits for an older read and then loads a newer snapshot', () async {
    Get.testMode = true;
    Get.put<AuthenController>(MockAuth());
    final original = Api.dioClient.httpClientAdapter;
    final delayed = Completer<ResponseBody>();
    var requests = 0;
    Api.dioClient.httpClientAdapter = MockApiAdapter(
      (_) => ++requests == 1
          ? delayed.future
          : ok({'_id': 'e', 'loginStartDate': 2, 'stages': []}),
    );
    final controller = Get.put(ElectionSettingController());
    try {
      final obsolete = controller.getElectionSettings();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final fresh = controller.refreshForRealtime();
      expect(requests, 1);
      delayed.complete(ok({'_id': 'e', 'loginStartDate': 1, 'stages': []}));
      await obsolete;
      expect(await fresh, true);
      expect(requests, 2);
      expect(controller.electionSettings!.loginStartDate, 2);
    } finally {
      if (!delayed.isCompleted) {
        delayed.complete(ok({'_id': 'e', 'stages': []}));
      }
      SessionEpoch.bump();
      Get.reset();
      Api.dioClient.httpClientAdapter = original;
    }
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:election/controllers/auth_rep.dart';

class MockAuth extends AuthenController {
  @override
  void onReady() {}
  @override
  bool get isLoggedIn => true;
  @override
  Future<String> refreshTokenIfNeeded({bool forceRefresh = false}) async =>
      'test-id-token';
}

class MockApiAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  FutureOr<ResponseBody> Function(RequestOptions) respond;
  MockApiAdapter(this.respond);
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return await respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(Object? data, {int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
ResponseBody ok(Object? data) => jsonResponse({'ok': true, 'data': data});
ResponseBody denied(int status, String code, String message) => jsonResponse({
  'ok': false,
  'data': null,
  'error': {'code': code, 'message': message},
}, status: status);

// ignore_for_file: avoid_print

import 'dart:convert';

import 'package:election/api_error.dart';
import 'package:election/api_client.dart';
import 'package:election/app_check.dart';
import 'package:election/session.dart';
export 'package:election/session.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/utils/constants/text_strings.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

class Paths {
  const Paths._();

  // The backend uses `trailingSlash: true`; paths without it get a 308.

  static const appsetting = "/api/appapi/appsetting/";
  static const electionSettings = "/api/appapi/electionsettings/";
  static const checkuser = "/api/appapi/checkuser/";
  static const user = '/api/appapi/user/';
  static const notifications = '/api/appapi/notifications/';
  static const advertises = '/api/appapi/advertises/';
  static const appeal = '/api/appapi/appeal/';
  static const storage = '/api/appapi/storage/';
  static const voters = '/api/appapi/voters/';
  static const voting = '/api/appapi/voting/';
  static const polls = '/api/appapi/polls/';
  static const pollresponse = '/api/appapi/pollresponse/';
  static const device = '/api/appapi/device/';
  static const realtime = '/api/appapi/realtime/';
  static const delegations = '/api/appapi/delegations/';
}

class ApiException implements Exception {
  final String message;
  final int? status;
  final dynamic code;
  final dynamic details;
  final Map<String, String> fields;
  final String? requestId;

  /// True when the server may have applied the request although no definitive
  /// answer was received (timeout, dropped connection, 5xx).
  final bool indeterminate;

  /// Server-provided wait before retrying (HTTP 429 `Retry-After`).
  final Duration? retryAfter;

  ApiException(
    this.message, {
    this.status,
    this.code,
    this.details,
    this.fields = const {},
    this.requestId,
    this.indeterminate = false,
    this.retryAfter,
  });

  ApiErrorKind get kind => apiErrorKind(
    messageKey: message,
    code: code is String ? code as String : null,
    status: status,
  );

  /// Localized text for this error, including the server's retry hint.
  String get localizedMessage {
    final wait = retryAfter;
    if (kind == ApiErrorKind.rateLimited &&
        wait != null &&
        wait.inSeconds > 0) {
      return 'rate_limit_retry_after'.trParams({
        'seconds': wait.inSeconds.toString(),
      });
    }
    final key = message.trim().isEmpty ? 'unknown_error_occurred' : message;
    return key.tr;
  }

  @override
  String toString() => message;
}

class Api {
  static void Function()? onAttendanceRequired;

  /// Called with the election's access mode when a protected request is
  /// rejected with `VOTER_PLATFORM_NOT_ALLOWED`.
  static void Function(String? mode)? onPlatformRestricted;

  /// Called with `LOGIN_PERIOD_INACTIVE` or `LOGIN_PERIOD_ENDED` when the
  /// server refuses the voter because of the election's login window.
  static void Function(String code)? onLoginWindowClosed;

  static ApiException toApiException(dynamic e) {
    if (e is ApiException) return e;
    if (e is dio.DioException) {
      final parsed = parseDioException(e);
      final requestEpoch = e.requestOptions.extra[_requestEpoch];
      if ((requestEpoch == null || requestEpoch == SessionEpoch.value) &&
          (parsed.code == 'ATTENDANCE_REQUIRED' ||
              parsed.messageKey == 'attend_required')) {
        onAttendanceRequired?.call();
      }
      if ((requestEpoch == null || requestEpoch == SessionEpoch.value) &&
          parsed.code == 'VOTER_PLATFORM_NOT_ALLOWED') {
        onPlatformRestricted?.call(parsed.fields['voterAccessMode']);
      }
      if ((requestEpoch == null || requestEpoch == SessionEpoch.value) &&
          loginWindowCodes.contains(parsed.code)) {
        onLoginWindowClosed?.call(parsed.code!);
      }
      return ApiException(
        parsed.messageKey,
        status: parsed.status,
        code: parsed.code,
        details: parsed.fields,
        fields: parsed.fields,
        requestId: parsed.requestId,
        retryAfter: parsed.retryAfter,
        indeterminate:
            parsed.isIndeterminate ||
            (parsed.messageKey == 'INVALID_RESPONSE' &&
                !isSafeToRetry(e.requestOptions.method, e.requestOptions.path)),
      );
    }
    return ApiException('unknown_error_occurred', indeterminate: true);
  }

  /// A rejected realtime stream carries its error as an unread byte stream, so
  /// the machine code is read here (bounded). True for a platform or login
  /// window denial, which the caller must not treat as an authentication
  /// failure.
  static Future<bool> isPlatformDenied(dio.DioException error) async {
    try {
      final data = error.response?.data;
      Object? body = data;
      if (data is dio.ResponseBody) {
        final bytes = <int>[];
        await for (final chunk in data.stream) {
          if (bytes.length < 4096) bytes.addAll(chunk);
        }
        body = jsonDecode(utf8.decode(bytes.take(4096).toList()));
      }
      final err = body is Map ? body['error'] : null;
      final code = err is Map ? err['code'] : null;
      if (loginWindowCodes.contains(code)) {
        onLoginWindowClosed?.call(code as String);
        return true;
      }
      if (code != 'VOTER_PLATFORM_NOT_ALLOWED') return false;
      final fields = err is Map ? err['fields'] : null;
      onPlatformRestricted?.call(
        fields is Map ? fields['voterAccessMode']?.toString() : null,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static const _requestEpoch = 'sessionEpoch';

  static final dio.Dio dioClient = createApiClient(
    baseUrl: BaseUrl.url,
    appToken: BaseUrl.appToken,
    tokenProvider: (force) =>
        AuthenController.instance.refreshTokenIfNeeded(forceRefresh: force),
    isAuthenticated: () => AuthenController.instance.isLoggedIn,
    appCheckTokenProvider: (force) =>
        AppCheckTokens.instance.token(forceRefresh: force),
  );

  /// Removes a device registration for a session that has already ended. It
  /// uses its own client, holding that session's ID token only, so it is never
  /// sent or replayed with another account's credentials.
  static Future<void> deleteDeviceAs(
    String idToken, {
    required String token,
    required String type,
  }) async {
    final client = createApiClient(
      baseUrl: BaseUrl.url,
      appToken: BaseUrl.appToken,
      tokenProvider: (_) async => idToken,
      isAuthenticated: () => false,
      appCheckTokenProvider: (force) =>
          AppCheckTokens.instance.token(forceRefresh: force),
    )..httpClientAdapter = dioClient.httpClientAdapter;
    await client.delete(Paths.device, data: {'token': token, 'type': type});
  }

  static Future<dio.Response<dio.ResponseBody>> openRealtime(
    dio.CancelToken cancel,
  ) => dioClient.get<dio.ResponseBody>(
    Paths.realtime,
    cancelToken: cancel,
    options: dio.Options(
      responseType: dio.ResponseType.stream,
      receiveTimeout: const Duration(seconds: 65),
    ),
  );

  static void showApiError(dynamic e) {
    final ex = toApiException(e);
    if (ex.message == 'REQUEST_CANCELLED') return;
    // The restriction screen already explains it: no toast per background request.
    if (ex.kind == ApiErrorKind.platformRestricted) return;
    // The session is ending and the welcome screen says why.
    if (onLoginWindowClosed != null && loginWindowCodes.contains(ex.code)) {
      return;
    }
    final key = ex.message.trim().isEmpty
        ? 'unknown_error_occurred'
        : ex.message;
    final text = ex.localizedMessage;
    final shown = ex.requestId != null && (ex.status ?? 0) >= 500
        ? '$text (${ex.requestId})'
        : text;
    buildSnackError(desc: shown);
    if (kDebugMode) {
      debugPrint(
        'showApiError: status=${ex.status}, code=${ex.code}, key=$key',
      );
    }
  }

  static Future<dio.Response> getApi({
    required String path,
    Map<String, dynamic>? query,
    dio.CancelToken? cancelToken,
  }) async {
    try {
      return await dioClient.get(
        path,
        queryParameters: query ?? {},
        cancelToken: cancelToken,
      );
    } on dio.DioException catch (e) {
      if (kDebugMode) {
        debugPrint(
          'API failure ${e.requestOptions.method} ${e.requestOptions.uri.origin}${e.requestOptions.uri.path} type=${e.type} status=${e.response?.statusCode}',
        );
      }
      throw toApiException(e);
    } catch (e) {
      throw toApiException(e);
    }
  }

  /// List screens expose the complete authorized list. A failed page never
  /// turns a partial list into an apparently complete ballot or voter list.
  static Future<dio.Response> getList({
    required String path,
    Map<String, dynamic>? query,
    dio.CancelToken? cancelToken,
  }) async {
    final rows = <dynamic>[];
    final epoch = SessionEpoch.value;
    dio.Response? first;
    var page = 1;
    while (true) {
      if (epoch != SessionEpoch.value) throw ApiException('REQUEST_CANCELLED');
      final response = await getApi(
        path: path,
        query: {...?query, 'page': page, 'limit': 100},
        cancelToken: cancelToken,
      );
      final body = response.data;
      if (body is! Map || body['data'] is! List) {
        throw ApiException('INVALID_RESPONSE');
      }
      first ??= response;
      rows.addAll(body['data'] as List);
      final meta = body['meta'];
      final pages = meta is Map ? meta['pages'] : null;
      if (pages == null || (pages is num && page >= pages)) break;
      if (pages is! num || pages > 1000 || (body['data'] as List).isEmpty) {
        throw ApiException('INVALID_RESPONSE');
      }
      page++;
    }
    first.data = {
      ...Map<String, dynamic>.from(first.data as Map),
      'data': rows,
    };
    return first;
  }

  static Future<dio.Response> postApi({
    required String path,
    Map<String, dynamic>? data,
  }) async {
    try {
      return await dioClient.post(path, data: data);
    } catch (e) {
      throw toApiException(e);
    }
  }

  static Future<dio.Response> patchApi({
    required String path,
    required Map<String, dynamic> data,
  }) async {
    try {
      return await dioClient.patch(path, data: data);
    } catch (e) {
      throw toApiException(e);
    }
  }

  /// Idempotent replace. Not replayed automatically after a 401 (see
  /// `isSafeToRetry`); callers decide whether a retry is safe.
  static Future<dio.Response> putApi({
    required String path,
    required Map<String, dynamic> data,
  }) async {
    try {
      return await dioClient.put(path, data: data);
    } catch (e) {
      throw toApiException(e);
    }
  }

  /// [data] travels in the JSON body: identifiers never go into the URL,
  /// where proxies and access logs would record them.
  static Future<dio.Response> deleteApi({
    required String path,
    Map<String, dynamic>? query,
    Map<String, dynamic>? data,
  }) async {
    try {
      return await dioClient.delete(path, queryParameters: query, data: data);
    } catch (e) {
      throw toApiException(e);
    }
  }

  static Future<String?> uploadFile({
    required String path,
    required dio.FormData formData,
  }) async {
    try {
      // Dio sets `multipart/form-data; boundary=...` itself for FormData.
      final res = await dioClient.post(path, data: formData);
      final data = res.data;
      if (data is! Map) throw ApiException('INVALID_RESPONSE');
      final url = data['fileUrl'];
      if (url is! String || url.trim().isEmpty) {
        throw ApiException('INVALID_RESPONSE');
      }
      return url;
    } catch (e) {
      throw toApiException(e);
    }
  }
}

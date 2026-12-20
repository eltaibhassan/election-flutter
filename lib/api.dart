// ignore_for_file: avoid_print

import 'package:election/api_error.dart';
import 'package:election/api_client.dart';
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

  ApiException(
    this.message, {
    this.status,
    this.code,
    this.details,
    this.fields = const {},
    this.requestId,
    this.indeterminate = false,
  });

  @override
  String toString() => message;
}

class Api {
  static void Function()? onAttendanceRequired;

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
      return ApiException(
        parsed.messageKey,
        status: parsed.status,
        code: parsed.code,
        details: parsed.fields,
        fields: parsed.fields,
        requestId: parsed.requestId,
        indeterminate:
            parsed.isIndeterminate ||
            (parsed.messageKey == 'INVALID_RESPONSE' &&
                !isSafeToRetry(e.requestOptions.method, e.requestOptions.path)),
      );
    }
    return ApiException('unknown_error_occurred', indeterminate: true);
  }

  static const _requestEpoch = 'sessionEpoch';

  static final dio.Dio dioClient = createApiClient(
    baseUrl: BaseUrl.url,
    appToken: BaseUrl.appToken,
    tokenProvider: (force) =>
        AuthenController.instance.refreshTokenIfNeeded(forceRefresh: force),
    isAuthenticated: () => AuthenController.instance.isLoggedIn,
  );

  static void showApiError(dynamic e) {
    final ex = toApiException(e);
    if (ex.message == 'REQUEST_CANCELLED') return;
    final key = ex.message.trim().isEmpty
        ? 'unknown_error_occurred'
        : ex.message;
    final text = key.tr;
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

  static Future<dio.Response> deleteApi({
    required String path,
    Map<String, dynamic>? query,
  }) async {
    try {
      return await dioClient.delete(path, queryParameters: query);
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

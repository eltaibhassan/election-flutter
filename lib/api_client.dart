import 'package:dio/dio.dart';
import 'package:election/api_error.dart';
import 'package:election/app_check.dart';
import 'package:election/session.dart';
import 'package:flutter/foundation.dart';

/// Each client keeps one origin; credentials (ID token, App Check token)
/// never follow redirects or an absolute URL to a different origin.
/// Dependencies allow offline contract tests.
///
/// [appCheckTokenProvider] must not throw; a null or empty token sends the
/// request without the App Check header (backend `off`/`monitor` modes).
Dio createApiClient({
  required String baseUrl,
  required String appToken,
  required Future<String> Function(bool forceRefresh) tokenProvider,
  required bool Function() isAuthenticated,
  Future<String?> Function(bool forceRefresh)? appCheckTokenProvider,
}) {
  const epochKey = 'sessionEpoch';
  const refreshedKey = 'retriedAfterTokenRefresh';
  const appCheckRefreshedKey = 'retriedAfterAppCheckRefresh';
  const appCheckForcedKey = 'forceAppCheckRefresh';
  final origin = Uri.parse(baseUrl).origin;
  final client = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(seconds: 60),
      responseType: ResponseType.json,
      followRedirects: false,
      validateStatus: (s) => s != null && s >= 200 && s < 300,
    ),
  );
  bool stale(RequestOptions options) =>
      options.extra[epochKey] != SessionEpoch.value;
  DioException cancelled(RequestOptions options) =>
      DioException(requestOptions: options, type: DioExceptionType.cancel);
  client.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        options.extra.putIfAbsent(epochKey, () => SessionEpoch.value);
        if (stale(options)) return handler.reject(cancelled(options));
        if (options.uri.origin != origin) {
          return handler.reject(
            DioException(
              requestOptions: options,
              error: const FormatException('Invalid API origin'),
            ),
          );
        }
        try {
          final token = await tokenProvider(
            options.extra[refreshedKey] == true,
          );
          if (stale(options)) return handler.reject(cancelled(options));
          options.headers['Accept'] =
              options.responseType == ResponseType.stream
              ? 'text/event-stream'
              : 'application/json';
          if (options.data is! FormData) {
            options.contentType = Headers.jsonContentType;
          }
          if (token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          } else if (!isAuthenticated() &&
              options.uri.path == '/api/appapi/appsetting/') {
            options.headers['Authorization'] = 'Bearer $appToken';
          } else {
            options.headers.remove('Authorization');
          }
          options.headers.remove(appCheckHeader);
          if (appCheckTokenProvider != null) {
            String? appCheck;
            try {
              appCheck = await appCheckTokenProvider(
                options.extra[appCheckForcedKey] == true,
              );
            } catch (_) {
              appCheck = null; // never blocks the request
            }
            if (stale(options)) return handler.reject(cancelled(options));
            if (appCheck != null && appCheck.isNotEmpty) {
              options.headers[appCheckHeader] = appCheck;
            }
          }
          if (kDebugMode) {
            debugPrint(
              'API ${options.method} ${options.uri.origin}${options.uri.path}',
            );
          }
          handler.next(options);
        } catch (error) {
          handler.reject(DioException(requestOptions: options, error: error));
        }
      },
      onResponse: (response, handler) {
        if (stale(response.requestOptions)) {
          return handler.reject(cancelled(response.requestOptions));
        }
        if (response.requestOptions.responseType == ResponseType.stream) {
          if (response.statusCode == 204 ||
              (response.data is ResponseBody &&
                  (response.headers.value('content-type') ?? '').contains(
                    'text/event-stream',
                  ))) {
            return handler.next(response);
          }
          return handler.reject(
            DioException(
              requestOptions: response.requestOptions,
              response: response,
              error: const FormatException('Invalid SSE response'),
            ),
          );
        }
        final data = response.data;
        if (data is! Map ||
            data['ok'] is! bool ||
            (data['ok'] == true &&
                !data.containsKey('data') &&
                !(data['fileUrl'] is String &&
                    (data['fileUrl'] as String).isNotEmpty))) {
          return handler.reject(
            DioException(
              requestOptions: response.requestOptions,
              response: response,
              error: const FormatException('Invalid API response'),
            ),
          );
        }
        if (data['ok'] == false) {
          return handler.reject(
            DioException(
              requestOptions: response.requestOptions,
              response: response,
              type: DioExceptionType.badResponse,
            ),
          );
        }
        handler.next(response);
      },
      onError: (error, handler) async {
        final req = error.requestOptions;
        if (stale(req)) return handler.next(cancelled(req));
        final body = error.response?.data;
        final code = body is Map && body['error'] is Map
            ? (body['error'] as Map)['code']
            : null;
        final appCheckRejected =
            code == 'APP_CHECK_REQUIRED' || code == 'APP_CHECK_INVALID';
        if (appCheckRejected) {
          // Retry a safe read once; only INVALID justifies forced attestation.
          // Missing-token acquisition keeps its cooldown and the backend decides
          // acceptance. An ID-token refresh cannot fix an attestation failure.
          if (appCheckTokenProvider != null &&
              req.extra[appCheckRefreshedKey] != true &&
              isSafeToRetry(req.method, req.uri.toString())) {
            req.extra[appCheckRefreshedKey] = true;
            req.extra[appCheckForcedKey] = code == 'APP_CHECK_INVALID';
            try {
              return handler.resolve(await client.fetch(req));
            } on DioException catch (retryError) {
              return handler.next(retryError);
            }
          }
          return handler.next(error);
        }
        // Writes have no idempotency contract. Never replay them automatically.
        if (error.response?.statusCode == 401 &&
            req.extra[refreshedKey] != true &&
            isAuthenticated() &&
            isSafeToRetry(req.method, req.uri.toString())) {
          req.extra[refreshedKey] = true;
          try {
            return handler.resolve(await client.fetch(req));
          } on DioException catch (retryError) {
            return handler.next(retryError);
          }
        }
        handler.next(error);
      },
    ),
  );
  return client;
}

import 'package:dio/dio.dart';
import 'package:election/api_error.dart';
import 'package:election/session.dart';
import 'package:flutter/foundation.dart';

/// Each client keeps one origin; credentials never follow redirects or an
/// absolute URL to a different origin. Dependencies allow offline contract tests.
Dio createApiClient({
  required String baseUrl,
  required String appToken,
  required Future<String> Function(bool forceRefresh) tokenProvider,
  required bool Function() isAuthenticated,
}) {
  const epochKey = 'sessionEpoch';
  const refreshedKey = 'retriedAfterTokenRefresh';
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
          options.headers['Accept'] = 'application/json';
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
        // Writes have no idempotency contract. Never replay them automatically.
        if (error.response?.statusCode == 401 &&
            req.extra[refreshedKey] != true &&
            isAuthenticated() &&
            isSafeToRetry(req.method, req.path)) {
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

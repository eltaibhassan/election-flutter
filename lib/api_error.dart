import 'package:dio/dio.dart';

class ParsedApiError {
  final String messageKey;
  final int? status;
  final String? code;
  final Map<String, String> fields;
  final String? requestId;

  const ParsedApiError({
    required this.messageKey,
    this.status,
    this.code,
    this.fields = const {},
    this.requestId,
  });

  /// The request may have reached the server and been applied even though no
  /// definitive answer came back (timeouts, dropped connections, 5xx).
  /// Callers of non-idempotent operations (voting) must re-check the
  /// authoritative state before letting the user try again.
  bool get isIndeterminate =>
      {
        'NETWORK_ERROR',
        'CONNECTION_TIMEOUT',
        'REQUEST_TIMEOUT',
      }.contains(messageKey) ||
      messageKey == 'unknown_error_occurred' ||
      (status != null && status! >= 500);
}

/// Generic HTTP-level codes. A more specific business key (message or code)
/// always wins over these.
const genericErrorKeys = <String>{
  'INTERNAL_ERROR',
  'SERVICE_UNAVAILABLE',
  'BAD_GATEWAY',
  'GATEWAY_TIMEOUT',
  'UNAUTHORIZED',
  'FORBIDDEN',
  'NOT_FOUND',
  'METHOD_NOT_ALLOWED',
  'CONFLICT',
  'BAD_REQUEST',
  'VALIDATION_ERROR',
  'RATE_LIMIT',
  'CONNECTION_TIMEOUT',
  'REQUEST_TIMEOUT',
  'TLS_ERROR',
  'PUSH_TOKEN_UNAVAILABLE',
  'NETWORK_ERROR',
  'REQUEST_CANCELLED',
  'PAYLOAD_TOO_LARGE',
  'UNSUPPORTED_MEDIA_TYPE',
  'INVALID_RESPONSE',
  'unknown_error_occurred',
};

/// Business keys the backend sends as `error.code` or `error.message`
/// (see election-backend `_core/voting-rules.ts`, `appapi/voters`).
const businessErrorKeys = <String>{
  'login_period_not_active',
  'you_have_already_voted',
  'voting_not_started',
  'voting_closed',
  'voting_disabled',
  'voting_stage_not_active',
  'voter_not_eligible',
  'invalid_ballot',
  'invalid_candidates',
  'election_settings_invalid',
  'already_nominated',
  'already_seconded',
  'number_is_not_registered',
  'ALREADY_VOTED',
  'VOTING_NOT_STARTED',
  'VOTING_CLOSED',
  'VOTING_DISABLED',
  'VOTING_STAGE_NOT_ACTIVE',
  'VOTER_NOT_ELIGIBLE',
  'INVALID_BALLOT',
  'INVALID_CANDIDATES',
  'ELECTION_SETTINGS_INVALID',
  'LOGIN_PERIOD_INACTIVE',
};

/// Plain-English messages the backend currently returns inside a generic
/// FORBIDDEN/NOT_FOUND/... envelope, mapped to translation keys.
const _englishMessageKeys = <String, String>{
  'participation limit reached': 'participation_limit_reached',
  'cv required': 'cv_required',
  'results not published': 'results_not_published',
  'login period is not active': 'login_period_not_active',
  'stage not found': 'no_stage_found',
  'stage is not active': 'no_stage_found',
  'election not found': 'no_stage_found',
  'poll unavailable': 'poll_unavailable',
  'invalid poll answer': 'invalid_poll_answer',
  'invalid answer': 'invalid_poll_answer',
  'user not found': 'number_is_not_registered',
  'election scope required': 'number_is_not_registered',
  'account disabled': 'FORBIDDEN',
  'file is required': 'file_is_required',
  'upload failed': 'upload_failed',
  'audit unavailable': 'SERVICE_UNAVAILABLE',
};

const knownErrorKeys = <String>{...genericErrorKeys, ...businessErrorKeys};

String? _text(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  if (text.isEmpty) return null;
  return text;
}

String? _statusKey(int? status) {
  switch (status) {
    case 400:
      return 'BAD_REQUEST';
    case 401:
      return 'UNAUTHORIZED';
    case 403:
      return 'FORBIDDEN';
    case 404:
      return 'NOT_FOUND';
    case 405:
      return 'METHOD_NOT_ALLOWED';
    case 409:
      return 'CONFLICT';
    case 413:
      return 'PAYLOAD_TOO_LARGE';
    case 415:
      return 'UNSUPPORTED_MEDIA_TYPE';
    case 422:
      return 'VALIDATION_ERROR';
    case 429:
      return 'RATE_LIMIT';
    case 502:
    case 504:
    case 503:
      return 'SERVICE_UNAVAILABLE';
  }
  if (status != null && status >= 500) return 'INTERNAL_ERROR';
  if (status != null && status >= 400) return 'BAD_REQUEST';
  return null;
}

/// Resolves the translation key to show. Never returns raw server text, so
/// users only ever see localized messages and no internal details leak.
String messageKeyFor({String? code, String? message, int? status}) {
  if (code == 'ATTENDANCE_REQUIRED' || message == 'attend_required') {
    return 'attend_required';
  }
  if (code != null && businessErrorKeys.contains(code)) return code;
  if (message != null) {
    if (businessErrorKeys.contains(message)) return message;
    final mapped = _englishMessageKeys[message.toLowerCase()];
    if (mapped != null) return mapped;
    if (genericErrorKeys.contains(message)) return message;
  }
  if (code != null && genericErrorKeys.contains(code)) {
    if (code == 'BAD_GATEWAY' || code == 'GATEWAY_TIMEOUT') {
      return 'SERVICE_UNAVAILABLE';
    }
    return code;
  }
  return _statusKey(status) ?? 'unknown_error_occurred';
}

ParsedApiError parseResponseBody(dynamic data, {int? status}) {
  String? message;
  String? code;
  String? requestId;
  final fields = <String, String>{};

  if (data is Map) {
    final err = data['error'];
    if (err is Map) {
      message = _text(err['message']);
      code = _text(err['code']);
      final rawFields = err['fields'];
      if (rawFields is Map) {
        rawFields.forEach((key, value) {
          final text = _text(value);
          if (text != null &&
              !key.toString().toLowerCase().contains('password')) {
            fields[key.toString()] = text;
          }
        });
      }
    } else if (err is String) {
      message = _text(err);
    }
    message ??= _text(data['message']);
    final meta = data['meta'];
    if (meta is Map) requestId = _text(meta['requestId']);
  } else if (data is String) {
    final text = _text(data);
    // HTML error pages from proxies are not meaningful to the user.
    if (text != null && !text.startsWith('<')) message = text;
  }

  return ParsedApiError(
    messageKey: messageKeyFor(code: code, message: message, status: status),
    status: status,
    code: code,
    fields: fields,
    requestId: requestId,
  );
}

ParsedApiError parseDioException(DioException error) {
  if (error.error is FormatException) {
    return ParsedApiError(
      messageKey: 'INVALID_RESPONSE',
      status: error.response?.statusCode,
    );
  }
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
      return const ParsedApiError(messageKey: 'CONNECTION_TIMEOUT');
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return const ParsedApiError(messageKey: 'REQUEST_TIMEOUT');
    case DioExceptionType.connectionError:
      return ParsedApiError(
        messageKey: 'NETWORK_ERROR',
        status: error.response?.statusCode,
      );
    case DioExceptionType.cancel:
      return const ParsedApiError(messageKey: 'REQUEST_CANCELLED');
    case DioExceptionType.badResponse:
    case DioExceptionType.badCertificate:
    case DioExceptionType.unknown:
      if (error.response?.data != null) {
        return parseResponseBody(
          error.response?.data,
          status: error.response?.statusCode,
        );
      }
      if (error.type == DioExceptionType.badCertificate) {
        return const ParsedApiError(messageKey: 'TLS_ERROR');
      }
      final status = error.response?.statusCode;
      return ParsedApiError(
        messageKey: _statusKey(status) ?? 'unknown_error_occurred',
        status: status,
      );
  }
}

bool isSafeToRetry(String method, String path) {
  final verb = method.toUpperCase();
  if (path.contains('/voting') && verb != 'GET') return false;
  return verb == 'GET' || verb == 'HEAD';
}

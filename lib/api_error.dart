import 'dart:io' show HttpDate;

import 'package:dio/dio.dart';

/// What kind of failure a request hit. Screens use it to choose between
/// "sign in again", "attend first", "not allowed now", "retry later" and
/// "check your connection" instead of one generic server error.
enum ApiErrorKind {
  authentication,
  appCheck,
  attendance,

  /// The election does not allow this platform for voters. Not an
  /// authentication, attendance or permission failure: never refresh the
  /// ID token or sign out because of it.
  platformRestricted,
  business,
  validation,
  rateLimited,
  network,
  server,
  invalidResponse,
  cancelled,
  unknown,
}

class ParsedApiError {
  final String messageKey;
  final int? status;
  final String? code;
  final Map<String, String> fields;
  final String? requestId;

  /// Server-provided `Retry-After` (429/503), when present and sane.
  final Duration? retryAfter;

  const ParsedApiError({
    required this.messageKey,
    this.status,
    this.code,
    this.fields = const {},
    this.requestId,
    this.retryAfter,
  });

  ApiErrorKind get kind =>
      apiErrorKind(messageKey: messageKey, code: code, status: status);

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
  'LOGIN_PERIOD_ENDED',
};

/// Codes meaning the election's login window has not opened or is over: the
/// voter's session must end.
const loginWindowCodes = <String>{
  'LOGIN_PERIOD_INACTIVE',
  'LOGIN_PERIOD_ENDED',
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

/// Stable backend `error.code` values (election-backend
/// `_core/app-error-codes.ts`) mapped to translation keys. Codes win over the
/// unchanged English messages; older backends that only send `FORBIDDEN` plus
/// a message still resolve through [_englishMessageKeys] and the status.
const codeMessageKeys = <String, String>{
  'VOTER_NOT_FOUND': 'number_is_not_registered',
  'ELECTION_SCOPE_REQUIRED': 'number_is_not_registered',
  'ELECTION_NOT_FOUND': 'no_stage_found',
  'NO_ACTIVE_STAGE': 'no_stage_found',
  'LOGIN_PERIOD_INACTIVE': 'LOGIN_PERIOD_INACTIVE',
  'LOGIN_PERIOD_ENDED': 'LOGIN_PERIOD_ENDED',
  'STAGE_ACTION_NOT_ALLOWED': 'stage_action_not_allowed',
  'ACTION_NOT_ALLOWED': 'action_not_allowed',
  'PROTECTED_FIELD': 'action_not_allowed',
  'FOREIGN_REFERENCE': 'action_not_allowed',
  'ADMINISTRATIVE_OPERATION': 'action_not_allowed',
  'VOTER_NOT_IN_ELECTION': 'voter_not_in_election',
  'TARGET_NOT_ATTENDED': 'target_not_attended',
  'CANDIDATE_NOT_ELIGIBLE': 'candidate_not_eligible',
  'INVALID_CANDIDATE_STATUS': 'invalid_candidate_status',
  'ALREADY_NOMINATED': 'already_nominated',
  'ALREADY_SECONDED': 'already_seconded',
  'SELF_ENDORSEMENT_NOT_ALLOWED': 'self_endorsement_not_allowed',
  'PARTICIPATION_LIMIT_REACHED': 'participation_limit_reached',
  'CV_REQUIRED': 'cv_required',
  'APPEAL_STAGE_CLOSED': 'appeal_stage_closed',
  'APPEAL_TARGET_INVALID': 'appeal_target_invalid',
  'POLL_UNAVAILABLE': 'poll_unavailable',
  'INVALID_POLL_ANSWER': 'invalid_poll_answer',
  'POLL_ALREADY_ANSWERED': 'poll_already_answered',
  'RESULTS_NOT_PUBLISHED': 'results_not_published',
  'APP_CHECK_REQUIRED': 'app_check_failed',
  'APP_CHECK_INVALID': 'app_check_failed',
  'VOTER_PLATFORM_NOT_ALLOWED': 'voter_platform_not_allowed',
  'VOTER_PLATFORM_UNVERIFIED': 'voter_platform_unverified',
  // Delegations (election-backend `_core/delegation-rules.ts`).
  'DELEGATION_DISABLED': 'delegation_disabled',
  'DELEGATION_NOT_STARTED': 'delegation_not_started',
  'DELEGATION_NOT_CONFIGURED': 'delegation_not_configured',
  'DELEGATION_STAGE_NOT_APPLICABLE': 'delegation_stage_not_applicable',
  'DELEGATION_PRINCIPAL_PRESENT': 'delegation_principal_present',
  'DELEGATION_PRINCIPAL_NOT_ELIGIBLE': 'delegation_principal_not_eligible',
  'DELEGATION_PROXY_INVALID': 'delegation_proxy_invalid',
  'DELEGATION_PHONE_INVALID': 'delegation_phone_invalid',
  'DELEGATION_SELF_NOT_ALLOWED': 'delegation_self_not_allowed',
  'DELEGATION_CIRCULAR': 'delegation_circular',
  'DELEGATION_SUB_DELEGATION_NOT_ALLOWED':
      'delegation_sub_delegation_not_allowed',
  'DELEGATION_ALREADY_ACTIVE': 'delegation_already_active',
  'DELEGATION_DOCUMENT_INVALID': 'delegation_document_invalid',
  'DELEGATION_NOT_FOUND': 'delegation_not_found',
  'DELEGATION_INVALID_TRANSITION': 'delegation_invalid_transition',
  'DELEGATION_LIMIT_REACHED': 'delegation_limit_reached',
  'DELEGATION_REASON_REQUIRED': 'delegation_reason_required',
  'DELEGATION_NOT_USABLE': 'delegation_not_usable',
  'DELEGATION_PROXY_NOT_ATTENDED': 'delegation_proxy_not_attended',
  'DELEGATION_NOT_REQUIRED': 'delegation_not_required',
  'DELEGATION_ACTION_NOT_SUPPORTED': 'delegation_action_not_supported',
};

/// Message keys that mean "the account cannot use the app" (not a transient
/// failure): no voter record, or no election scope.
const _authenticationKeys = <String>{
  'UNAUTHORIZED',
  'number_is_not_registered',
};

const _networkKeys = <String>{
  'NETWORK_ERROR',
  'CONNECTION_TIMEOUT',
  'REQUEST_TIMEOUT',
  'TLS_ERROR',
};

ApiErrorKind apiErrorKind({
  required String messageKey,
  String? code,
  int? status,
}) {
  if (messageKey == 'REQUEST_CANCELLED') return ApiErrorKind.cancelled;
  if (_networkKeys.contains(messageKey)) return ApiErrorKind.network;
  if (messageKey == 'INVALID_RESPONSE') return ApiErrorKind.invalidResponse;
  if (code == 'APP_CHECK_REQUIRED' || code == 'APP_CHECK_INVALID') {
    return ApiErrorKind.appCheck;
  }
  if (code == 'VOTER_PLATFORM_NOT_ALLOWED') {
    return ApiErrorKind.platformRestricted;
  }
  if (messageKey == 'attend_required') return ApiErrorKind.attendance;
  if (status == 429 || messageKey == 'RATE_LIMIT') {
    return ApiErrorKind.rateLimited;
  }
  if ((status != null && status >= 500) ||
      messageKey == 'SERVICE_UNAVAILABLE' ||
      messageKey == 'INTERNAL_ERROR') {
    return ApiErrorKind.server;
  }
  if (status == 401 || _authenticationKeys.contains(messageKey)) {
    return ApiErrorKind.authentication;
  }
  if (status == 400 || status == 422 || messageKey == 'VALIDATION_ERROR') {
    return ApiErrorKind.validation;
  }
  if (status == 403 ||
      status == 409 ||
      businessErrorKeys.contains(messageKey) ||
      codeMessageKeys.containsValue(messageKey) ||
      _englishMessageKeys.containsValue(messageKey)) {
    return ApiErrorKind.business;
  }
  return ApiErrorKind.unknown;
}

/// Parses `Retry-After` (delta-seconds or HTTP-date). Values are capped so a
/// misconfigured proxy cannot lock a screen for hours.
Duration? parseRetryAfter(String? value, {DateTime? now}) {
  final text = value?.trim();
  if (text == null || text.isEmpty) return null;
  final seconds = num.tryParse(text);
  Duration? result;
  if (seconds != null) {
    if (seconds < 0 || seconds.isNaN) return null;
    result = Duration(milliseconds: (seconds * 1000).ceil());
  } else {
    try {
      final at = HttpDate.parse(text);
      final diff = at.difference(now ?? DateTime.now().toUtc());
      result = diff.isNegative ? Duration.zero : diff;
    } catch (_) {
      return null;
    }
  }
  const cap = Duration(minutes: 10);
  return result > cap ? cap : result;
}

const knownErrorKeys = <String>{
  ...genericErrorKeys,
  ...businessErrorKeys,
  'app_check_failed',
  'rate_limit_retry_after',
};

/// Every translation key the parser can produce (used by the locale test).
Set<String> get allErrorMessageKeys => {
  ...knownErrorKeys,
  ...codeMessageKeys.values,
  ..._englishMessageKeys.values,
  'attend_required',
};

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
  final codeKey = code == null ? null : codeMessageKeys[code];
  if (codeKey != null) return codeKey;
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

ParsedApiError parseResponseBody(
  dynamic data, {
  int? status,
  Duration? retryAfter,
}) {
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
    retryAfter: retryAfter,
  );
}

ParsedApiError parseDioException(DioException error) {
  final retryAfter = parseRetryAfter(
    error.response?.headers.value('retry-after'),
  );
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
          retryAfter: retryAfter,
        );
      }
      if (error.type == DioExceptionType.badCertificate) {
        return const ParsedApiError(messageKey: 'TLS_ERROR');
      }
      final status = error.response?.statusCode;
      return ParsedApiError(
        messageKey: _statusKey(status) ?? 'unknown_error_occurred',
        status: status,
        retryAfter: retryAfter,
      );
  }
}

bool isSafeToRetry(String method, String path) {
  final verb = method.toUpperCase();
  // The legacy profile GET can register a device. It has no replay contract.
  final uri = Uri.tryParse(path);
  if (uri?.path.replaceAll(RegExp(r'/+$'), '') == '/api/appapi/user' &&
      uri!.queryParameters.containsKey('deviceToken')) {
    return false;
  }
  if (path.contains('/voting') && verb != 'GET') return false;
  return verb == 'GET' || verb == 'HEAD';
}

import 'package:dio/dio.dart';
import 'package:election/api_error.dart';
import 'package:election/localization/ar.dart';
import 'package:election/localization/en.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> envelope(String? code, String? message) => {
  'ok': false,
  'data': null,
  'error': {'code': ?code, 'message': ?message},
  'meta': null,
};

void main() {
  test('parses the corrected service-unavailable envelope', () {
    final parsed = parseResponseBody({
      'ok': false,
      'data': null,
      'error': {
        'code': 'SERVICE_UNAVAILABLE',
        'message': 'Service temporarily unavailable',
      },
      'meta': {'requestId': 'ref-1'},
    }, status: 503);

    expect(parsed.messageKey, 'SERVICE_UNAVAILABLE');
    expect(parsed.status, 503);
    expect(parsed.requestId, 'ref-1');
    expect(parsed.isIndeterminate, isTrue);
  });

  test('parses a legacy server error as an internal error', () {
    final parsed = parseResponseBody(
      envelope(null, 'Server error'),
      status: 500,
    );
    expect(parsed.messageKey, 'INTERNAL_ERROR');
  });

  test('keeps voting business codes and field errors', () {
    final parsed = parseResponseBody({
      'ok': false,
      'data': null,
      'error': {
        'code': 'ALREADY_VOTED',
        'message': 'you_have_already_voted',
        'fields': {'phone': 'Invalid phone number.', 'password': 'secret'},
      },
      'meta': null,
    }, status: 400);
    expect(parsed.messageKey, 'ALREADY_VOTED');
    expect(parsed.fields['phone'], 'Invalid phone number.');
    expect(parsed.fields.containsKey('password'), isFalse);
    expect(parsed.isIndeterminate, isFalse);
  });

  group('every backend voting denial maps to a specific key', () {
    // election-backend src/app/api/_core/voting-rules.ts VOTING_DENIAL
    const denials = {
      'ELECTION_SETTINGS_INVALID': ['election_settings_invalid', 503],
      'LOGIN_PERIOD_INACTIVE': ['login_period_not_active', 403],
      'VOTING_NOT_STARTED': ['voting_not_started', 403],
      'VOTING_CLOSED': ['voting_closed', 403],
      'VOTING_DISABLED': ['voting_disabled', 403],
      'VOTING_STAGE_NOT_ACTIVE': ['voting_stage_not_active', 403],
      'VOTER_NOT_ELIGIBLE': ['voter_not_eligible', 403],
      'ALREADY_VOTED': ['you_have_already_voted', 400],
      'INVALID_BALLOT': ['invalid_ballot', 400],
      'INVALID_CANDIDATES': ['invalid_candidates', 400],
    };
    denials.forEach((code, v) {
      test(code, () {
        final parsed = parseResponseBody(
          envelope(code, v[0] as String),
          status: v[1] as int,
        );
        expect(parsed.messageKey, isNot(anyOf('FORBIDDEN', 'BAD_REQUEST')));
        expect(arabic.containsKey(parsed.messageKey), isTrue);
      });
    });
  });

  test('a business message beats the generic FORBIDDEN code', () {
    final parsed = parseResponseBody(
      envelope('FORBIDDEN', 'already_nominated'),
      status: 403,
    );
    expect(parsed.messageKey, 'already_nominated');
  });

  test('known English backend messages are localized, not shown raw', () {
    expect(
      parseResponseBody(
        envelope('FORBIDDEN', 'Results not published'),
        status: 403,
      ).messageKey,
      'results_not_published',
    );
    expect(
      parseResponseBody(
        envelope('FORBIDDEN', 'Participation limit reached'),
        status: 403,
      ).messageKey,
      'participation_limit_reached',
    );
    expect(
      parseResponseBody({
        'ok': false,
        'error': 'file is required',
      }, status: 400).messageKey,
      'file_is_required',
    );
  });

  test('unknown server text falls back to a localized generic key', () {
    final parsed = parseResponseBody(
      envelope('BAD_REQUEST', 'Invalid identifier'),
      status: 400,
    );
    expect(parsed.messageKey, 'BAD_REQUEST');
    expect(
      parseResponseBody('<html>502 Bad Gateway</html>', status: 502).messageKey,
      'SERVICE_UNAVAILABLE',
    );
    expect(parseResponseBody(null, status: 429).messageKey, 'RATE_LIMIT');
    expect(parseResponseBody(null, status: 422).messageKey, 'VALIDATION_ERROR');
  });

  test('classifies connection failures without exposing Dio text', () {
    final parsed = parseDioException(
      DioException(
        requestOptions: RequestOptions(path: '/api/appapi/checkuser'),
        type: DioExceptionType.connectionError,
        message: 'SocketException: Connection refused 10.0.0.5',
      ),
    );
    expect(parsed.messageKey, 'NETWORK_ERROR');
    expect(parsed.isIndeterminate, isTrue);
  });

  test('a receive timeout is indeterminate (vote may have been stored)', () {
    final parsed = parseDioException(
      DioException(
        requestOptions: RequestOptions(path: '/api/appapi/voting/'),
        type: DioExceptionType.receiveTimeout,
      ),
    );
    expect(parsed.isIndeterminate, isTrue);

    final transform = parseDioException(
      DioException(
        requestOptions: RequestOptions(path: '/api/appapi/voting/'),
        type: DioExceptionType.transformTimeout,
      ),
    );
    expect(transform.messageKey, 'REQUEST_TIMEOUT');
    expect(transform.isIndeterminate, isTrue);
  });

  test('does not treat voting writes as safe to retry', () {
    expect(isSafeToRetry('POST', '/api/appapi/voting/'), isFalse);
    expect(isSafeToRetry('PATCH', '/api/appapi/voters/'), isFalse);
    expect(isSafeToRetry('GET', '/api/appapi/checkuser'), isTrue);
  });

  test('every known error key is translated in Arabic and English', () {
    final missingAr = allErrorMessageKeys.where((k) => !arabic.containsKey(k));
    final missingEn = allErrorMessageKeys.where((k) => !english.containsKey(k));
    expect(missingAr, isEmpty);
    expect(missingEn, isEmpty);
  });
}

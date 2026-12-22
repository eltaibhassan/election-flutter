import 'package:election/models/nomination_allowance.dart';
import 'package:election/models/voters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('shared nomination and endorsement allowance', () {
    for (final counts in const [
      [10, 0, 0],
      [5, 0, 5],
      [0, 0, 10],
      [0, 7, 3],
      [4, 3, 3],
      [8, 7, 0],
    ]) {
      test('${counts[0]} nominations + ${counts[1]} endorsements', () {
        final allowance = NominationAllowance.fromJson({
          'voteCount': 10,
          'nominationCount': counts[0],
          'endorsementCount': counts[1],
        });
        expect(allowance.remainingCount, counts[2]);
        expect(
          NominationAllowance.fromJson(allowance.toJson()).remainingCount,
          counts[2],
        );
      });
    }

    test(
      'metadata retains independent counts even when the visible page is empty',
      () {
        final response = VotersResponse.fromJson({
          'data': [],
          'meta': {
            'page': 1,
            'limit': 1,
            'total': 0,
            'pages': 0,
            'participationAllowances': {
              'proxy': {
                'voteCount': 10,
                'nominationCount': 10,
                'endorsementCount': 0,
              },
              'principal': {
                'voteCount': 10,
                'nominationCount': 4,
                'endorsementCount': 3,
              },
            },
          },
        });
        expect(response.data, isEmpty);
        expect(
          response.meta.participationAllowances['proxy']!.remainingCount,
          0,
        );
        expect(
          response.meta.participationAllowances['principal']!.remainingCount,
          3,
        );
        expect(
          VotersMeta.fromJson(response.meta.toJson())
              .participationAllowances['principal']!
              .remainingCount,
          3,
        );
      },
    );

    test('old envelopes parse without manufacturing an allowance', () {
      expect(
        VotersResponse.fromJson({'data': [], 'meta': null})
            .meta
            .participationAllowances,
        isEmpty,
      );
      expect(
        VotersMeta.fromJson({'page': 1}).participationAllowances['self'],
        isNull,
      );
    });
  });
}

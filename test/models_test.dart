import 'package:election/models/election_setting.dart';
import 'package:election/models/result.dart';
import 'package:election/models/voters.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shapes below mirror what the current Next.js backend returns
/// (Elections model, `_core/results.ts`, `appapi/voters`).
void main() {
  group('ElectionSettingModel', () {
    const now = 1_000_000;
    Map<String, dynamic> stage(
      String name,
      int start,
      int end, {
      bool enabled = true,
      bool? attend,
    }) => {
      'name': name,
      'startDate': start,
      'endDate': end,
      'enabled': enabled,
      'attendRequired': ?attend,
    };

    test('attendance is read per stage, defaulting to the schema default', () {
      final m = ElectionSettingModel.fromJson({
        'stages': [
          stage('Voting', 0, 10, attend: false),
          stage('CandidateNominations', 0, 10),
        ],
      });
      expect(m.stages[0].attendRequired, isFalse);
      expect(m.stages[1].attendRequired, isTrue);
      // The backend no longer sends an election-level flag; the legacy
      // default of `true` blocked every non-attended voter in every stage.
      expect(m.attendRequired, isFalse);
    });

    test('current stage is the first enabled stage containing now', () {
      final m = ElectionSettingModel.fromJson({
        'stages': [
          stage('CandidateNominations', 0, now - 1),
          stage('ConfirmAndWithdrow', 0, 2 * now, enabled: false),
          stage('Voting', now, now),
          stage('PublicationFinalResults', 0, 2 * now),
        ],
      });
      expect(m.currentStage(now)?.name, 'Voting');
      expect(m.currentStage(now + 1)?.name, 'PublicationFinalResults');
      expect(m.currentStage(3 * now), isNull);
    });

    test('tolerates numeric doubles and missing fields', () {
      final m = ElectionSettingModel.fromJson({
        'voteCount': 3.0,
        'loginStartDate': 1.0,
        'stages': [
          {'name': 'Voting', 'startDate': 1.0, 'endDate': 2.0},
        ],
      });
      expect(m.voteCount, 3);
      expect(m.maxSelections, 3);
      expect(m.stages.single.enabled, isFalse);
      expect(ElectionSettingModel.fromJson({}).maxSelections, 13);
    });
  });

  group('ResultModel', () {
    test('parses rank and redacted tallies from the results endpoint', () {
      final r = ResultResponse.fromJson({
        'ok': true,
        'data': [
          {
            'candidateId': 'a',
            'fullName': 'A',
            'photoURL': '',
            'votes': 0,
            'rank': 1,
            'voteCountsVisible': false,
          },
          {'candidateId': 'b', 'fullName': 'B', 'votes': 4, 'rank': 2},
        ],
        'meta': {'page': 1, 'limit': 200, 'total': 2, 'pages': 1},
      });
      expect(r.data.first.voteCountsVisible, isFalse);
      expect(r.data.first.rank, 1);
      expect(r.data.last.voteCountsVisible, isTrue);
      expect(r.data.last.votes, 4);
      expect(r.meta.total, 2);
    });

    test('ties share a rank and nothing throws on missing fields', () {
      final r = ResultModel.fromJson({'votes': 2.0});
      expect(r.votes, 2);
      expect(r.rank, 0);
      expect(r.candidateId, '');
    });

    test('share is computed against total voters and clamped', () {
      expect(resultShare(2, 4), 0.5);
      expect(resultShare(5, 4), 1.0);
      expect(resultShare(1, 0), 0.0);
    });
  });

  test('VotersModel reads photoURL with legacy photo fallback', () {
    expect(VotersModel.fromJson({'photoURL': 'x'}).photoURL, 'x');
    expect(VotersModel.fromJson({'photo': 'y'}).photoURL, 'y');
    expect(
      VotersModel.fromJson({'voteStatus': 'Voted'}).voteStatus,
      VoteStatus.voted,
    );
  });
}

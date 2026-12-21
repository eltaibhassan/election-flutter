// INTIKHAB-PROFILE-UPDATE-FIX-01: biography text interchange with the web and
// translation completeness of the profile flow.
import 'dart:io';

import 'package:election/localization/ar.dart';
import 'package:election/localization/en.dart';
import 'package:election/models/voters.dart';
import 'package:election/utils/function/bio_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('bioToPlainText (web editor writes HTML, the app writes text)', () {
    test('plain text is unchanged apart from trimming', () {
      expect(bioToPlainText('  Hello there  '), 'Hello there');
      expect(bioToPlainText('line one\nline two'), 'line one\nline two');
      expect(bioToPlainText('a < b and c > d'), 'a < b and c > d');
      expect(bioToPlainText('AT&T and R&D'), 'AT&T and R&D');
      expect(bioToPlainText('نبذة قصيرة عني'), 'نبذة قصيرة عني');
    });

    test('editor HTML becomes readable text', () {
      expect(
        bioToPlainText('<p>Hello <strong>world</strong></p>'),
        'Hello world',
      );
      expect(
        bioToPlainText('<p>First</p><p>Second&nbsp;line &amp; more</p>'),
        'First\nSecond line & more',
      );
      expect(bioToPlainText('one<br>two<br/>three'), 'one\ntwo\nthree');
      expect(bioToPlainText('<ul><li>a</li><li>b</li></ul>'), 'a\nb');
      expect(bioToPlainText('<p>&lt;b&gt; stays text</p>'), '<b> stays text');
    });

    test('an empty editor value is empty', () {
      expect(bioToPlainText('<p></p>'), isEmpty);
      expect(bioToPlainText('<p><br></p>'), isEmpty);
      expect(bioToPlainText(''), isEmpty);
    });

    test('the voter model exposes plain text and keeps the missing-bio placeholder', () {
      expect(
        VotersModel.fromJson({'_id': 'a', 'bio': '<p>Web bio</p>'}).bio,
        'Web bio',
      );
      expect(VotersModel.fromJson({'_id': 'a'}).bio, kNoBioPlaceholder);
      expect(VotersModel.fromJson({'_id': 'a', 'bio': ''}).bio, isEmpty);
    });
  });

  group('profile translations', () {
    // Every `'key'.tr` used by the profile flow must exist in both languages.
    final sources = [
      ...Directory('lib/screens/more/profile')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')),
      File('lib/controllers/user_controller.dart'),
    ];
    final keys = <String>{
      for (final file in sources)
        for (final m in RegExp(
          r'''['"]([A-Za-z0-9_]+)['"]\.tr\b''',
        ).allMatches(file.readAsStringSync()))
          m.group(1)!,
      // Server error keys the profile save can surface.
      'PAYLOAD_TOO_LARGE',
      'UNSUPPORTED_MEDIA_TYPE',
      'VALIDATION_ERROR',
      'RATE_LIMIT',
      'FORBIDDEN',
      'UNAUTHORIZED',
      'INVALID_RESPONSE',
      'unknown_error_occurred',
      'file_is_required',
      'upload_failed',
    };

    test('the scan found the profile keys', () {
      expect(keys, containsAll(['save_changes', 'write_short_bio', 'saving']));
      expect(keys.length, greaterThan(25));
    });

    for (final entry in {'English': english, 'Arabic': arabic}.entries) {
      test('${entry.key} has every profile key with a real value', () {
        final missing = keys.where((k) => !entry.value.containsKey(k)).toList();
        expect(missing, isEmpty, reason: 'missing in ${entry.key}');
        final blank = keys
            .where((k) => (entry.value[k] ?? '').trim().isEmpty)
            .toList();
        expect(blank, isEmpty);
      });
    }

    test('English strings are English and Arabic strings are Arabic', () {
      final arabicLetters = RegExp(r'[\u0600-\u06FF]');
      for (final k in keys) {
        expect(
          arabicLetters.hasMatch(english[k] ?? ''),
          isFalse,
          reason: 'english[$k]',
        );
        // Server-error keys are translated elsewhere; check the profile ones.
        if (!k.contains(RegExp(r'[A-Z]')) && k != 'success' && k != 'error') {
          expect(
            arabicLetters.hasMatch(arabic[k] ?? ''),
            isTrue,
            reason: 'arabic[$k]',
          );
        }
      }
    });
  });
}

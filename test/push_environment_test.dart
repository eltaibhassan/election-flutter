import 'package:election/push_environment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'debug and profile builds refuse the production project, even when named',
    () {
      expect(
        PushEnvironment.allows(
          release: false,
          project: PushEnvironment.productionProject,
          isolatedProject: PushEnvironment.productionProject,
        ),
        isFalse,
      );
    },
  );

  test(
    'non-release push requires the explicitly configured isolated project',
    () {
      for (final configured in ['', 'another-project', 'isolated-project']) {
        expect(
          PushEnvironment.allows(
            release: false,
            project: 'isolated-project',
            isolatedProject: configured,
          ),
          configured == 'isolated-project',
        );
      }
    },
  );

  test('release push preserves production routing and fails closed without a project', () {
    expect(
      PushEnvironment.allows(
        release: true,
        project: PushEnvironment.productionProject,
        isolatedProject: '',
      ),
      isTrue,
    );
    expect(
      PushEnvironment.allows(release: true, project: '', isolatedProject: ''),
      isFalse,
    );
  });
}

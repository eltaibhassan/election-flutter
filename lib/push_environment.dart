import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Non-release builds use an explicitly selected, isolated Firebase project.
/// This project id is public configuration, not a Firebase credential.
class PushEnvironment {
  static const productionProject = 'onlineelectionsd';
  static const testProject = String.fromEnvironment('PUSH_TEST_PROJECT_ID');

  static bool allows({
    required bool release,
    required String project,
    required String isolatedProject,
  }) =>
      project.isNotEmpty &&
      (release || (project != productionProject && project == isolatedProject));

  static bool get enabled => allows(
    release: kReleaseMode,
    project: Firebase.app().options.projectId,
    isolatedProject: testProject,
  );
}

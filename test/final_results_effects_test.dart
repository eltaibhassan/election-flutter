import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/models/result.dart';
import 'package:election/screens/home/stages/stages/08_publication_results_objections/publication_results_objections.dart';
import 'package:election/screens/home/stages/stages/09_publication_final_results/publication_final_results.dart';
import 'package:election/utils/constants/stage.dart';
import 'package:election/utils/widget/final_results_effects.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

const fireworks = ValueKey('final-results-fireworks');

class _Theme extends ThemeSettingController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Results extends VoitingController {
  final response = Rxn<ResultResponse>();

  @override
  ResultResponse? get results => response.value;

  @override
  Future<bool> getVoting({
    Map<String, dynamic>? query,
    bool fresh = false,
  }) async => true;
}

ResultResponse data({
  String? stageName = Stages.publicationFinalResults,
  bool hidden = false,
  bool empty = false,
}) => ResultResponse(
  meta: ResultMeta(
    page: 1,
    limit: 20,
    total: empty ? 0 : 1,
    pages: 1,
    stageName: stageName,
  ),
  data: empty
      ? []
      : [
          ResultModel(
            id: 'fixture',
            candidateId: 'fixture',
            photoURL: '',
            fullName: 'Candidate',
            votes: hidden ? 987654 : 7,
            rank: 1,
            voteCountsVisible: !hidden,
          ),
        ],
);

Widget host({
  String? stageName = Stages.publicationFinalResults,
  bool ready = true,
  bool reducedMotion = false,
  bool ticking = true,
  ValueChanged<Animation<double>?>? onClock,
  VoidCallback? onBuild,
  VoidCallback? onTap,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reducedMotion),
    child: Scaffold(
      body: TickerMode(
        enabled: ticking,
        child: FinalResultsEffects(
          stageName: stageName,
          ready: ready,
          child: Builder(
            builder: (context) {
              onBuild?.call();
              onClock?.call(FinalResultsEffects.animationOf(context));
              return Center(
                child: TextButton(
                  onPressed: onTap ?? () {},
                  child: const Text('Action'),
                ),
              );
            },
          ),
        ),
      ),
    ),
  ),
);

Future<void> mount(WidgetTester tester, Widget widget) async {
  await tester.pumpWidget(widget);
  await tester.pump();
  addTearDown(() async => tester.pumpWidget(const SizedBox.shrink()));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    Get.testMode = true;
    WidgetsBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
  });
  tearDown(() => Get.reset());

  for (final stage in [...Stages.keys, null, 'unknown-stage']) {
    testWidgets('celebration is permitted only for the final stage: $stage', (
      tester,
    ) async {
      await mount(tester, host(stageName: stage));
      expect(
        find.byKey(fireworks),
        stage == Stages.publicationFinalResults ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets(
    'continues after multiple four-second cycles without rebuilding content',
    (tester) async {
      Animation<double>? clock;
      var builds = 0;
      await mount(
        tester,
        host(onClock: (value) => clock = value, onBuild: () => builds++),
      );
      final firstClock = clock;
      final initialBuilds = builds;
      await tester.pump(const Duration(seconds: 13));
      final previous = clock!.value;
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(fireworks), findsOneWidget);
      expect(clock!.value, isNot(previous));
      expect(clock, same(firstClock));
      expect((clock as AnimationController).isAnimating, isTrue);
      expect(builds, initialBuilds);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('refreshes keep the existing clock and canvas', (tester) async {
    Animation<double>? clock;
    Widget view() => host(onClock: (value) => clock = value);
    await mount(tester, view());
    await tester.pump(const Duration(milliseconds: 900));
    final originalClock = clock;
    final canvas = tester.element(find.byKey(fireworks));
    final phase = clock!.value;
    await tester.pumpWidget(view());
    expect(clock, same(originalClock));
    expect(tester.element(find.byKey(fireworks)), same(canvas));
    expect(clock!.value, phase);
  });

  testWidgets('fireworks do not intercept touches', (tester) async {
    var taps = 0;
    await mount(tester, host(onTap: () => taps++));
    await tester.tap(find.text('Action'));
    expect(taps, 1);
  });

  testWidgets('empty or unavailable results do not animate', (tester) async {
    await mount(tester, host(ready: false));
    expect(find.byKey(fireworks), findsNothing);
  });

  testWidgets('a server phase change removes effects immediately', (
    tester,
  ) async {
    await mount(tester, host());
    expect(find.byKey(fireworks), findsOneWidget);
    await tester.pumpWidget(
      host(stageName: Stages.publicationResultsObjections),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(fireworks), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('reduced motion disables and re-enables effects', (tester) async {
    await mount(tester, host(reducedMotion: true));
    expect(find.byKey(fireworks), findsNothing);
    await tester.pumpWidget(host());
    expect(find.byKey(fireworks), findsOneWidget);
    await tester.pumpWidget(host(reducedMotion: true));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(fireworks), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('an offstage route suspends its ticker', (tester) async {
    await mount(tester, host());
    await tester.pumpWidget(host(ticking: false));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(fireworks), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(host());
    expect(find.byKey(fireworks), findsOneWidget);
  });

  testWidgets('backgrounding pauses the clock and returning resumes it', (
    tester,
  ) async {
    Animation<double>? clock;
    await mount(tester, host(onClock: (value) => clock = value));
    final controller = clock as AnimationController;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(controller.isAnimating, isFalse);
    await tester.pump();
    expect(find.byKey(fireworks), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(controller.isAnimating, isTrue);
    expect(find.byKey(fireworks), findsOneWidget);
  });

  testWidgets('leaving the screen disposes every animation ticker', (
    tester,
  ) async {
    await mount(tester, host());
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(find.byKey(fireworks), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  for (final finalStage in [false, true]) {
    testWidgets(
      'real ${finalStage ? 'final' : 'objection'} screen gates its effects',
      (tester) async {
        Get.put<ThemeSettingController>(_Theme());
        Get.put(VoterController());
        final controller = _Results()
          ..response.value = data(
            stageName: finalStage
                ? Stages.publicationFinalResults
                : Stages.publicationResultsObjections,
          );
        Get.put<VoitingController>(controller);
        await mount(
          tester,
          MaterialApp(
            home: Scaffold(
              body: finalStage
                  ? const PublicationFinalResults()
                  : const PublicationResultsObjections(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 800));
        expect(find.text('Candidate'), findsOneWidget);
        expect(
          find.byKey(fireworks),
          finalStage ? findsOneWidget : findsNothing,
        );
        if (!finalStage) {
          expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a stale final screen obeys the phase returned by the server', (
    tester,
  ) async {
    Get.put<ThemeSettingController>(_Theme());
    Get.put(VoterController());
    Get.put<VoitingController>(
      _Results()
        ..response.value = data(stageName: Stages.publicationResultsObjections),
    );
    await mount(
      tester,
      const MaterialApp(home: Scaffold(body: PublicationFinalResults())),
    );
    expect(find.text('Candidate'), findsOneWidget);
    expect(find.byKey(fireworks), findsNothing);
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
  });

  testWidgets('hidden tallies remain hidden while the final effects run', (
    tester,
  ) async {
    Get.put<ThemeSettingController>(_Theme());
    Get.put(VoterController());
    Get.put<VoitingController>(_Results()..response.value = data(hidden: true));
    await mount(
      tester,
      const MaterialApp(home: Scaffold(body: PublicationFinalResults())),
    );
    expect(find.byKey(fireworks), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText && widget.text.toPlainText().contains('987654'),
      ),
      findsNothing,
    );
  });

  test('result metadata preserves the authoritative server phase', () {
    final meta = ResultMeta.fromJson({
      'stageName': Stages.publicationFinalResults,
    });
    expect(meta.stageName, Stages.publicationFinalResults);
    expect(meta.toJson()['stageName'], Stages.publicationFinalResults);
    expect(ResultMeta.fromJson({}).stageName, isNull);
    expect(ResultMeta.fromJson({'stageName': 7}).stageName, isNull);
  });
}

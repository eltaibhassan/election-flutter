import 'package:election/utils/widget/refresh_notice.dart';
import 'package:election/utils/widget/api_failure.dart';
import 'package:election/controllers/polls.dart';
import 'package:election/models/polls.dart';
import 'package:election/screens/polls/header_card.dart';
import 'package:election/screens/polls/question.dart';
import 'package:election/screens/polls/results_view.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/widget/blank_screen_center.dart';
import 'package:election/utils/widget/header.dart';
import 'package:election/utils/widget/platform_restricted.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class PollsScreen extends StatefulWidget {
  const PollsScreen({super.key});

  @override
  State<PollsScreen> createState() => _PollsScreenState();
}

class _PollsScreenState extends State<PollsScreen> {
  final controller = PollController.instance;

  late final PageController _pageController;

  int _currentIndex = 0;
  final Map<String, String> _selectedAnswers = {};

  PollModel? get _poll => controller.poll;

  List<PollQuestionModel> get _questions {
    final items = [...?_poll?.questions];
    items.sort((a, b) => a.order.compareTo(b.order));
    return items;
  }

  PollQuestionModel get _currentQuestion => _questions[_currentIndex];

  bool get _hasPoll => _poll != null;
  bool get _hasQuestions => _questions.isNotEmpty;
  bool get _isLastQuestion => _currentIndex == _questions.length - 1;

  // Server time and the backend's `phase` decide; see PollModel.phaseAt.
  bool get _isNotStarted => _poll?.phaseAt() == PollPhase.upcoming;

  bool get _isEnded => _poll?.phaseAt() == PollPhase.ended;

  bool get _canShowResults {
    if (_poll == null) return false;
    return _isEnded && _poll!.canViewResults;
  }

  double get _progress {
    if (_questions.isEmpty) return 0;
    return (_currentIndex + 1) / _questions.length;
  }

  int get _answeredCount => _selectedAnswers.length;

  bool get _canGoNext {
    if (_questions.isEmpty) return false;
    final key = _questionKey(_currentQuestion, _currentIndex);
    return _selectedAnswers.containsKey(key);
  }

  bool get _allAnswered => _answeredCount == _questions.length;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      PollController.instance.getActivePoll();
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _questionKey(PollQuestionModel q, int index) {
    return (q.id != null && q.id!.isNotEmpty) ? q.id! : 'q_$index';
  }

  void _resetLocalState() {
    _currentIndex = 0;
    _selectedAnswers.clear();
    if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
  }

  void _selectOption(
    PollQuestionModel question,
    int questionIndex,
    PollOptionModel option,
  ) {
    final key = _questionKey(question, questionIndex);
    final value = (option.id != null && option.id!.isNotEmpty)
        ? option.id!
        : 'opt_${questionIndex}_${option.order}';

    setState(() {
      _selectedAnswers[key] = value;
    });
  }

  Future<void> _goNext() async {
    if (controller.hasParticipated) {
      Get.snackbar(
        'تنبيه',
        'لقد قمت بالمشاركة في هذا الاستطلاع مسبقاً',
        snackPosition: SnackPosition.BOTTOM,
        margin: const EdgeInsets.all(12),
      );
      return;
    }

    if (!_canGoNext) {
      Get.snackbar(
        'تنبيه',
        'يرجى اختيار إجابة قبل المتابعة',
        snackPosition: SnackPosition.BOTTOM,
        margin: const EdgeInsets.all(12),
      );
      return;
    }

    if (_isLastQuestion) {
      await _submitPoll();
      return;
    }

    final nextIndex = _currentIndex + 1;
    setState(() {
      _currentIndex = nextIndex;
    });

    await _pageController.animateToPage(
      nextIndex,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _goPrevious() async {
    if (_currentIndex == 0) return;

    final prevIndex = _currentIndex - 1;
    setState(() {
      _currentIndex = prevIndex;
    });

    await _pageController.animateToPage(
      prevIndex,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _submitPoll() async {
    if (!_allAnswered || _poll == null) {
      Get.snackbar(
        'تنبيه',
        'يرجى الإجابة على جميع الأسئلة قبل الإرسال',
        snackPosition: SnackPosition.BOTTOM,
        margin: const EdgeInsets.all(12),
      );
      return;
    }

    if (controller.hasParticipated) {
      Get.snackbar(
        'تنبيه',
        'لقد قمت بالمشاركة في هذا الاستطلاع مسبقاً',
        snackPosition: SnackPosition.BOTTOM,
        margin: const EdgeInsets.all(12),
      );
      return;
    }

    final payload = {
      'pollId': _poll!.id,
      'answers': _questions.asMap().entries.map((entry) {
        final index = entry.key;
        final q = entry.value;
        final qKey = _questionKey(q, index);

        return {'questionId': q.id, 'optionId': _selectedAnswers[qKey]};
      }).toList(),
    };

    final ok = await controller.submitPoll(payload);

    // The controller already showed the specific, localized server error.
    if (!ok) return;

    _resetLocalState();

    Get.dialog(
      AlertDialog(
        title: const Text('تم الإرسال'),
        content: const Text('تم تسجيل مشاركتك بنجاح'),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('حسناً')),
        ],
      ),
    );
  }

  Future<void> _refresh() async {
    _resetLocalState();
    await controller.getActivePoll();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final t = theme.textTheme;

    return RefreshNotice(
      child: Scaffold(
        appBar: MyAppHeader(
          title: 'الاستطلاع'.tr,
          width: size.width,
          main: true,
        ),
        body: PlatformRestrictionGate(
          child: Obx(() {
            final isLoading = controller.isLoading;
            final poll = controller.poll;
            if (isLoading && poll == null) {
              return const _PollLoadingView();
            }

            if (controller.errorKey.value != null) {
              return ApiFailure(
                message: controller.errorKey.value!,
                onRetry: controller.getActivePoll,
              );
            }

            return RefreshIndicator(
              onRefresh: _refresh,
              child: !_hasPoll || _isNotStarted
                  ? BlankScreen(subTitle: "لا يوجد استطلاع نشط حالياً")
                  : _canShowResults
                  ? PollResultsView(poll: _poll!)
                  : _isEnded
                  ? BlankScreen(subTitle: "لا يوجد استطلاع نشط حالياً")
                  : controller.hasParticipated
                  ? _PollSubmittedView(poll: _poll!)
                  : !_hasQuestions
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(height: size.height * 0.18),
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'هذا الاستطلاع لا يحتوي على أسئلة حالياً',
                              style: t.titleMedium,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        PollHeaderCard(
                          poll: _poll!,
                          currentIndex: _currentIndex,
                          totalQuestions: _questions.length,
                          progress: _progress,
                          answeredCount: _answeredCount,
                        ),
                        Expanded(
                          child: PageView.builder(
                            controller: _pageController,
                            itemCount: _questions.length,
                            physics: const NeverScrollableScrollPhysics(),
                            itemBuilder: (_, index) {
                              final question = _questions[index];
                              final qKey = _questionKey(question, index);
                              final selectedValue = _selectedAnswers[qKey];

                              final options = [...question.options]
                                ..sort((a, b) => a.order.compareTo(b.order));

                              return ListView(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  20,
                                ),
                                children: [
                                  QuestionCard(
                                    questionNumber: index + 1,
                                    totalQuestions: _questions.length,
                                    question: question,
                                    selectedValue: selectedValue,
                                    onSelect: (option) =>
                                        _selectOption(question, index, option),
                                    options: options,
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                          decoration: BoxDecoration(
                            color: c.surface,
                            border: Border(
                              top: BorderSide(
                                color: c.outlineVariant.withValues(alpha: 0.35),
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              if (_currentIndex > 0)
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: controller.isSubmitting
                                        ? null
                                        : _goPrevious,
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size.fromHeight(50),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    child: const Text('السابق'),
                                  ),
                                ),
                              if (_currentIndex > 0) const SizedBox(width: 12),
                              Expanded(
                                flex: 2,
                                child: Obx(() {
                                  final isSubmitting = controller.isSubmitting;

                                  return FilledButton(
                                    onPressed: isSubmitting ? null : _goNext,
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size.fromHeight(50),
                                      backgroundColor: myPrimary,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    child: isSubmitting
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : Text(
                                            _isLastQuestion
                                                ? 'إرسال الاستطلاع'
                                                : 'التالي',
                                          ),
                                  );
                                }),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            );
          }),
        ),
      ),
    );
  }
}

class _PollLoadingView extends StatelessWidget {
  const _PollLoadingView();

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Container(
          height: 120,
          decoration: BoxDecoration(
            color: c.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          height: 320,
          decoration: BoxDecoration(
            color: c.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(22),
          ),
        ),
      ],
    );
  }
}

class _PollSubmittedView extends StatelessWidget {
  final PollModel poll;

  const _PollSubmittedView({required this.poll});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.16),
        Center(
          child: Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_circle_outline_rounded,
              size: 48,
              color: Colors.green,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'تمت المشاركة في الاستطلاع',
          textAlign: TextAlign.center,
          style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Text(
          poll.title,
          textAlign: TextAlign.center,
          style: t.titleSmall?.copyWith(color: c.onSurfaceVariant),
        ),
        const SizedBox(height: 14),
        Text(
          'لا يمكن المشاركة في نفس الاستطلاع أكثر من مرة.',
          textAlign: TextAlign.center,
          style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
        ),
      ],
    );
  }
}

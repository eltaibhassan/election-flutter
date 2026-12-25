import 'package:election/controllers/app_setting_controller.dart';
import 'package:election/utils/widget/api_failure.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/screens/home/root_screen.dart';
import 'package:election/push_notifications.dart';
import 'package:election/screens/landing/wellcome_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  VideoPlayerController? _controller;
  bool _controllerDisposed = false;

  bool _didNavigate = false; // يمنع التكرار
  bool _showVideo = true; // نزيل الفيديو من الشجرة قبل الانتقال

  /// Latest in-flight controller call (initialize/play). video_player keeps
  /// using the controller until such a call settles, so disposing earlier
  /// throws "VideoPlayerController was used after being disposed".
  Future<void>? _pending;

  bool get _canUseController =>
      mounted && !_controllerDisposed && _controller != null;

  @override
  void initState() {
    super.initState();
    PushNotifications.instance.launchStarted();
    final controller = VideoPlayerController.asset('assets/videos/riding.mp4');
    _controller = controller;
    // The clip (4.56 s) ends before the 5 s splash. On completion
    // video_player runs its own pause().then(seekTo(end)), which can resolve
    // after this screen disposed the controller. Looping avoids that path.
    final init = controller.initialize().then(
      (_) => controller.setLooping(true),
    );
    _pending = init;
    init
        .then((_) async {
          if (!mounted) return;
          setState(() {}); // لعرض أول فريم
          await _playVideo();
        })
        .catchError((Object _) async {
          // A video that cannot be decoded must not block the app.
          await _safeNavigate();
        });
  }

  Future<void> _playVideo() async {
    try {
      if (!_canUseController) return;
      final play = _controller!.play();
      _pending = play;
      await play;

      await Future.delayed(const Duration(seconds: 5));
      if (!_canUseController) return;
      await _safeNavigate();
    } catch (_) {
      await _safeNavigate();
    }
  }

  Future<void> _safeNavigate() async {
    if (!mounted || _didNavigate) return;
    _didNavigate = true;

    if (_showVideo) {
      setState(() {
        _showVideo = false;
      });
    }

    if (_canUseController && _controller!.value.isInitialized) {
      try {
        await _controller!.pause();
      } catch (_) {}
    }

    // 3) انتظر نهاية الإطار الحالي حتى يختفي الـ widget فعلاً
    await WidgetsBinding.instance.endOfFrame;

    final settings = AppSettingController.instance;
    if (settings.appSetting == null && !await settings.getAppSettings()) {
      if (mounted) setState(() => _didNavigate = false);
      return;
    }
    if (!mounted) return;
    // 4) الآن الانتقال آمن
    final authed = AuthenController.instance.isLoggedIn;
    if (authed) {
      Get.offAll(() => const RootScreen());
    } else {
      Get.offAll(() => const WelcomeScreen());
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => PushNotifications.instance.launchFinished(),
    );
  }

  @override
  void dispose() {
    _controllerDisposed = true;
    final c = _controller;
    _controller = null;
    final pending = _pending;
    if (c != null) {
      if (pending == null) {
        c.dispose();
      } else {
        pending.catchError((Object _) {}).whenComplete(c.dispose);
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    if (!_showVideo) {
      return Scaffold(
        body: Obx(() {
          final settings = AppSettingController.instance;
          return settings.isLoading
              ? const Center(child: CircularProgressIndicator())
              : ApiFailure(
                  message: settings.errorKey.value ?? 'INVALID_RESPONSE',
                  onRetry: () => _safeNavigate(),
                );
        }),
      );
    }
    if (!_canUseController) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final isReady = _controller!.value.isInitialized;

    return Scaffold(
      body: Stack(
        children: [
          SizedBox.expand(
            child: (_showVideo && isReady)
                ? FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: _controller!.value.size.width,
                      height: _controller!.value.size.height,
                      child: VideoPlayer(_controller!),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          Positioned(
            bottom: size.height * .3,
            left: 0,
            right: 0,
            child: Text(
              'app_name'.tr,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: Colors.white,
                fontSize: size.width * .1,
                fontWeight: FontWeight.w900,
                fontFamily: 'Cairo',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

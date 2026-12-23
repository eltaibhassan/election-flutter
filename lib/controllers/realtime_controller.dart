import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/notity_controller.dart';
import 'package:election/controllers/polls.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/realtime/config.dart';
import 'package:election/realtime/sse.dart';
import 'package:election/realtime/state.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

enum RealtimeConnectionState {
  connecting,
  connected,
  reconnecting,
  disconnected,
  unauthorized,
}

const realtimeResources = <String, Set<String>>{
  'nomination.updated': {'voters', 'user', 'profiles', 'results'},
  'candidate.updated': {'voters', 'user', 'profiles', 'results'},
  'attendance.updated': {'settings', 'user', 'profiles', 'voters'},
  'delegation.updated': {'settings', 'profiles', 'voters'},
  'stage.updated': {'settings', 'voters', 'profiles', 'results', 'polls'},
  'election.settings.updated': {'settings', 'voters', 'profiles', 'results'},
  'voter.updated': {'user', 'profiles', 'voters'},
  'voter.deleted': {
    'user',
    'settings',
    'profiles',
    'voters',
    'polls',
    'results',
  },
  'poll.updated': {'polls'},
  'poll.response.updated': {'polls'},
  // Appeals have no persisted GetX list in this app; the current form is preserved.
  'appeal.updated': {},
  'voting.completed': {'user', 'profiles'},
  'results.published': {'results'},
  'notification.created': {'notifications'},
  'election.reset': {
    'settings',
    'user',
    'profiles',
    'voters',
    'results',
    'polls',
    'notifications',
  },
};

class RealtimeController extends GetxController with WidgetsBindingObserver {
  final state = RealtimeConnectionState.disconnected.obs;
  final _workers = <Worker>[];
  final _pending = <String>{};
  final _seen = <String>{};
  final _random = Random();
  CancelToken? _cancel;
  Timer? _reconnect;
  Timer? _debounce;
  Timer? _safety;
  String _identity = '';
  String _election = '';
  int _generation = 0;
  int _attempts = 0;
  bool _background = false;
  bool _refreshing = false;
  DateTime? _lastProfile;
  DateTime? _lastRefresh;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _workers.add(ever(UserController.instance.userInfo, (_) => _sync()));
    _workers.add(ever(AuthenController.instance.uid, (_) => _sync()));
    if (Get.isRegistered<ElectionSettingController>()) {
      _workers.add(
        ever(
          ElectionSettingController.instance.platformRestricted,
          (_) => _platformChanged(),
        ),
      );
    }
    _armSafety();
    _sync();
  }

  /// One recovery timer: 120 s while a healthy stream is connected, 60 s while it is not.
  /// It is re-armed on every connection change, so it never runs next to a second timer.
  void _armSafety() {
    _safety?.cancel();
    if (isClosed) return;
    _safety = Timer(
      Duration(
        milliseconds: RealtimeConfig.safetyIntervalMs(
          connected: RealtimeStatus.connected,
        ),
      ),
      () {
        if (!_background && _identity.isNotEmpty) {
          _queue({'voters', 'polls', 'notifications', 'user', 'results'});
        }
        _armSafety();
      },
    );
  }

  void _sync() {
    final voter = UserController.instance.userInfo.value;
    final uid = AuthenController.instance.uid.value;
    final election = voter?.electionId ?? '';
    final identity = voter != null && uid != null && election.isNotEmpty
        ? '$uid:${voter.id}:$election'
        : '';
    if (identity == _identity) return;
    _stop();
    _identity = identity;
    _election = election;
    _attempts = 0;
    _seen.clear();
    _lastProfile = null;
    if (_identity.isNotEmpty && !_background) unawaited(_connect());
  }

  bool get _platformRestricted =>
      Get.isRegistered<ElectionSettingController>() &&
      ElectionSettingController.instance.platformRestricted.value;

  /// A prohibited platform opens no stream (the server would reject it), so no
  /// reconnection loop; a stream opens again once the ordinary settings refresh
  /// reports that the platform is allowed.
  void _platformChanged() {
    if (_platformRestricted) {
      _stop();
    } else if (_identity.isNotEmpty && !_background && _cancel == null) {
      _attempts = 0;
      unawaited(_connect());
    }
  }

  void _stop() {
    _generation++;
    _cancel?.cancel();
    _cancel = null;
    _reconnect?.cancel();
    _debounce?.cancel();
    _pending.clear();
    final wasConnected = RealtimeStatus.connected;
    RealtimeStatus.connected = false;
    state.value = RealtimeConnectionState.disconnected;
    // Re-arm only on a transport change; repeated failed attempts must not postpone the timer.
    if (wasConnected) _armSafety();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _background = false;
      _sync();
      if (_identity.isNotEmpty) {
        _queue({
          'settings',
          'user',
          'profiles',
          'voters',
          'polls',
          'notifications',
          'results',
        });
        if (_cancel == null) unawaited(_connect());
      }
    } else {
      _background = true;
      _stop();
    }
  }

  Future<void> _connect() async {
    if (_background ||
        _identity.isEmpty ||
        isClosed ||
        _cancel != null ||
        _platformRestricted) {
      return;
    }
    final generation = _generation;
    final epoch = SessionEpoch.value;
    final cancel = _cancel = CancelToken();
    bool current() =>
        !isClosed &&
        !_background &&
        generation == _generation &&
        epoch == SessionEpoch.value;
    state.value = _attempts == 0
        ? RealtimeConnectionState.connecting
        : RealtimeConnectionState.reconnecting;
    var delayMs = 0;
    var unauthorized = false;
    try {
      final response = await Api.openRealtime(cancel);
      if (!current()) return;
      if (response.statusCode == 204) {
        delayMs = RealtimeConfig.disabledRetryMs(_random);
        return;
      }
      final body = response.data;
      if (body == null) return;
      final parser = SseParser((message) {
        if (!current()) return;
        if (message.event == 'realtime.unauthorized') {
          unauthorized = true;
          state.value = RealtimeConnectionState.unauthorized;
          cancel.cancel();
          return;
        }
        if (message.event == 'realtime.ready' ||
            message.event == 'realtime.resync-required') {
          if (VoterController.instance.selectedVoters.isNotEmpty) {
            VoterController.instance.ballotReviewRequired.value = true;
          }
          state.value = RealtimeConnectionState.connected;
          RealtimeStatus.connected = true;
          _armSafety();
          _attempts = 0;
          _queue({
            'settings',
            'user',
            'profiles',
            'voters',
            'polls',
            'notifications',
            'results',
          });
          return;
        }
        if (!realtimeResources.containsKey(message.event)) return;
        try {
          final data = jsonDecode(message.data);
          if (data is! Map || data['electionId'] != _election) return;
        } on FormatException {
          return;
        }
        if (message.id.isNotEmpty && !_seen.add(message.id)) return;
        if (_seen.length > 512) _seen.remove(_seen.first);
        if ([
              'candidate.updated',
              'nomination.updated',
              'stage.updated',
              'election.settings.updated',
              'voter.deleted',
              'election.reset',
            ].contains(message.event) &&
            VoterController.instance.selectedVoters.isNotEmpty) {
          VoterController.instance.ballotReviewRequired.value = true;
        }
        _queue(realtimeResources[message.event]!);
      });
      await for (final chunk
          in body.stream
              .cast<List<int>>()
              .transform(utf8.decoder)
              .timeout(
                const Duration(
                  milliseconds: RealtimeConfig.inactivityTimeoutMs,
                ),
              )) {
        if (!current()) break;
        parser.add(chunk);
      }
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      unauthorized = unauthorized || status == 401 || status == 403;
      if (status == 404) delayMs = RealtimeConfig.disabledRetryMs(_random);
      // A platform denial is not an authentication failure: it shows the
      // restriction screen (through the settings controller) and never
      // triggers an identity refresh or a reconnection.
      final platformDenied = status == 403 && await Api.isPlatformDenied(error);
      if (unauthorized && current()) {
        state.value = RealtimeConnectionState.unauthorized;
        if (!platformDenied) {
          unawaited(UserController.instance.getUserProfile(force: true));
        }
      }
    } catch (_) {
      // Existing controllers keep their REST refresh behavior.
    } finally {
      if (identical(_cancel, cancel)) _cancel = null;
      if (current()) {
        final wasConnected = RealtimeStatus.connected;
        RealtimeStatus.connected = false;
        if (!unauthorized) {
          state.value = RealtimeConnectionState.disconnected;
          if (wasConnected) _armSafety();
          if (delayMs == 0) {
            delayMs = RealtimeConfig.reconnectDelayMs(_attempts++, _random);
          }
          _reconnect?.cancel();
          _reconnect = Timer(
            Duration(milliseconds: delayMs),
            () => unawaited(_connect()),
          );
        }
      }
    }
  }

  void _queue(Set<String> resources) {
    _pending.addAll(resources);
    if (_refreshing) return;
    if (_debounce?.isActive == true) {
      if (resources.isEmpty) return;
      _debounce?.cancel();
    }
    _debounce = Timer(
      Duration(
        milliseconds: max(
          100 + _random.nextInt(150),
          2100 -
              (_lastRefresh == null
                  ? 2100
                  : DateTime.now().difference(_lastRefresh!).inMilliseconds),
        ),
      ),
      () => unawaited(_flush()),
    );
  }

  Future<void> _flush() async {
    if (_refreshing || _background || _identity.isEmpty || isClosed) return;
    _refreshing = true;
    _lastRefresh = DateTime.now();
    final generation = _generation;
    bool current() => !isClosed && generation == _generation && !_background;
    try {
      if (_pending.isNotEmpty && current()) {
        final resources = Set<String>.of(_pending);
        _pending.clear();
        // Serial dispatch bounds concurrency; every existing controller retains its session/profile guards.
        if (resources.contains('settings')) {
          await ElectionSettingController.instance.refreshForRealtime();
        }
        if (!current()) return;
        if (resources.contains('user')) {
          final elapsed = _lastProfile == null
              ? 7000
              : DateTime.now().difference(_lastProfile!).inMilliseconds;
          if (elapsed >= 7000) {
            _lastProfile = DateTime.now();
            await UserController.instance.getUserProfile(force: true);
          } else {
            _pending.add('user');
            _debounce?.cancel();
            _debounce = Timer(
              Duration(milliseconds: 7000 - elapsed),
              () => unawaited(_flush()),
            );
          }
        }
        if (!current()) return;
        if (resources.contains('profiles')) {
          await ElectoralProfileController.instance.retry();
        }
        if (!current()) return;
        final settings = ElectionSettingController.instance;
        if (resources.contains('voters') &&
            !settings.attendanceBlocked &&
            settings.currentStage != null) {
          await VoterController.instance.getVoters(
            query: {'q': VoterController.instance.searchController.text.trim()},
            force: true,
          );
        }
        if (!current()) return;
        if (resources.contains('results') &&
            settings.isResultsStage &&
            !settings.attendanceBlocked) {
          await VoitingController.instance.getVoting(fresh: true);
        }
        if (!current()) return;
        if (resources.contains('polls')) {
          await PollController.instance.getActivePoll(fresh: true);
        }
        if (!current()) return;
        if (resources.contains('notifications')) {
          await NotificationController.instance.getNotifications(fresh: true);
        }
      }
    } finally {
      _refreshing = false;
      if (_pending.isNotEmpty &&
          !isClosed &&
          !_background &&
          _identity.isNotEmpty &&
          _debounce?.isActive != true) {
        _queue({});
      }
    }
  }

  @override
  void onClose() {
    _stop();
    _safety?.cancel();
    for (final worker in _workers) {
      worker.dispose();
    }
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }
}

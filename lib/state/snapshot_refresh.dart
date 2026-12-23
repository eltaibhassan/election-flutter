import 'dart:async';
import 'dart:convert';
import 'dart:collection';

import 'package:election/api.dart';
import 'package:election/api_error.dart';
import 'package:get/get.dart';

/// Loading/error metadata only. Controllers remain the sole owners of snapshots.
class SnapshotRefresh {
  final loading = false.obs;
  final refreshing = false.obs;
  final error = RxnString();
  final backgroundError = RxnString();
  bool loaded = false;
  String? _context;
  static final staleCount = 0.obs;
  static final _stale = <SnapshotRefresh>{};

  bool selectContext(String context) {
    final changed = _context != null && _context != context;
    if (changed) reset();
    _context = context;
    return changed;
  }

  void begin({bool hasData = false}) {
    loading.value = !loaded && !hasData;
    refreshing.value = true;
    error.value = null;
  }

  void succeed() {
    loaded = true;
    error.value = null;
    backgroundError.value = null;
    _stale.remove(this);
    staleCount.value = _stale.length;
  }

  bool fail(ApiException failure, {bool hasData = false}) {
    final retain = (loaded || hasData) && isTransientReadFailure(failure);
    if (retain) {
      error.value = null;
      backgroundError.value = failure.message;
      _stale.add(this);
    } else {
      loaded = false;
      error.value = failure.message;
      backgroundError.value = null;
      _stale.remove(this);
    }
    staleCount.value = _stale.length;
    return retain;
  }

  void finish() {
    loading.value = false;
    refreshing.value = false;
  }

  void reset() {
    loaded = false;
    _context = null;
    error.value = null;
    backgroundError.value = null;
    _stale.remove(this);
    staleCount.value = _stale.length;
    finish();
  }
}

bool isTransientReadFailure(ApiException failure) =>
    failure.kind == ApiErrorKind.network ||
    failure.kind == ApiErrorKind.rateLimited ||
    failure.kind == ApiErrorKind.server;

String readQueryKey(Map<String, dynamic>? query) =>
    jsonEncode(SplayTreeMap<String, dynamic>.from(query ?? const {}));

/// Same-context reads coalesce; events/writes can reserve one trailing fresh read.
class ReadRequests {
  Future<bool>? _pending;
  Future<bool>? _trailing;
  String? _key;
  int _generation = 0;

  Future<bool> run(
    String key,
    Future<bool> Function() load, {
    bool fresh = false,
  }) {
    if (_pending != null && key == _key) {
      if (!fresh) return _pending!;
      final generation = _generation;
      return _trailing ??= _pending!.then((_) {
        if (generation != _generation) return false;
        _trailing = null;
        return run(key, load);
      });
    }
    _key = key;
    late final Future<bool> request;
    request = load().whenComplete(() {
      if (identical(_pending, request)) _pending = null;
    });
    _pending = request;
    return request;
  }

  void reset() {
    _generation++;
    _pending = null;
    _trailing = null;
    _key = null;
  }
}

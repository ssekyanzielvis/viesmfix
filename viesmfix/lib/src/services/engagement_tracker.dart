import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import 'api/backend_api_service.dart';

/// Batched, retrying, idempotent engagement event delivery.
///
/// - Each event carries a client-generated idempotency key; the server drops duplicates,
///   so retries cannot inflate statistics.
/// - Events are queued (and persisted) and flushed in batches; failures back off with a
///   bounded number of attempts, after which events are dropped rather than retried forever.
/// - Only meaningful product events should be tracked (not every tap).
class EngagementTracker {
  EngagementTracker._();
  static final EngagementTracker instance = EngagementTracker._();

  static const _prefsKey = 'engagement_event_queue_v1';
  static const _maxQueue = 500;
  static const _batchSize = 50;
  static const _maxAttempts = 5;
  static const _appVersion = String.fromEnvironment('APP_VERSION', defaultValue: 'unknown');

  final List<Map<String, dynamic>> _queue = [];
  final Random _rng = Random.secure();
  Timer? _timer;
  bool _flushing = false;
  bool _loaded = false;
  int _failures = 0;

  String get platform => kIsWeb ? 'web' : Platform.operatingSystem;

  String newSessionId() => _key();

  String _key() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${_rng.nextInt(1 << 32).toRadixString(36)}-${_rng.nextInt(1 << 32).toRadixString(36)}';

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null) {
        final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
        _queue.insertAll(0, list);
      }
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(_queue));
    } catch (_) {}
  }

  /// Queue an event. Never throws and never blocks the UI.
  Future<void> track(
    String eventType, {
    int? movieId,
    String? externalId,
    String contentType = 'movie',
    String? sessionId,
    int? positionSeconds,
    int? watchedSeconds,
    Map<String, dynamic>? metadata,
  }) async {
    await _load();
    if (_queue.length >= _maxQueue) _queue.removeAt(0);
    _queue.add({
      'idempotency_key': _key(),
      'event_type': eventType,
      if (movieId != null) 'movie_id': movieId,
      if (externalId != null) 'content_external_id': externalId,
      'content_type': contentType,
      if (sessionId != null) 'session_id': sessionId,
      if (positionSeconds != null) 'position_seconds': positionSeconds,
      if (watchedSeconds != null) 'watched_seconds': watchedSeconds,
      'platform': platform,
      'app_version': _appVersion,
      'metadata': metadata ?? <String, dynamic>{},
      '_attempts': 0,
    });
    _schedule(const Duration(seconds: 5));
    if (_queue.length >= _batchSize) unawaited(flush());
  }

  void _schedule(Duration d) {
    _timer?.cancel();
    _timer = Timer(d, () => flush());
  }

  Future<void> flush() async {
    await _load();
    if (_flushing || _queue.isEmpty) return;
    _flushing = true;
    try {
      while (_queue.isNotEmpty) {
        final batch = _queue.take(_batchSize).toList();
        final payload = batch.map((e) => Map<String, dynamic>.from(e)..remove('_attempts')).toList();
        final result = await BackendApiService.instance.postEngagementEvents(payload);
        if (result == EventDelivery.ok) {
          _queue.removeRange(0, batch.length);
          _failures = 0;
        } else if (result == EventDelivery.rejected) {
          // Server says the batch is invalid or the user is signed out: drop to avoid loops.
          _queue.removeRange(0, batch.length);
        } else {
          _failures++;
          for (final e in batch) {
            e['_attempts'] = (e['_attempts'] as int) + 1;
          }
          _queue.removeWhere((e) => (e['_attempts'] as int) >= _maxAttempts);
          final delay = Duration(seconds: min(300, 5 * (1 << min(_failures, 6))));
          _schedule(delay);
          break;
        }
      }
    } finally {
      _flushing = false;
      await _persist();
    }
  }
}

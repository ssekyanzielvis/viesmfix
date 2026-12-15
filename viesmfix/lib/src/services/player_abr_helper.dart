import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'api/backend_api_service.dart';

/// Native Android bridge for Picture-in-Picture, Keep-Screen-On Wake Lock, and Cast picker.
class NativePlayerControls {
  NativePlayerControls._();

  static const MethodChannel _channel = MethodChannel('com.viesmfix/player_native');

  static Future<bool> enterPip() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('enterPip');
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setWakeLock(bool enabled) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('setWakeLock', {'enabled': enabled});
    } catch (_) {}
  }

  static Future<bool> openCastSettings() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('openCastSettings');
      return ok == true;
    } catch (_) {
      return false;
    }
  }
}

/// Adaptive Bitrate Streaming (ABR) network throughput estimator & quality selector.
class AdaptiveBitrateEngine {
  static const List<String> qualityLadder = ['360p', '480p', '720p', '1080p', '4K'];

  /// Probes live connection throughput in Mbps and selects the best available rendition.
  static Future<({double? mbps, String quality})> pickAutoQuality({
    required List<String> availableQualities,
  }) async {
    final mbps = await BackendApiService.instance.measureConnectionMbps();
    final target = qualityForMbps(mbps);
    final resolved = clampToAvailable(target, availableQualities);
    return (mbps: mbps, quality: resolved);
  }

  static String qualityForMbps(double? mbps) {
    if (mbps == null) return '720p';
    if (mbps < 1.2) return '360p';
    if (mbps < 2.5) return '480p';
    if (mbps < 5.5) return '720p';
    if (mbps < 14.0) return '1080p';
    return '4K';
  }

  static String clampToAvailable(String desired, List<String> available) {
    final concrete = available.where((q) => q.toLowerCase() != 'auto').toList();
    if (concrete.isEmpty) return desired;
    if (concrete.contains(desired)) return desired;
    final desiredIdx = qualityLadder.indexOf(desired);
    if (desiredIdx < 0) return concrete.last;
    for (int i = desiredIdx; i >= 0; i--) {
      if (concrete.contains(qualityLadder[i])) return qualityLadder[i];
    }
    return concrete.first;
  }

  /// Steps quality down one rung when repeated buffering stalls occur in Auto ABR mode.
  static String stepDown(String currentQuality, List<String> available) {
    final concrete = available.where((q) => q.toLowerCase() != 'auto').toList();
    final idx = qualityLadder.indexOf(currentQuality);
    if (idx <= 0) return clampToAvailable('360p', concrete);
    for (int i = idx - 1; i >= 0; i--) {
      if (concrete.contains(qualityLadder[i])) return qualityLadder[i];
    }
    return currentQuality;
  }
}

/// Downloads and parses WebVTT or SRT subtitle files into a Flutter ClosedCaptionFile.
Future<ClosedCaptionFile?> loadRemoteSubtitleFile(String url) async {
  final clean = url.trim();
  if (clean.isEmpty) return null;
  try {
    final resp = await Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 8),
        responseType: ResponseType.plain,
      ),
    ).get<String>(clean);
    final raw = resp.data ?? '';
    if (raw.trim().isEmpty) return null;
    if (raw.contains('WEBVTT') || clean.toLowerCase().endsWith('.vtt')) {
      return WebVTTCaptionFile(raw);
    }
    return SubRipCaptionFile(raw);
  } catch (_) {
    return null;
  }
}

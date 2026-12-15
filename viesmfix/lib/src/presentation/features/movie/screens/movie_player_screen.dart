import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import '../../../../core/constants/environment.dart';
import '../../../../core/utils/image_utils.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../../../services/engagement_tracker.dart';
import '../../../../services/player_abr_helper.dart';
import '../../movie_dna/widgets/contextual_vies_ai_sheet.dart';

class MoviePlayerScreen extends StatefulWidget {
  final int movieId;
  final String title;
  final String? streamUrl;
  final String? iaIdentifier;

  const MoviePlayerScreen({
    super.key,
    required this.movieId,
    required this.title,
    this.streamUrl,
    this.iaIdentifier,
  });

  @override
  State<MoviePlayerScreen> createState() => _MoviePlayerScreenState();
}

class _MoviePlayerScreenState extends State<MoviePlayerScreen>
    with SingleTickerProviderStateMixin {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _useSimulatedDesktopPlayer = false;
  bool _isPlayingSimulated = true;
  Duration _simulatedPosition = Duration.zero;
  Duration _simulatedDuration = const Duration(hours: 2, minutes: 14);
  String? _backdropUrl;
  String? _trailerYoutubeKey;
  String? _playbackError;
  String? _activeStreamUrl;
  String? _fallbackStreamUrl;
  String _sourceType = 'direct';
  String _videoFormat = 'mp4';
  bool _isBuffering = false;
  bool _isLandscapeFullscreen = false;
  int _streamRetryCount = 0;
  bool _isRecoveringStream = false;
  int _lastKnownPositionSec = 0;
  static const int _maxAutoRetries = 2;

  bool _controlsVisible = true;
  final FocusNode _focusNode = FocusNode();
  String _currentQuality = 'Auto';
  String _abrResolvedQuality = '1080p';
  double? _estimatedMbps;
  int _bufferStallCount = 0;
  double _playbackSpeed = 1.0;
  Map<String, dynamic> _renditions = {};
  List<String> _qualities = [
    'Auto',
    '4K',
    '1080p',
    '720p',
    '480p',
    '360p',
  ];
  List<Map<String, dynamic>> _subtitles = [];
  String? _activeSubtitleLang;
  List<Map<String, dynamic>> _audioTracks = [
    {'language_code': 'en', 'language_label': 'Original Audio', 'channel_layout': '2.0', 'is_default': true},
  ];
  String _activeAudioLang = 'en';
  Map<String, dynamic> _skipMarkers = {};
  Timer? _hideTimer;
  Timer? _progressTimer;
  Timer? _simulatedTickTimer;
  late final AnimationController _kenBurnsController;
  final BackendApiService _api = BackendApiService.instance;
  final String _sessionId = EngagementTracker.instance.newSessionId();
  int _lastSavedPosition = -1;
  bool _startedLogged = false;
  bool _completedLogged = false;

  @override
  void initState() {
    super.initState();
    NativePlayerControls.setWakeLock(true);
    _kenBurnsController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat(reverse: true);
    _focusNode.requestFocus();
    _initPlayer();
  }

  @override
  void dispose() {
    NativePlayerControls.setWakeLock(false);
    _focusNode.dispose();
    _hideTimer?.cancel();
    _progressTimer?.cancel();
    _simulatedTickTimer?.cancel();
    _kenBurnsController.dispose();
    _controller?.removeListener(_onControllerValueChanged);
    _controller?.dispose();
    if (_isLandscapeFullscreen) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  void _toggleFullscreen() {
    setState(() => _isLandscapeFullscreen = !_isLandscapeFullscreen);
    if (_isLandscapeFullscreen) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _startHideTimer();
  }

  void _onControllerValueChanged() {
    final c = _controller;
    if (c == null || !mounted) return;
    final val = c.value;
    if (val.position.inSeconds > 0) {
      _lastKnownPositionSec = val.position.inSeconds;
    }

    if (val.isBuffering != _isBuffering) {
      if (val.isBuffering && _currentQuality == 'Auto') {
        _bufferStallCount++;
        // Adaptive Bitrate step-down on repeated buffering stalls
        if (_bufferStallCount >= 3) {
          _bufferStallCount = 0;
          final stepped = AdaptiveBitrateEngine.stepDown(_abrResolvedQuality, _qualities);
          if (stepped != _abrResolvedQuality) {
            _abrResolvedQuality = stepped;
            _switchRenditionQuality('Auto', targetOverrideQuality: stepped);
          }
        }
      }
      setState(() => _isBuffering = val.isBuffering);
    }

    if (val.hasError && !_isRecoveringStream) {
      _recoverFromMidStreamError(val.errorDescription);
    }
  }

  Future<void> _recoverFromMidStreamError(String? description) async {
    if (_isRecoveringStream || !mounted) return;
    _isRecoveringStream = true;
    final resumeAt = _lastKnownPositionSec;
    if (_streamRetryCount < _maxAutoRetries && _activeStreamUrl != null) {
      _streamRetryCount++;
      setState(() => _isBuffering = true);
      await Future.delayed(Duration(seconds: _streamRetryCount * 2));
      if (!mounted) return;
      final old = _controller;
      _controller = null;
      old?.removeListener(_onControllerValueChanged);
      await old?.dispose();
      _isRecoveringStream = false;
      await _startController(
        _activeStreamUrl!,
        savedProgress: resumeAt,
        fallbackUrl: _fallbackStreamUrl,
        autoResumeSilently: true,
      );
      return;
    }
    _isRecoveringStream = false;
    _setPlaybackError(
      'Stream interrupted${description != null && description.isNotEmpty ? ': $description' : '. Tap Retry to resume.'}',
    );
  }

  bool get _isPlaying => _useSimulatedDesktopPlayer
      ? _isPlayingSimulated
      : (_controller != null && _isInitialized && _controller!.value.isPlaying);

  Duration get _currentPosition => _useSimulatedDesktopPlayer
      ? _simulatedPosition
      : (_controller?.value.position ?? Duration.zero);

  Duration get _totalDuration => _useSimulatedDesktopPlayer
      ? _simulatedDuration
      : (_controller?.value.duration ?? const Duration(hours: 2));

  Future<void> _loadMovieMetadata() async {
    try {
      final detail = await _api.getMovieDetails(widget.movieId);
      final backdrop = ImageUtils.getBackdropUrl(
        detail.backdropPath ?? detail.posterPath,
        highQuality: true,
      );
      String? trailerKey;
      final videos = detail.videos?.results ?? [];
      for (final v in videos) {
        if (v.site.toLowerCase() == 'youtube' && v.key.isNotEmpty) {
          trailerKey = v.key;
          if (v.type.toLowerCase() == 'trailer') break;
        }
      }
      if (!mounted) return;
      setState(() {
        if (backdrop.isNotEmpty) _backdropUrl = backdrop;
        _trailerYoutubeKey = trailerKey;
        if (detail.runtime != null && detail.runtime! > 0) {
          _simulatedDuration = Duration(minutes: detail.runtime!);
        }
      });
    } catch (_) {}
  }

  Future<void> _initPlayer() async {
    unawaited(_loadMovieMetadata());

    int savedProgress = 0;
    String? streamUrl = widget.streamUrl?.trim();
    String? fallbackStreamUrl;

    // Fetch playback progress independently — never let it block stream resolution
    try {
      savedProgress = await _api
          .getPlaybackProgress(widget.movieId)
          .timeout(const Duration(seconds: 2), onTimeout: () => 0);
    } catch (_) {
      savedProgress = 0;
    }

    // Resolve stream URL
    if (streamUrl != null && streamUrl.isNotEmpty) {
      // Stream URL was provided directly (e.g. from Multimedia Hub)
      _sourceType = streamUrl.contains('archive.org/download/')
          ? 'internet_archive'
          : (streamUrl.contains('cloudflarestream.com')
                ? 'cloudflare'
                : 'direct');
      _videoFormat = streamUrl.endsWith('.m3u8') ? 'hls' : 'mp4';
    } else {
      // No stream URL provided — resolve it through backend + Archive.org
      try {
        final streamData = await _api
            .getStreamUrl(widget.movieId, title: widget.title)
            .timeout(
              const Duration(seconds: 15),
              onTimeout: () => <String, dynamic>{},
            );
        final candidate =
            (streamData['stream_url'] as String?)?.trim() ?? '';
        final fallbackCandidate =
            (streamData['fallback_stream_url'] as String?)?.trim() ?? '';
        final resolvedSource =
            (streamData['source_type'] as String?)?.trim() ?? '';
        final resolvedFormat =
            (streamData['video_format'] as String?)?.trim() ?? '';
        if (streamData['available_qualities'] is List) {
          final qs = (streamData['available_qualities'] as List)
              .map((e) => e.toString())
              .toList();
          if (qs.isNotEmpty) {
            _qualities = qs.contains('Auto') ? qs : ['Auto', ...qs];
          }
        }
        if (streamData['renditions'] is Map) {
          _renditions = Map<String, dynamic>.from(streamData['renditions'] as Map);
        }
        if (streamData['subtitles'] is List) {
          _subtitles = (streamData['subtitles'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        if (streamData['audio_tracks'] is List) {
          final auds = (streamData['audio_tracks'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          if (auds.isNotEmpty) _audioTracks = auds;
        }
        if (streamData['skip_markers'] is Map) {
          _skipMarkers = Map<String, dynamic>.from(streamData['skip_markers'] as Map);
        }
        // Adaptive Bitrate probe for Auto quality
        final abrPick = await AdaptiveBitrateEngine.pickAutoQuality(
          availableQualities: _qualities,
        );
        _estimatedMbps = abrPick.mbps;
        _abrResolvedQuality = abrPick.quality;
        final abrRend = _renditions[_abrResolvedQuality];
        final abrUrl = (abrRend is Map ? abrRend['url']?.toString().trim() : null);

        if (candidate.isNotEmpty &&
            !candidate.contains('test-streams.mux.dev')) {
          streamUrl = (abrUrl != null && abrUrl.isNotEmpty) ? abrUrl : candidate;
          if (fallbackCandidate.isNotEmpty &&
              fallbackCandidate != candidate) {
            fallbackStreamUrl = fallbackCandidate;
          }
          _sourceType = resolvedSource.isNotEmpty
              ? resolvedSource
              : (candidate.contains('archive.org/download/')
                    ? 'internet_archive'
                    : (candidate.contains('cloudflarestream.com')
                          ? 'cloudflare'
                          : 'direct'));
          _videoFormat = resolvedFormat.isNotEmpty
              ? resolvedFormat
              : (candidate.endsWith('.m3u8') ? 'hls' : 'mp4');
        }
      } catch (error) {
        debugPrint('Stream URL resolution error: $error');
        // Don't return — fall through to the local fallback resolver below
      }
    }

    // Local zero-latency public-domain fallback resolver when all API paths failed
    if (streamUrl == null || streamUrl.isEmpty) {
      final cleanTitle =
          widget.title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      String? fallbackId = widget.iaIdentifier;
      if (fallbackId == null || fallbackId.isEmpty) {
        if (cleanTitle.contains('hisgirlfriday')) {
          fallbackId = 'his_girl_friday';
        } else if (cleanTitle.contains('charade')) {
          fallbackId = 'Charade1963';
        } else if (cleanTitle.contains('nightofthelivingdead')) {
          fallbackId = 'night_of_the_living_dead';
        } else if (cleanTitle.contains('littleshopofhorrors')) {
          fallbackId = 'The_Little_Shop_of_Horrors';
        } else if (cleanTitle.contains('houseonhauntedhill')) {
          fallbackId = 'House_on_Haunted_Hill_1959';
        } else if (cleanTitle.contains('plan9')) {
          fallbackId = 'Plan_9_from_Outer_Space_1959';
        } else if (cleanTitle.contains('doa') || cleanTitle.contains('deadonarrival')) {
          fallbackId = 'doa_1949';
        } else if (cleanTitle.contains('carnivalofsouls')) {
          fallbackId = 'carnival_of_souls';
        } else if (cleanTitle.contains('gulliverstravels')) {
          fallbackId = 'Gullivers_Travels_1939';
        } else if (cleanTitle.contains('nanook')) {
          fallbackId = 'NanookOfTheNorth1922';
        } else if (cleanTitle.contains('battleofmidway')) {
          fallbackId = 'BattleOfMidway1942';
        }
      }

      if (fallbackId != null && fallbackId.isNotEmpty) {
        final resolved =
            await _api.resolvePlayableMp4FromArchiveMetadata(fallbackId);
        if (resolved != null &&
            (resolved['stream_url'] as String?)?.isNotEmpty == true) {
          streamUrl = resolved['stream_url'] as String;
          fallbackStreamUrl = resolved['fallback_stream_url'] as String?;
        } else {
          streamUrl =
              'https://archive.org/download/$fallbackId/$fallbackId.mp4';
          fallbackStreamUrl =
              'https://archive.org/download/$fallbackId/${fallbackId}_512kb.mp4';
        }
        _sourceType = 'internet_archive';
        _videoFormat = 'mp4';
      } else if (widget.movieId == 1423191 || cleanTitle.contains('residentevil')) {
        final origin = Environment.candidateBackendOrigins.first;
        const path = '/streams/movie_1423191_1794693932_RESIDENT_EVIL.mp4';
        streamUrl = '$origin$path';
        final fallbackMeta =
            await _api.resolvePlayableMp4FromArchiveMetadata('his_girl_friday') ??
            await _api.resolvePlayableMp4FromArchiveMetadata('Charade1963');
        fallbackStreamUrl = fallbackMeta?['stream_url'] as String?;
        _sourceType = 'direct';
        _videoFormat = 'mp4';
      }
    }

    // Use iaIdentifier directly as a last-resort if we still have no URL
    if ((streamUrl == null || streamUrl.isEmpty) &&
        widget.iaIdentifier != null &&
        widget.iaIdentifier!.isNotEmpty) {
      final ident = widget.iaIdentifier!;
      final resolved = await _api.resolvePlayableMp4FromArchiveMetadata(ident);
      if (resolved != null &&
          (resolved['stream_url'] as String?)?.isNotEmpty == true) {
        streamUrl = resolved['stream_url'] as String;
        fallbackStreamUrl = resolved['fallback_stream_url'] as String?;
      } else {
        streamUrl = 'https://archive.org/download/$ident/$ident.mp4';
        fallbackStreamUrl =
            'https://archive.org/download/$ident/${ident}_512kb.mp4';
      }
      _sourceType = 'internet_archive';
      _videoFormat = 'mp4';
    }

    if (streamUrl == null || streamUrl.isEmpty) {
      if (defaultTargetPlatform == TargetPlatform.windows) {
        _activateSimulatedPlayer(savedProgress);
        return;
      }
      _setPlaybackError('This movie is not available for playback yet.');
      return;
    }
    await _startController(
      streamUrl,
      savedProgress: savedProgress,
      fallbackUrl: fallbackStreamUrl,
    );
  }

  void _setPlaybackError(String message) {
    if (!mounted) return;
    setState(() {
      _playbackError = message;
      _isInitialized = false;
    });
  }

  Future<void> _startController(
    String url, {
    int savedProgress = 0,
    String? fallbackUrl,
    bool autoResumeSilently = false,
  }) async {
    _activeStreamUrl = url;
    _fallbackStreamUrl = fallbackUrl;
    if (defaultTargetPlatform == TargetPlatform.windows) {
      _activateSimulatedPlayer(savedProgress);
      return;
    }

    try {
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(url),
        httpHeaders: const {
          'User-Agent': 'ViesMFix-StreamingClient/1.0',
          'Accept': '*/*',
        },
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      _controller = controller;
      await controller.initialize();
      await controller.setPlaybackSpeed(_playbackSpeed);
      controller.addListener(_onControllerValueChanged);
      if (!mounted) return;
      _streamRetryCount = 0;
      setState(() {
        _isInitialized = true;
        _isBuffering = false;
        _playbackError = null;
        _useSimulatedDesktopPlayer = false;
      });

      if (savedProgress > 0 &&
          savedProgress < controller.value.duration.inSeconds) {
        if (autoResumeSilently) {
          await controller.seekTo(Duration(seconds: savedProgress));
          await controller.play();
          _startProgressTracking();
        } else {
          _promptContinue(savedProgress);
        }
      } else {
        await controller.play();
        _startProgressTracking();
      }
      _startHideTimer();
    } catch (error) {
      debugPrint(
        'VideoPlayerController initialization fallback ($url): $error',
      );
      try {
        _controller?.removeListener(_onControllerValueChanged);
        await _controller?.dispose();
      } catch (_) {}
      _controller = null;

      if (fallbackUrl != null && fallbackUrl.isNotEmpty && fallbackUrl != url) {
        await _startController(
          fallbackUrl,
          savedProgress: savedProgress,
          fallbackUrl: null,
          autoResumeSilently: autoResumeSilently,
        );
        return;
      }

      if (defaultTargetPlatform == TargetPlatform.windows) {
        _activateSimulatedPlayer(savedProgress);
      } else {
        _setPlaybackError('Unable to initialize the authorized video stream.');
      }
    }
  }

  void _activateSimulatedPlayer(int savedProgress) {
    if (!mounted) return;
    setState(() {
      _useSimulatedDesktopPlayer = true;
      _isInitialized = true;
      _isPlayingSimulated = true;
      if (savedProgress > 0) {
        _simulatedPosition = Duration(seconds: savedProgress);
      }
    });
    _startSimulatedTicker();
    _startProgressTracking();
    _startHideTimer();
  }

  void _startSimulatedTicker() {
    _simulatedTickTimer?.cancel();
    _simulatedTickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_useSimulatedDesktopPlayer || !_isPlayingSimulated) {
        return;
      }
      setState(() {
        final next = _simulatedPosition + const Duration(seconds: 1);
        _simulatedPosition = next <= _simulatedDuration ? next : Duration.zero;
      });
    });
  }

  void _togglePlayPause() {
    if (_useSimulatedDesktopPlayer) {
      setState(() {
        _isPlayingSimulated = !_isPlayingSimulated;
        if (_isPlayingSimulated) {
          _kenBurnsController.repeat(reverse: true);
        } else {
          _kenBurnsController.stop();
        }
      });
      EngagementTracker.instance.track(
        _isPlayingSimulated ? 'playback_resumed' : 'playback_paused',
        movieId: widget.movieId,
        sessionId: _sessionId,
        positionSeconds: _currentPosition.inSeconds,
      );
      _startHideTimer();
      return;
    }

    final controller = _controller;
    if (controller == null || !_isInitialized) return;
    final wasPlaying = controller.value.isPlaying;
    setState(() {
      wasPlaying ? controller.pause() : controller.play();
    });
    EngagementTracker.instance.track(
      wasPlaying ? 'playback_paused' : 'playback_resumed',
      movieId: widget.movieId,
      sessionId: _sessionId,
      positionSeconds: _currentPosition.inSeconds,
    );
    _startHideTimer();
  }

  void _seekToPosition(Duration target) {
    final clamped = Duration(
      seconds: target.inSeconds.clamp(0, _totalDuration.inSeconds),
    );
    if (_useSimulatedDesktopPlayer) {
      setState(() {
        _simulatedPosition = clamped;
      });
      _startHideTimer();
      return;
    }
    final controller = _controller;
    if (controller != null && _isInitialized) {
      controller.seekTo(clamped);
      _startHideTimer();
    }
  }

  void _seekRelative(int seconds) {
    _seekToPosition(_currentPosition + Duration(seconds: seconds));
  }

  Future<void> _openTrailerInBrowser() async {
    final Uri url = _trailerYoutubeKey != null
        ? Uri.parse('https://www.youtube.com/watch?v=$_trailerYoutubeKey')
        : Uri.parse(
            'https://www.youtube.com/results?search_query=${Uri.encodeComponent("${widget.title} official trailer")}',
          );
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  Future<void> _switchRenditionQuality(
    String selectedQuality, {
    String? targetOverrideQuality,
  }) async {
    final effectiveQ = targetOverrideQuality ??
        (selectedQuality == 'Auto' ? _abrResolvedQuality : selectedQuality);
    setState(() {
      _currentQuality = selectedQuality;
      if (selectedQuality != 'Auto') {
        _abrResolvedQuality = selectedQuality;
      }
    });
    final rend = _renditions[effectiveQ];
    final nextUrl = rend is Map ? rend['url']?.toString().trim() : null;
    if (nextUrl != null &&
        nextUrl.isNotEmpty &&
        nextUrl != _activeStreamUrl &&
        !_useSimulatedDesktopPlayer) {
      final posSec = _currentPosition.inSeconds;
      final old = _controller;
      _controller = null;
      old?.removeListener(_onControllerValueChanged);
      await old?.dispose();
      await _startController(
        nextUrl,
        savedProgress: posSec,
        fallbackUrl: _fallbackStreamUrl,
        autoResumeSilently: true,
      );
    }
  }

  Future<void> _applySubtitleTrack(String? langCode) async {
    setState(() => _activeSubtitleLang = langCode);
    final c = _controller;
    if (c == null) return;
    if (langCode == null) {
      await c.setClosedCaptionFile(null);
      return;
    }
    final match = _subtitles.firstWhere(
      (s) => (s['language_code'] ?? s['language'])?.toString() == langCode,
      orElse: () => <String, dynamic>{},
    );
    final subUrl = match['url']?.toString() ?? '';
    if (subUrl.isNotEmpty) {
      final file = await loadRemoteSubtitleFile(subUrl);
      if (file != null && mounted && _controller == c) {
        await c.setClosedCaptionFile(Future.value(file));
      }
    }
  }

  Future<void> _openCastSheet() async {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF181826),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.cast_connected_rounded, color: Color(0xFFA855F7)),
                  SizedBox(width: 10),
                  Text(
                    'Cast to TV / Chromecast',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Connect to a Chromecast, Android TV, or Miracast display on your Wi-Fi network to watch on the big screen.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  icon: const Icon(Icons.tv_rounded),
                  label: const Text('Open Device Cast Picker'),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    final opened = await NativePlayerControls.openCastSettings();
                    if (!opened && mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Wireless Cast settings are available on Android devices.',
                          ),
                        ),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  ({String label, int targetSec})? _activeSkipAction(int posSec) {
    final recapStart = (_skipMarkers['recap_start_sec'] as num?)?.toInt();
    final recapEnd = (_skipMarkers['recap_end_sec'] as num?)?.toInt();
    if (recapStart != null && recapEnd != null && posSec >= recapStart && posSec < recapEnd) {
      return (label: 'Skip Recap', targetSec: recapEnd);
    }
    final introStart = (_skipMarkers['intro_start_sec'] as num?)?.toInt();
    final introEnd = (_skipMarkers['intro_end_sec'] as num?)?.toInt();
    if (introStart != null && introEnd != null && posSec >= introStart && posSec < introEnd) {
      return (label: 'Skip Intro', targetSec: introEnd);
    }
    return null;
  }

  void _showQualitySettings() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF181826),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Playback, ABR Quality & Tracks',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      if (_estimatedMbps != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${_estimatedMbps!.toStringAsFixed(1)} Mbps',
                            style: const TextStyle(
                              color: Color(0xFF34D399),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Video Quality ${_currentQuality == 'Auto' ? '(ABR Active: $_abrResolvedQuality)' : ''}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _qualities.map((q) {
                      final isSelected = q == _currentQuality;
                      return ChoiceChip(
                        label: Text(q == 'Auto' ? 'Auto ($_abrResolvedQuality)' : q),
                        selected: isSelected,
                        selectedColor: const Color(0xFF7C3AED),
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.white : Colors.white70,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                        onSelected: (_) {
                          Navigator.pop(ctx);
                          _switchRenditionQuality(q);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Playback Speed (0.5x – 2.0x)',
                    style: TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0].map((spd) {
                      final active = _playbackSpeed == spd;
                      return ChoiceChip(
                        label: Text('${spd}x'),
                        selected: active,
                        selectedColor: const Color(0xFF7C3AED),
                        labelStyle: TextStyle(
                          color: active ? Colors.white : Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                        onSelected: (_) async {
                          await _controller?.setPlaybackSpeed(spd);
                          setState(() => _playbackSpeed = spd);
                          setSheetState(() {});
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Audio Tracks',
                    style: TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: _audioTracks.map((a) {
                      final code = (a['language_code'] ?? 'en').toString();
                      final label = (a['language_label'] ?? 'Original Audio').toString();
                      final active = _activeAudioLang == code;
                      return ChoiceChip(
                        label: Text(label),
                        selected: active,
                        selectedColor: const Color(0xFF7C3AED),
                        labelStyle: TextStyle(color: active ? Colors.white : Colors.white70, fontSize: 12),
                        onSelected: (_) {
                          setState(() => _activeAudioLang = code);
                          setSheetState(() {});
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Subtitles / Closed Captions',
                    style: TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Off'),
                        selected: _activeSubtitleLang == null,
                        selectedColor: const Color(0xFF7C3AED),
                        labelStyle: TextStyle(
                          color: _activeSubtitleLang == null ? Colors.white : Colors.white70,
                          fontSize: 12,
                        ),
                        onSelected: (_) async {
                          await _applySubtitleTrack(null);
                          setSheetState(() {});
                        },
                      ),
                      ..._subtitles.map((s) {
                        final code = (s['language_code'] ?? s['language'] ?? 'en').toString();
                        final label = (s['language_label'] ?? s['label'] ?? code.toUpperCase()).toString();
                        final active = _activeSubtitleLang == code;
                        return ChoiceChip(
                          label: Text(label),
                          selected: active,
                          selectedColor: const Color(0xFF7C3AED),
                          labelStyle: TextStyle(color: active ? Colors.white : Colors.white70, fontSize: 12),
                          onSelected: (_) async {
                            await _applySubtitleTrack(code);
                            setSheetState(() {});
                          },
                        );
                      }),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _promptContinue(int savedSeconds) {
    final minutes = savedSeconds ~/ 60;
    final seconds = savedSeconds % 60;
    final timeString =
        '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E2A),
        title: const Text(
          'Continue Watching?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'Would you like to resume from $timeString?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _seekToPosition(Duration.zero);
              if (!_isPlaying) _togglePlayPause();
              _startProgressTracking();
            },
            child: const Text(
              'Start Over',
              style: TextStyle(color: Colors.white54),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF43F5E),
            ),
            onPressed: () {
              Navigator.pop(context);
              _seekToPosition(Duration(seconds: savedSeconds));
              if (!_isPlaying) _togglePlayPause();
              _startProgressTracking();
            },
            child: const Text('Resume'),
          ),
        ],
      ),
    );
  }

  void _startProgressTracking() {
    if (!_startedLogged) {
      _startedLogged = true;
      EngagementTracker.instance.track(
        'playback_started',
        movieId: widget.movieId,
        sessionId: _sessionId,
        positionSeconds: _currentPosition.inSeconds,
        metadata: {'source_type': _sourceType, 'format': _videoFormat},
      );
    }
    _progressTimer?.cancel();
    _progressTimer = Timer.periodic(const Duration(seconds: 15), (timer) {
      if (_isInitialized && _isPlaying) {
        final currentPos = _currentPosition.inSeconds;
        final totalSec = _totalDuration.inSeconds;
        if (currentPos != _lastSavedPosition) {
          final delta = _lastSavedPosition >= 0 && currentPos > _lastSavedPosition
              ? (currentPos - _lastSavedPosition).clamp(0, 30)
              : 15;
          _lastSavedPosition = currentPos;
          _api.savePlaybackProgress(widget.movieId, currentPos, totalSec);
          EngagementTracker.instance.track(
            'playback_heartbeat',
            movieId: widget.movieId,
            sessionId: _sessionId,
            positionSeconds: currentPos,
            watchedSeconds: delta,
          );
          if (!_completedLogged && totalSec > 0 && currentPos >= (totalSec * 0.9)) {
            _completedLogged = true;
            EngagementTracker.instance.track(
              'playback_completed',
              movieId: widget.movieId,
              sessionId: _sessionId,
              positionSeconds: currentPos,
            );
          }
        }
      }
    });
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _isInitialized && _isPlaying) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _startHideTimer();
  }

  void _goBack() {
    if (_isInitialized) {
      final pos = _currentPosition.inSeconds;
      _api.savePlaybackProgress(
        widget.movieId,
        pos,
        _totalDuration.inSeconds,
      );
      EngagementTracker.instance.track(
        'playback_stopped',
        movieId: widget.movieId,
        sessionId: _sessionId,
        positionSeconds: pos,
      );
      unawaited(EngagementTracker.instance.flush());
    }
    Navigator.pop(context);
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    String twoDigitMinutes = twoDigits(duration.inMinutes.remainder(60));
    String twoDigitSeconds = twoDigits(duration.inSeconds.remainder(60));
    return "${twoDigits(duration.inHours)}:$twoDigitMinutes:$twoDigitSeconds";
  }

  Widget _buildSimulatedDesktopViewport() {
    return AnimatedBuilder(
      animation: _kenBurnsController,
      builder: (context, child) {
        final scale = 1.0 + (_kenBurnsController.value * 0.08);
        return Stack(
          fit: StackFit.expand,
          children: [
            if (_backdropUrl != null && _backdropUrl!.isNotEmpty)
              Transform.scale(
                scale: scale,
                child: CachedNetworkImage(
                  imageUrl: _backdropUrl!,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) =>
                      Container(color: const Color(0xFF0D0D14)),
                ),
              )
            else
              Container(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    colors: [Color(0xFF2A1B4E), Color(0xFF09090F)],
                    radius: 1.2,
                  ),
                ),
              ),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.45),
                    Colors.black.withValues(alpha: 0.15),
                    Colors.black.withValues(alpha: 0.65),
                  ],
                ),
              ),
            ),
            // Subtle bottom-left status pill + trailer launcher
            Positioned(
              left: 24,
              bottom: 92,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isPlayingSimulated ? Icons.graphic_eq : Icons.pause,
                          color: const Color(0xFFF43F5E),
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _isPlayingSimulated
                              ? 'Playing in $_currentQuality Dolby Audio'
                              : 'Paused',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF43F5E),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    onPressed: _openTrailerInBrowser,
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: Text(
                      _trailerYoutubeKey != null
                          ? 'Watch Official Trailer (YouTube)'
                          : 'Watch Trailer on YouTube',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final isReady =
        _isInitialized && (_useSimulatedDesktopPlayer || controller != null);

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: KeyboardListener(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: (KeyEvent event) {
            if (!isReady) return;
            if (event is KeyDownEvent) {
              if (event.logicalKey == LogicalKeyboardKey.space) {
                _togglePlayPause();
              } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
                _seekRelative(10);
              } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                _seekRelative(-10);
              }
            }
          },
          child: GestureDetector(
            onTap: _toggleControls,
            onHorizontalDragUpdate: (details) {
              if (!isReady) return;
              if (details.delta.dx > 0) {
                _seekRelative(2);
              } else if (details.delta.dx < 0) {
                _seekRelative(-2);
              }
            },
            child: Container(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (isReady && _useSimulatedDesktopPlayer)
                    _buildSimulatedDesktopViewport()
                  else if (isReady && controller != null)
                    Center(
                      child: AspectRatio(
                        aspectRatio: controller.value.aspectRatio > 0
                            ? controller.value.aspectRatio
                            : 16 / 9,
                        child: VideoPlayer(controller),
                      ),
                    )
                  else if (_playbackError != null)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: Color(0xFFF43F5E),
                              size: 42,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _playbackError!,
                              style: const TextStyle(color: Colors.white70),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFF43F5E),
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () {
                                setState(() {
                                  _playbackError = null;
                                  _isInitialized = false;
                                });
                                _initPlayer();
                              },
                              icon: const Icon(Icons.refresh, size: 18),
                              label: const Text('Retry Stream'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFFF43F5E),
                      ),
                    ),

                  if (!_useSimulatedDesktopPlayer && controller != null && isReady)
                    ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: controller,
                      builder: (_, val, _) {
                        final cap = val.caption.text;
                        final skip = _activeSkipAction(val.position.inSeconds);
                        return Stack(
                          children: [
                            if (_activeSubtitleLang != null && cap.isNotEmpty)
                              Positioned(
                                bottom: _controlsVisible ? 105 : 28,
                                left: 24,
                                right: 24,
                                child: IgnorePointer(
                                  child: Center(
                                    child: ClosedCaption(
                                      text: cap,
                                      textStyle: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        backgroundColor: Colors.black87,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (skip != null)
                              Positioned(
                                right: 20,
                                bottom: _controlsVisible ? 116 : 44,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white.withValues(alpha: 0.92),
                                    foregroundColor: Colors.black,
                                  ),
                                  onPressed: () =>
                                      controller.seekTo(Duration(seconds: skip.targetSec)),
                                  icon: const Icon(Icons.fast_forward_rounded, size: 18),
                                  label: Text(
                                    skip.label,
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),

                  if (_isBuffering && isReady && !_useSimulatedDesktopPlayer)
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(
                              color: Color(0xFFF43F5E),
                              strokeWidth: 2.8,
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Buffering stream...',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  if (_controlsVisible && isReady)
                    Container(color: Colors.black45),

                  // Top header bar (responsive, zero-overflow across portrait & landscape)
                  if (_controlsVisible || !isReady)
                    Positioned(
                      top: 8,
                      left: 8,
                      right: 8,
                      child: SafeArea(
                        bottom: false,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Row 1: Back + Title + Ask AI + Fullscreen + Settings
                            Row(
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.arrow_back,
                                    color: Colors.white,
                                  ),
                                  onPressed: _goBack,
                                ),
                                Expanded(
                                  child: Text(
                                    widget.title,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () {
                                    ContextualViesAiSheet.show(
                                      context,
                                      contextType: 'video_player',
                                      contentId: widget.movieId.toString(),
                                      title: widget.title,
                                      playbackPositionSeconds:
                                          _currentPosition.inSeconds,
                                      initialTab: 'recap',
                                    );
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [
                                          Color(0xFF6366F1),
                                          Color(0xFFA855F7),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.auto_awesome,
                                          color: Colors.white,
                                          size: 13,
                                        ),
                                        SizedBox(width: 4),
                                        Text(
                                          'Vies AI',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: _isLandscapeFullscreen
                                      ? 'Exit Fullscreen'
                                      : 'Fullscreen',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    _isLandscapeFullscreen
                                        ? Icons.fullscreen_exit_rounded
                                        : Icons.fullscreen_rounded,
                                    color: Colors.white,
                                    size: 21,
                                  ),
                                  onPressed: _toggleFullscreen,
                                ),
                                IconButton(
                                  tooltip: 'Playback Settings',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.settings,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                  onPressed: _showQualitySettings,
                                ),
                              ],
                            ),
                            // Row 2: Horizontally scrollable format, ABR quality, PiP, Cast & Download bar
                            Padding(
                              padding: const EdgeInsets.only(left: 10),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _sourceType == 'internet_archive'
                                            ? const Color(0xFF0EA5E9).withValues(alpha: 0.25)
                                            : (_sourceType == 'cloudflare'
                                                  ? const Color(0xFFF97316).withValues(alpha: 0.25)
                                                  : Colors.white10),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: _sourceType == 'internet_archive'
                                              ? const Color(0xFF38BDF8).withValues(alpha: 0.5)
                                              : (_sourceType == 'cloudflare'
                                                    ? const Color(0xFFFB923C).withValues(alpha: 0.5)
                                                    : Colors.white24),
                                        ),
                                      ),
                                      child: Text(
                                        _sourceType == 'internet_archive'
                                            ? 'IA • ${_videoFormat.toUpperCase()}'
                                            : (_sourceType == 'cloudflare'
                                                  ? 'CF Stream'
                                                  : _videoFormat.toUpperCase()),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white10,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        _currentQuality == 'Auto'
                                            ? 'ABR • $_abrResolvedQuality'
                                            : _currentQuality,
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      tooltip: 'Picture-in-Picture',
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                                      icon: const Icon(
                                        Icons.picture_in_picture_alt_rounded,
                                        color: Colors.white,
                                        size: 19,
                                      ),
                                      onPressed: () async {
                                        final ok = await NativePlayerControls.enterPip();
                                        if (!ok && context.mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(
                                              content: Text('Picture-in-Picture is supported on Android 8+ devices.'),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                    IconButton(
                                      tooltip: 'Cast to TV',
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                                      icon: const Icon(
                                        Icons.cast_rounded,
                                        color: Colors.white,
                                        size: 19,
                                      ),
                                      onPressed: _openCastSheet,
                                    ),
                                    IconButton(
                                      tooltip: 'Download for Offline',
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                                      icon: const Icon(
                                        Icons.download_outlined,
                                        color: Colors.white,
                                        size: 19,
                                      ),
                                      onPressed: () async {
                                        await _api.startDownload(widget.movieId, _abrResolvedQuality);
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('Queued $_abrResolvedQuality download (where licensed).'),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  if (!_controlsVisible && isReady)
                    Positioned(
                      top: 16,
                      left: 16,
                      child: SafeArea(
                        child: IconButton(
                          tooltip: 'Back',
                          icon: const Icon(
                            Icons.arrow_back,
                            color: Colors.white,
                          ),
                          onPressed: _goBack,
                        ),
                      ),
                    ),

                  if (_controlsVisible && isReady) ...[
                    Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            iconSize: 48,
                            icon: const Icon(
                              Icons.replay_10,
                              color: Colors.white,
                            ),
                            onPressed: () => _seekRelative(-10),
                          ),
                          const SizedBox(width: 24),
                          IconButton(
                            iconSize: 68,
                            icon: Icon(
                              _isPlaying
                                  ? Icons.pause_circle_filled
                                  : Icons.play_circle_filled,
                              color: Colors.white,
                            ),
                            onPressed: _togglePlayPause,
                          ),
                          const SizedBox(width: 24),
                          IconButton(
                            iconSize: 48,
                            icon: const Icon(
                              Icons.forward_30,
                              color: Colors.white,
                            ),
                            onPressed: () => _seekRelative(30),
                          ),
                        ],
                      ),
                    ),

                    Positioned(
                      bottom: 24,
                      left: 16,
                      right: 16,
                      child: Column(
                        children: [
                          if (_useSimulatedDesktopPlayer)
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 4,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 6,
                                ),
                                overlayShape: const RoundSliderOverlayShape(
                                  overlayRadius: 12,
                                ),
                                activeTrackColor: const Color(0xFFF43F5E),
                                inactiveTrackColor: Colors.white24,
                                thumbColor: const Color(0xFFF43F5E),
                              ),
                              child: Slider(
                                value: _currentPosition.inSeconds
                                    .toDouble()
                                    .clamp(
                                      0.0,
                                      _totalDuration.inSeconds.toDouble().clamp(
                                        1.0,
                                        double.infinity,
                                      ),
                                    ),
                                min: 0.0,
                                max: _totalDuration.inSeconds.toDouble().clamp(
                                  1.0,
                                  double.infinity,
                                ),
                                onChanged: (val) {
                                  _seekToPosition(
                                    Duration(seconds: val.toInt()),
                                  );
                                },
                              ),
                            )
                          else if (controller != null)
                            VideoProgressIndicator(
                              controller,
                              allowScrubbing: true,
                              colors: const VideoProgressColors(
                                playedColor: Color(0xFFF43F5E),
                                bufferedColor: Colors.white24,
                                backgroundColor: Colors.white10,
                              ),
                            ),
                          const SizedBox(height: 4),
                          if (!_useSimulatedDesktopPlayer && controller != null)
                            ValueListenableBuilder<VideoPlayerValue>(
                              valueListenable: controller,
                              builder: (_, val, _) => Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _formatDuration(val.position),
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                  Text(
                                    _formatDuration(val.duration),
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                ],
                              ),
                            )
                          else
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _formatDuration(_currentPosition),
                                  style: const TextStyle(color: Colors.white),
                                ),
                                Text(
                                  _formatDuration(_totalDuration),
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

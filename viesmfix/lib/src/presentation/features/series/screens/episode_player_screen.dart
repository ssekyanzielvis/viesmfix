import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/themes/colors.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../../../services/player_abr_helper.dart';
import '../../movie_dna/widgets/contextual_vies_ai_sheet.dart';

class EpisodePlayerScreen extends StatefulWidget {
  final int episodeId;
  final int? seriesId;
  final String seriesTitle;
  final String episodeTitle;

  const EpisodePlayerScreen({
    super.key,
    required this.episodeId,
    this.seriesId,
    this.seriesTitle = 'Series',
    this.episodeTitle = 'Episode',
  });

  @override
  State<EpisodePlayerScreen> createState() => _EpisodePlayerScreenState();
}

class _EpisodePlayerScreenState extends State<EpisodePlayerScreen> {
  final BackendApiService _api = BackendApiService.instance;
  VideoPlayerController? _controller;
  Timer? _progressTimer;
  Timer? _autoplayTimer;
  Timer? _controlsHideTimer;

  late int _currentEpisodeId;
  int? _seriesId;
  late String _currentEpisodeTitle;

  bool _loading = true;
  bool _isBuffering = false;
  bool _isRecovering = false;
  int _retryCount = 0;
  int _lastPositionSec = 0;
  String? _lastSkipLabel;
  String? _error;
  bool _showControls = true;
  bool _isLocked = false;
  bool _isLandscape = false;
  bool _autoplayEnabled = true;
  bool _autoplayCancelledForEp = false;
  int? _autoplayCountdown;

  double _playbackSpeed = 1.0;
  String _selectedQuality = 'Auto';
  String _abrResolvedQuality = '1080p';
  double? _estimatedMbps;
  int _bufferStallCount = 0;
  List<String> _availableQualities = ['Auto', '360p', '480p', '720p', '1080p'];
  String _subscriptionTier = 'GOLD';

  List<Map<String, dynamic>> _subtitles = [];
  String? _activeSubtitleLang; // null => Off
  List<Map<String, dynamic>> _audioTracks = [];
  String _activeAudioLang = 'en';

  Map<String, dynamic> _skipMarkers = {};
  Map<String, dynamic>? _previousEpisode;
  Map<String, dynamic>? _nextEpisode;
  Map<String, dynamic>? _episodeMeta;
  Map<String, dynamic>? _seriesDetailCache;

  int _unreportedWatchSeconds = 0;

  @override
  void initState() {
    super.initState();
    NativePlayerControls.setWakeLock(true);
    _currentEpisodeId = widget.episodeId;
    _seriesId = widget.seriesId;
    _currentEpisodeTitle = widget.episodeTitle;
    _initPlayback(episodeId: _currentEpisodeId);
  }

  Future<void> _initPlayback({
    required int episodeId,
    int? overrideResumeSeconds,
  }) async {
    _progressTimer?.cancel();
    _autoplayTimer?.cancel();
    final oldController = _controller;
    _controller = null;
    oldController?.dispose();

    setState(() {
      _loading = true;
      _error = null;
      _currentEpisodeId = episodeId;
      _autoplayCancelledForEp = false;
      _autoplayCountdown = null;
      _unreportedWatchSeconds = 0;
    });

    try {
      final data = await _api.getEpisodePlayback(
        episodeId,
        requestedQuality: _selectedQuality,
      );
      final url = data?['stream_url']?.toString() ?? '';
      if (url.isEmpty) {
        setState(() {
          _error = 'No playable video stream found for this episode.';
          _loading = false;
        });
        return;
      }

      final ep = data?['episode'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(data!['episode'])
          : <String, dynamic>{};
      final snNum = (data?['season_number'] ?? ep['season_number'] ?? 1) as num;
      final epNum = (ep['episode_number'] ?? 1) as num;
      final epTitle = ep['title']?.toString() ?? 'Episode $epNum';

      _seriesId ??= (ep['series_id'] as num?)?.toInt();
      _episodeMeta = ep;
      _currentEpisodeTitle =
          'S${snNum.toInt().toString().padLeft(2, '0')}E${epNum.toInt().toString().padLeft(2, '0')} • $epTitle';
      _subscriptionTier = data?['subscription_tier']?.toString() ?? 'GOLD';
      if (data?['available_qualities'] is List) {
        final qs = (data!['available_qualities'] as List).map((e) => e.toString()).toList();
        _availableQualities = qs.contains('Auto') ? qs : ['Auto', ...qs];
      }
      if (_selectedQuality == 'Auto') {
        final abr = await AdaptiveBitrateEngine.pickAutoQuality(
          availableQualities: _availableQualities,
        );
        _estimatedMbps = abr.mbps;
        _abrResolvedQuality = abr.quality;
      } else {
        _abrResolvedQuality = data?['granted_quality']?.toString() ?? _selectedQuality;
      }
      _subtitles = List<Map<String, dynamic>>.from(data?['subtitles'] ?? []);
      if (_subtitles.isNotEmpty && _activeSubtitleLang == null) {
        final def = _subtitles.firstWhere(
          (s) => s['is_default'] == true,
          orElse: () => <String, dynamic>{},
        );
        if (def.isNotEmpty) {
          _activeSubtitleLang = def['language_code']?.toString();
        }
      }
      _audioTracks = List<Map<String, dynamic>>.from(data?['audio_tracks'] ?? []);
      if (_audioTracks.isNotEmpty) {
        final defAud = _audioTracks.firstWhere(
          (a) => a['is_default'] == true,
          orElse: () => _audioTracks.first,
        );
        _activeAudioLang = defAud['language_code']?.toString() ?? 'en';
      }
      _skipMarkers = data?['skip_markers'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(data!['skip_markers'])
          : {};
      _previousEpisode = data?['previous_episode'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(data!['previous_episode'])
          : null;
      _nextEpisode = data?['next_episode'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(data!['next_episode'])
          : null;

      if (defaultTargetPlatform == TargetPlatform.windows) {
        if (!mounted) return;
        setState(() {
          _error = 'Episode video streaming is supported on Android, iOS, and Web.';
          _loading = false;
        });
        return;
      }

      final resumeSec = overrideResumeSeconds ?? ((data?['resume_seconds'] as num?)?.toInt() ?? 0);
      final ctrl = VideoPlayerController.networkUrl(
        Uri.parse(url),
        httpHeaders: const {
          'User-Agent': 'ViesMFix-StreamingClient/1.0',
          'Accept': '*/*',
        },
      );
      await ctrl.initialize();
      await ctrl.setPlaybackSpeed(_playbackSpeed);
      if (resumeSec > 3 && resumeSec < ctrl.value.duration.inSeconds - 10) {
        await ctrl.seekTo(Duration(seconds: resumeSec));
      }
      await ctrl.play();

      ctrl.addListener(_onPlayerTick);

      if (!mounted) {
        ctrl.dispose();
        return;
      }
      _retryCount = 0;
      setState(() {
        _controller = ctrl;
        _isBuffering = false;
        _loading = false;
      });
      _scheduleHideControls();

      _progressTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (_controller != null && _controller!.value.isPlaying) {
          _unreportedWatchSeconds += 5;
          _syncProgress(completed: false);
        }
      });
    } catch (e) {
      await _api.reportEpisodePlaybackFailure(episodeId, e.toString()).catchError((_) {});
      if (!mounted) return;
      setState(() {
        _error = 'Playback error: unable to stream this episode right now.';
        _loading = false;
      });
    }
  }

  void _onPlayerTick() {
    final c = _controller;
    if (c == null || !mounted) return;
    final val = c.value;
    final pos = val.position.inSeconds;
    final dur = val.duration.inSeconds;
    if (pos > 0) _lastPositionSec = pos;

    // Detect mid-stream errors and auto-recover up to 2 times at last position
    if (val.hasError && !_isRecovering) {
      _recoverEpisodeStream(val.errorDescription);
      return;
    }

    var needsRebuild = false;
    if (val.isBuffering != _isBuffering) {
      if (val.isBuffering && _selectedQuality == 'Auto') {
        _bufferStallCount++;
        if (_bufferStallCount >= 3) {
          _bufferStallCount = 0;
          final stepped = AdaptiveBitrateEngine.stepDown(_abrResolvedQuality, _availableQualities);
          if (stepped != _abrResolvedQuality) {
            _abrResolvedQuality = stepped;
            _initPlayback(episodeId: _currentEpisodeId, overrideResumeSeconds: pos);
            return;
          }
        }
      }
      _isBuffering = val.isBuffering;
      needsRebuild = true;
    }

    final skipLabel = _activeSkipAction(pos)?.label;
    if (skipLabel != _lastSkipLabel) {
      _lastSkipLabel = skipLabel;
      needsRebuild = true;
    }

    final creditsStart = (_skipMarkers['credits_start_sec'] as num?)?.toInt();
    final inEndWindow = dur > 20 &&
        ((creditsStart != null && pos >= creditsStart) || (dur - pos <= 15 && pos > 5));

    if (inEndWindow && _nextEpisode != null && _autoplayEnabled && !_autoplayCancelledForEp) {
      if (_autoplayCountdown == null) {
        _startAutoplayCountdown();
        return;
      }
    }

    if (needsRebuild) {
      setState(() {});
    }
  }

  Future<void> _recoverEpisodeStream(String? description) async {
    if (_isRecovering || !mounted) return;
    _isRecovering = true;
    if (_retryCount < 2) {
      _retryCount++;
      setState(() => _isBuffering = true);
      await Future.delayed(Duration(seconds: _retryCount * 2));
      if (!mounted) return;
      _isRecovering = false;
      await _initPlayback(
        episodeId: _currentEpisodeId,
        overrideResumeSeconds: _lastPositionSec,
      );
      return;
    }
    _isRecovering = false;
    setState(() {
      _error = 'Stream interrupted${description != null && description.isNotEmpty ? ': $description' : '. Tap Retry to resume.'}';
      _isBuffering = false;
    });
  }

  void _startAutoplayCountdown() {
    _autoplayTimer?.cancel();
    setState(() => _autoplayCountdown = 8);
    _autoplayTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _autoplayCancelledForEp || !_autoplayEnabled) {
        timer.cancel();
        return;
      }
      final current = (_autoplayCountdown ?? 1) - 1;
      if (current <= 0) {
        timer.cancel();
        _playNextEpisode();
      } else {
        setState(() => _autoplayCountdown = current);
      }
    });
  }

  void _cancelAutoplay() {
    _autoplayTimer?.cancel();
    setState(() {
      _autoplayCancelledForEp = true;
      _autoplayCountdown = null;
    });
  }

  Future<void> _syncProgress({required bool completed}) async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    final pos = c.value.position.inSeconds;
    final dur = c.value.duration.inSeconds;
    final delta = _unreportedWatchSeconds;
    _unreportedWatchSeconds = 0;
    try {
      await _api.syncEpisodeProgress(
        episodeId: _currentEpisodeId,
        progressSeconds: pos,
        totalSeconds: dur,
        completed: completed || (dur > 0 && pos >= (dur * 0.9).round()),
        watchDeltaSeconds: delta,
      );
    } catch (_) {}
  }

  Future<void> _playNextEpisode() async {
    final nxt = _nextEpisode;
    if (nxt == null || nxt['id'] == null) return;
    await _syncProgress(completed: true);
    if (!mounted) return;
    await _initPlayback(episodeId: (nxt['id'] as num).toInt(), overrideResumeSeconds: 0);
  }

  Future<void> _playPreviousEpisode() async {
    final prev = _previousEpisode;
    if (prev == null || prev['id'] == null) return;
    await _syncProgress(completed: false);
    if (!mounted) return;
    await _initPlayback(episodeId: (prev['id'] as num).toInt(), overrideResumeSeconds: 0);
  }

  void _scheduleHideControls() {
    _controlsHideTimer?.cancel();
    _controlsHideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && (_controller?.value.isPlaying ?? false)) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleHideControls();
  }

  Future<void> _toggleOrientation() async {
    if (_isLandscape) {
      await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } else {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    if (mounted) setState(() => _isLandscape = !_isLandscape);
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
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

  void _openSpeedAndQualitySheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141422),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    'Playback Speed & Video Quality',
                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: primaryPurple.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '$_subscriptionTier PLAN',
                      style: const TextStyle(color: primaryPurpleLight, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Playback Speed', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [0.5, 0.75, 1.0, 1.25, 1.5, 2.0].map((spd) {
                  final active = _playbackSpeed == spd;
                  return ChoiceChip(
                    label: Text('${spd}x'),
                    selected: active,
                    selectedColor: primaryPurple,
                    labelStyle: TextStyle(
                      color: active ? Colors.white : Colors.white70,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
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
              Row(
                children: [
                  Text(
                    'Stream Resolution ${_selectedQuality == 'Auto' ? '(ABR: $_abrResolvedQuality)' : ''}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const Spacer(),
                  if (_estimatedMbps != null)
                    Text(
                      '${_estimatedMbps!.toStringAsFixed(1)} Mbps',
                      style: const TextStyle(
                        color: Color(0xFF34D399),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _availableQualities.map((q) {
                  final active = _selectedQuality.toLowerCase() == q.toLowerCase();
                  return ChoiceChip(
                    label: Text(q),
                    selected: active,
                    selectedColor: primaryPurple,
                    labelStyle: TextStyle(
                      color: active ? Colors.white : Colors.white70,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                    onSelected: (_) {
                      final pos = _controller?.value.position.inSeconds ?? 0;
                      setState(() => _selectedQuality = q);
                      Navigator.pop(ctx);
                      _initPlayback(episodeId: _currentEpisodeId, overrideResumeSeconds: pos);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openAudioSubtitlesSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141422),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Audio & Subtitles',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              const Text('Audio Track', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: (_audioTracks.isNotEmpty
                        ? _audioTracks
                        : [
                            {'language_code': 'en', 'language_label': 'Original Audio (2.0)'}
                          ])
                    .map((a) {
                  final code = a['language_code']?.toString() ?? 'en';
                  final label = a['language_label']?.toString() ?? 'English';
                  final active = _activeAudioLang == code;
                  return ChoiceChip(
                    label: Text(label),
                    selected: active,
                    selectedColor: primaryPurple,
                    labelStyle: TextStyle(color: active ? Colors.white : Colors.white70, fontSize: 12),
                    onSelected: (_) {
                      setState(() => _activeAudioLang = code);
                      setSheetState(() {});
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              const Text('Subtitles / Closed Captions', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Off'),
                    selected: _activeSubtitleLang == null,
                    selectedColor: primaryPurple,
                    labelStyle: TextStyle(
                      color: _activeSubtitleLang == null ? Colors.white : Colors.white70,
                      fontSize: 12,
                    ),
                    onSelected: (_) async {
                      setState(() => _activeSubtitleLang = null);
                      await _controller?.setClosedCaptionFile(null);
                      setSheetState(() {});
                    },
                  ),
                  ..._subtitles.map((s) {
                    final code = s['language_code']?.toString() ?? 'en';
                    final label = s['language_label']?.toString() ?? 'English';
                    final subUrl = s['url']?.toString() ?? '';
                    final active = _activeSubtitleLang == code;
                    return ChoiceChip(
                      label: Text(label),
                      selected: active,
                      selectedColor: primaryPurple,
                      labelStyle: TextStyle(color: active ? Colors.white : Colors.white70, fontSize: 12),
                      onSelected: (_) async {
                        setState(() => _activeSubtitleLang = code);
                        if (subUrl.isNotEmpty) {
                          final capFile = await loadRemoteSubtitleFile(subUrl);
                          if (capFile != null && mounted) {
                            await _controller?.setClosedCaptionFile(Future.value(capFile));
                          }
                        }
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
  }

  Future<void> _openEpisodeDrawerSheet() async {
    final sid = _seriesId;
    if (sid == null) return;
    _seriesDetailCache ??= await _api.getPublishedSeriesDetail(sid).catchError((_) => null) ??
        await _api.getUnifiedSeriesDetail(sid, byTmdb: false).catchError((_) => null);
    if (!mounted || _seriesDetailCache == null) return;

    final seasons = List<Map<String, dynamic>>.from(_seriesDetailCache!['seasons'] ?? []);
    if (seasons.isEmpty) return;

    int activeSnIdx = seasons.indexWhere((s) =>
        (s['episodes'] as List?)?.any((e) => (e['id'] as num?)?.toInt() == _currentEpisodeId) == true);
    if (activeSnIdx < 0) activeSnIdx = 0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF121220),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final sn = seasons[activeSnIdx];
          final eps = List<Map<String, dynamic>>.from(sn['episodes'] ?? []);
          return DraggableScrollableSheet(
            initialChildSize: 0.7,
            minChildSize: 0.45,
            maxChildSize: 0.9,
            expand: false,
            builder: (ctx, scrollCtrl) => Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.playlist_play_rounded, color: primaryPurpleLight),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${widget.seriesTitle} • Episodes',
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                if (seasons.length > 1)
                  SizedBox(
                    height: 40,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      scrollDirection: Axis.horizontal,
                      itemCount: seasons.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (ctx, i) {
                        final s = seasons[i];
                        final selected = i == activeSnIdx;
                        return ChoiceChip(
                          label: Text(s['title']?.toString() ?? 'Season ${s['season_number']}'),
                          selected: selected,
                          selectedColor: primaryPurple,
                          labelStyle: TextStyle(
                            color: selected ? Colors.white : Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (_) => setSheetState(() => activeSnIdx = i),
                        );
                      },
                    ),
                  ),
                const Divider(color: Colors.white12),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.all(14),
                    itemCount: eps.length,
                    itemBuilder: (ctx, idx) {
                      final ep = eps[idx];
                      final epId = (ep['id'] as num?)?.toInt();
                      final isCurrent = epId == _currentEpisodeId;
                      final isPlayable = ep['is_playable'] == true || ep['is_published'] == true;
                      return ListTile(
                        onTap: (isPlayable && epId != null && !isCurrent)
                            ? () {
                                Navigator.pop(ctx);
                                _syncProgress(completed: false);
                                _initPlayback(episodeId: epId, overrideResumeSeconds: 0);
                              }
                            : null,
                        tileColor: isCurrent
                            ? primaryPurple.withValues(alpha: 0.25)
                            : const Color(0xFF181828),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        leading: CircleAvatar(
                          backgroundColor: isCurrent ? primaryPurple : Colors.white10,
                          child: Text(
                            'E${ep['episode_number']}',
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                        title: Text(
                          ep['title']?.toString() ?? 'Episode ${ep['episode_number']}',
                          style: TextStyle(
                            color: isPlayable ? Colors.white : Colors.white38,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: Text(
                          isCurrent
                              ? 'Now Playing'
                              : (isPlayable ? 'Tap to switch episode' : 'Not yet available'),
                          style: TextStyle(
                            color: isCurrent ? primaryPurpleLight : Colors.white54,
                            fontSize: 11,
                          ),
                        ),
                        trailing: isCurrent
                            ? const Icon(Icons.equalizer_rounded, color: primaryPurpleLight)
                            : (isPlayable
                                ? const Icon(Icons.play_circle_outline_rounded, color: Colors.white70)
                                : const Icon(Icons.lock_clock_outlined, color: Colors.white24)),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    NativePlayerControls.setWakeLock(false);
    _progressTimer?.cancel();
    _autoplayTimer?.cancel();
    _controlsHideTimer?.cancel();
    _syncProgress(completed: false);
    _controller?.dispose();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final posSec = c?.value.position.inSeconds ?? 0;
    final durSec = c?.value.duration.inSeconds ?? 0;
    final skipAction = _activeSkipAction(posSec);

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline, color: Colors.redAccent, size: 48),
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OutlinedButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Back'),
                              ),
                              const SizedBox(width: 12),
                              ElevatedButton(
                                onPressed: () => _initPlayback(episodeId: _currentEpisodeId),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggleControls,
                    child: Stack(
                      children: [
                        // Video Surface
                        Center(
                          child: AspectRatio(
                            aspectRatio: c!.value.aspectRatio > 0 ? c.value.aspectRatio : 16 / 9,
                            child: VideoPlayer(c),
                          ),
                        ),

                        // Buffering Indicator
                        if (_isBuffering)
                          Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(
                                    color: primaryPurpleLight,
                                    strokeWidth: 2.8,
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'Buffering episode...',
                                    style: TextStyle(color: Colors.white70, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ),

                        // Real Synchronized WebVTT/SRT Closed Captions Overlay
                        if (_activeSubtitleLang != null)
                          ValueListenableBuilder<VideoPlayerValue>(
                            valueListenable: c,
                            builder: (_, val, _) {
                              final capText = val.caption.text;
                              if (capText.isEmpty) return const SizedBox.shrink();
                              return Positioned(
                                bottom: _showControls ? 110 : 32,
                                left: 24,
                                right: 24,
                                child: IgnorePointer(
                                  child: Center(
                                    child: ClosedCaption(
                                      text: capText,
                                      textStyle: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        backgroundColor: Colors.black87,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),

                        // Dynamic Skip Intro / Skip Recap Overlay Button
                        if (skipAction != null && !_isLocked)
                          Positioned(
                            right: 20,
                            bottom: _showControls ? 120 : 48,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white.withValues(alpha: 0.92),
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: () {
                                c.seekTo(Duration(seconds: skipAction.targetSec));
                              },
                              icon: const Icon(Icons.fast_forward_rounded, size: 18),
                              label: Text(
                                skipAction.label,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ),
                          ),

                        // Top & Center & Bottom Controls when unlocked
                        if (_showControls && !_isLocked) ...[
                          // Top Bar
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Colors.black87, Colors.transparent],
                                ),
                              ),
                              child: Row(
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                                    onPressed: () => Navigator.pop(context),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          widget.seriesTitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                                        ),
                                        Text(
                                          _currentEpisodeTitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Autoplay Toggle Pill
                                  InkWell(
                                    onTap: () {
                                      setState(() {
                                        _autoplayEnabled = !_autoplayEnabled;
                                        if (!_autoplayEnabled) _cancelAutoplay();
                                      });
                                    },
                                    borderRadius: BorderRadius.circular(14),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: _autoplayEnabled
                                            ? primaryPurple.withValues(alpha: 0.35)
                                            : Colors.white12,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            _autoplayEnabled
                                                ? Icons.slow_motion_video_rounded
                                                : Icons.motion_photos_off_rounded,
                                            color: Colors.white,
                                            size: 14,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            _autoplayEnabled ? 'Autoplay ON' : 'Autoplay OFF',
                                            style: const TextStyle(color: Colors.white, fontSize: 10),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Vies AI Episode Companion',
                                    icon: const Icon(Icons.auto_awesome_rounded, color: primaryPurpleLight, size: 20),
                                    onPressed: () {
                                      c.pause();
                                      ContextualViesAiSheet.show(
                                        context,
                                        title: '${widget.seriesTitle} • $_currentEpisodeTitle',
                                        contentId: (_seriesId ?? _currentEpisodeId).toString(),
                                        contextType: 'video_player',
                                        seasonNumber: (_episodeMeta?['season_number'] as num?)?.toInt(),
                                        episodeNumber: (_episodeMeta?['episode_number'] as num?)?.toInt(),
                                        playbackPositionSeconds: posSec,
                                      );
                                    },
                                  ),
                                  IconButton(
                                    tooltip: 'Lock Controls',
                                    icon: const Icon(Icons.lock_open_rounded, color: Colors.white70, size: 20),
                                    onPressed: () => setState(() => _isLocked = true),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Center Transport Controls (Prev Ep, -10s, Play/Pause, +10s, Next Ep)
                          Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Previous Episode',
                                    iconSize: 34,
                                    color: _previousEpisode != null ? Colors.white : Colors.white24,
                                    icon: const Icon(Icons.skip_previous_rounded),
                                    onPressed: _previousEpisode != null ? _playPreviousEpisode : null,
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    iconSize: 38,
                                    color: Colors.white,
                                    icon: const Icon(Icons.replay_10_rounded),
                                    onPressed: () {
                                      final target = c.value.position - const Duration(seconds: 10);
                                      c.seekTo(target < Duration.zero ? Duration.zero : target);
                                    },
                                  ),
                                  const SizedBox(width: 12),
                                  IconButton(
                                    iconSize: 66,
                                    color: Colors.white,
                                    icon: Icon(
                                      c.value.isPlaying
                                          ? Icons.pause_circle_filled_rounded
                                          : Icons.play_circle_filled_rounded,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        c.value.isPlaying ? c.pause() : c.play();
                                      });
                                      _scheduleHideControls();
                                    },
                                  ),
                                  const SizedBox(width: 12),
                                  IconButton(
                                    iconSize: 38,
                                    color: Colors.white,
                                    icon: const Icon(Icons.forward_10_rounded),
                                    onPressed: () {
                                      final target = c.value.position + const Duration(seconds: 10);
                                      c.seekTo(target > c.value.duration ? c.value.duration : target);
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: 'Next Episode',
                                    iconSize: 34,
                                    color: _nextEpisode != null ? Colors.white : Colors.white24,
                                    icon: const Icon(Icons.skip_next_rounded),
                                    onPressed: _nextEpisode != null ? _playNextEpisode : null,
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Bottom Scrubber & Episode / Audio / Quality Toolbar
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: [Colors.black87, Colors.transparent],
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  VideoProgressIndicator(
                                    c,
                                    allowScrubbing: true,
                                    colors: const VideoProgressColors(
                                      playedColor: primaryPurpleLight,
                                      bufferedColor: Colors.white30,
                                      backgroundColor: Colors.white12,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      ValueListenableBuilder<VideoPlayerValue>(
                                        valueListenable: c,
                                        builder: (_, val, _) => Text(
                                          '${_fmt(val.position)} / ${_fmt(val.duration)}',
                                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          reverse: true,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (_seriesId != null)
                                                TextButton.icon(
                                                  onPressed: _openEpisodeDrawerSheet,
                                                  icon: const Icon(Icons.playlist_play_rounded, color: Colors.white, size: 18),
                                                  label: const Text(
                                                    'Episodes',
                                                    style: TextStyle(color: Colors.white, fontSize: 12),
                                                  ),
                                                ),
                                              TextButton.icon(
                                                onPressed: _openAudioSubtitlesSheet,
                                                icon: const Icon(Icons.subtitles_outlined, color: Colors.white, size: 17),
                                                label: const Text(
                                                  'Audio & CC',
                                                  style: TextStyle(color: Colors.white, fontSize: 12),
                                                ),
                                              ),
                                              TextButton.icon(
                                                onPressed: _openSpeedAndQualitySheet,
                                                icon: const Icon(Icons.hd_outlined, color: Colors.white, size: 18),
                                                label: Text(
                                                  '${_selectedQuality == 'Auto' ? 'ABR $_abrResolvedQuality' : _selectedQuality} • ${_playbackSpeed}x',
                                                  style: const TextStyle(color: Colors.white, fontSize: 12),
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Picture-in-Picture',
                                                icon: const Icon(
                                                  Icons.picture_in_picture_alt_rounded,
                                                  color: Colors.white,
                                                  size: 20,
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
                                                icon: const Icon(
                                                  Icons.cast_rounded,
                                                  color: Colors.white,
                                                  size: 20,
                                                ),
                                                onPressed: () async {
                                                  final opened = await NativePlayerControls.openCastSettings();
                                                  if (!opened && context.mounted) {
                                                    ScaffoldMessenger.of(context).showSnackBar(
                                                      const SnackBar(
                                                        content: Text('Cast picker is supported on Android devices.'),
                                                      ),
                                                    );
                                                  }
                                                },
                                              ),
                                              IconButton(
                                                tooltip: 'Toggle Fullscreen',
                                                icon: Icon(
                                                  _isLandscape ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                                                  color: Colors.white,
                                                ),
                                                onPressed: _toggleOrientation,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],

                        // Screen Unlock Floating Pill when Locked
                        if (_showControls && _isLocked)
                          Positioned(
                            top: 20,
                            right: 20,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.black87,
                                side: const BorderSide(color: Colors.white38),
                              ),
                              onPressed: () => setState(() => _isLocked = false),
                              icon: const Icon(Icons.lock_rounded, color: Colors.amber, size: 18),
                              label: const Text('Tap to Unlock', style: TextStyle(color: Colors.white, fontSize: 12)),
                            ),
                          ),

                        // Autoplay Next Episode Countdown Banner
                        if (_nextEpisode != null &&
                            (_autoplayCountdown != null || (durSec > 20 && durSec - posSec <= 15 && posSec > 5)))
                          Positioned(
                            right: 16,
                            bottom: _showControls ? 96 : 24,
                            child: Container(
                              width: 300,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xF0141424),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: primaryPurpleLight, width: 1.2),
                                boxShadow: const [
                                  BoxShadow(color: Colors.black54, blurRadius: 12),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    children: [
                                      if ((_nextEpisode!['thumbnail_url']?.toString() ?? '').isNotEmpty)
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(6),
                                          child: SizedBox(
                                            width: 64,
                                            height: 38,
                                            child: CachedNetworkImage(
                                              imageUrl: _nextEpisode!['thumbnail_url'].toString(),
                                              fit: BoxFit.cover,
                                            ),
                                          ),
                                        ),
                                      if ((_nextEpisode!['thumbnail_url']?.toString() ?? '').isNotEmpty)
                                        const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _autoplayCountdown != null && !_autoplayCancelledForEp
                                                  ? 'Next Episode in ${_autoplayCountdown}s'
                                                  : 'Up Next',
                                              style: const TextStyle(
                                                color: primaryPurpleLight,
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'S${_nextEpisode!['season_number']}E${_nextEpisode!['episode_number']} • ${_nextEpisode!['title']}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      if (_autoplayCountdown != null && !_autoplayCancelledForEp)
                                        TextButton(
                                          onPressed: _cancelAutoplay,
                                          child: const Text(
                                            'Cancel',
                                            style: TextStyle(color: Colors.white60, fontSize: 12),
                                          ),
                                        ),
                                      const SizedBox(width: 6),
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: primaryPurple,
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                        ),
                                        onPressed: _playNextEpisode,
                                        icon: const Icon(Icons.skip_next_rounded, color: Colors.white, size: 18),
                                        label: const Text(
                                          'Play Next',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
      ),
    );
  }
}

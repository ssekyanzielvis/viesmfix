import 'dart:async';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../../../services/api/multimedia_api_service.dart';
import '../models/multimedia_item_model.dart';

/// Full-featured Audio & Audiobook Player (Parts 10, 11 & 12) supporting:
/// - Music & Concerts
/// - Multi-chapter Audiobooks
/// - Podcasts & Interviews
/// - Historical Radio Broadcasts (clearly labeled as archived recordings)
class AudioPlayerScreen extends StatefulWidget {
  final MultimediaItem item;
  final int initialTrackIndex;

  const AudioPlayerScreen({
    super.key,
    required this.item,
    this.initialTrackIndex = 0,
  });

  @override
  State<AudioPlayerScreen> createState() => _AudioPlayerScreenState();
}

class _AudioPlayerScreenState extends State<AudioPlayerScreen> {
  final MultimediaApiService _service = MultimediaApiService();
  VideoPlayerController? _audioController;

  List<MultimediaTrackFile> _tracks = [];
  int _currentTrackIndex = 0;
  bool _isLoading = true;
  String? _errorMessage;

  double _playbackSpeed = 1.0;
  bool _isRepeat = false;
  bool _isFavorite = false;
  int _sleepTimerMinutesRemaining = 0;
  Timer? _sleepTimer;
  List<Map<String, dynamic>> _bookmarks = [];

  static const List<double> _speedOptions = [0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    _currentTrackIndex = widget.initialTrackIndex;
    _initAudioSession();
  }

  Future<void> _initAudioSession() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final fav = await _service.isFavorite(widget.item.externalId);
    final savedProgress = await _service.getItemProgress(widget.item.externalId);
    final resolvedTracks = await _service.resolveAudioTracks(widget.item);

    int resumePos = 0;
    if (savedProgress != null) {
      if (widget.initialTrackIndex == 0 &&
          savedProgress['current_track_index'] is int) {
        final savedIdx = savedProgress['current_track_index'] as int;
        if (savedIdx >= 0 && savedIdx < resolvedTracks.length) {
          _currentTrackIndex = savedIdx;
        }
      }
      resumePos = (savedProgress['position_seconds'] as num?)?.toInt() ?? 0;
      _playbackSpeed =
          (savedProgress['playback_speed'] as num?)?.toDouble() ?? 1.0;
      if (savedProgress['bookmarks'] is List) {
        _bookmarks = (savedProgress['bookmarks'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }

    if (!mounted) return;
    setState(() {
      _isFavorite = fav;
      _tracks = resolvedTracks;
    });

    await _loadTrack(_currentTrackIndex, startPositionSeconds: resumePos);
  }

  Future<void> _loadTrack(int index, {int startPositionSeconds = 0}) async {
    if (_tracks.isEmpty) return;
    final safeIdx = index.clamp(0, _tracks.length - 1);
    final track = _tracks[safeIdx];

    setState(() {
      _currentTrackIndex = safeIdx;
      _isLoading = true;
      _errorMessage = null;
    });

    final oldController = _audioController;
    _audioController = null;
    await oldController?.dispose();

    try {
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(track.playbackUrl),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await controller.initialize().timeout(const Duration(seconds: 20));
      await controller.setPlaybackSpeed(_playbackSpeed);
      if (startPositionSeconds > 3 &&
          startPositionSeconds < controller.value.duration.inSeconds - 5) {
        await controller.seekTo(Duration(seconds: startPositionSeconds));
      }
      controller.addListener(_onAudioTick);
      await controller.play();

      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _audioController = controller;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Unable to stream this audio track right now. Tap Retry to reconnect to Archive.org.';
      });
    }
  }

  void _onAudioTick() {
    final ctrl = _audioController;
    if (ctrl == null || !mounted) return;

    final pos = ctrl.value.position;
    final dur = ctrl.value.duration;
    if (dur.inSeconds > 0 && pos >= dur - const Duration(milliseconds: 500)) {
      if (_isRepeat) {
        ctrl.seekTo(Duration.zero);
        ctrl.play();
      } else if (_currentTrackIndex + 1 < _tracks.length) {
        _loadTrack(_currentTrackIndex + 1);
      }
    }
    setState(() {});
  }

  Future<void> _persistCurrentProgress() async {
    final ctrl = _audioController;
    if (ctrl == null) return;
    await _service.saveProgress(
      item: widget.item,
      positionSeconds: ctrl.value.position.inSeconds,
      durationSeconds: ctrl.value.duration.inSeconds,
      currentTrackIndex: _currentTrackIndex,
      playbackSpeed: _playbackSpeed,
      bookmarks: _bookmarks,
    );
  }

  void _setSleepTimer(int minutes) {
    _sleepTimer?.cancel();
    setState(() => _sleepTimerMinutesRemaining = minutes);
    if (minutes <= 0) return;

    _sleepTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _sleepTimerMinutesRemaining--;
      });
      if (_sleepTimerMinutesRemaining <= 0) {
        timer.cancel();
        _audioController?.pause();
        _persistCurrentProgress();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sleep timer finished — audio paused.'),
          ),
        );
      }
    });
  }

  Future<void> _addBookmark() async {
    final ctrl = _audioController;
    if (ctrl == null) return;
    final posSec = ctrl.value.position.inSeconds;
    final track = _tracks[_currentTrackIndex];
    final bm = {
      'track_index': _currentTrackIndex,
      'track_title': track.title,
      'position_seconds': posSec,
      'label': '${track.title} @ ${_formatTime(Duration(seconds: posSec))}',
    };
    setState(() {
      _bookmarks = [bm, ..._bookmarks];
    });
    await _persistCurrentProgress();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Bookmark saved at ${_formatTime(Duration(seconds: posSec))}'),
        backgroundColor: widget.item.accentColor,
      ),
    );
  }

  Future<void> _showAddToPlaylistDialog() async {
    if (_tracks.isEmpty) return;
    final controller = TextEditingController(
      text: 'Classical & Audiobook Favorites',
    );
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF181824),
        title: const Text(
          'Add Track to Playlist',
          style: TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            labelText: 'Playlist Name',
            labelStyle: TextStyle(color: Colors.white70),
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide(color: Colors.white24),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.item.accentColor,
            ),
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save to Playlist'),
          ),
        ],
      ),
    );
    if (chosen != null && chosen.isNotEmpty) {
      await _service.addTrackToPlaylist(
        playlistTitle: chosen,
        item: widget.item,
        track: _tracks[_currentTrackIndex],
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added to "$chosen"')),
      );
    }
  }

  String _formatTime(Duration d) {
    final totalSecs = d.inSeconds;
    final hrs = totalSecs ~/ 3600;
    final mins = (totalSecs % 3600) ~/ 60;
    final secs = totalSecs % 60;
    if (hrs > 0) {
      return '${hrs.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _persistCurrentProgress();
    _audioController?.removeListener(_onAudioTick);
    _audioController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _audioController;
    final pos = ctrl?.value.position ?? Duration.zero;
    final dur = ctrl?.value.duration ?? Duration.zero;
    final isPlaying = ctrl?.value.isPlaying ?? false;
    final currentTrack =
        _tracks.isNotEmpty ? _tracks[_currentTrackIndex] : null;

    return Scaffold(
      backgroundColor: const Color(0xFF0B0C14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0C14),
        elevation: 0,
        title: Text(
          widget.item.typeBadgeLabel,
          style: TextStyle(
            color: widget.item.accentColor,
            fontSize: 13,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Save Audio Bookmark',
            onPressed: _addBookmark,
            icon: const Icon(Icons.bookmark_add_outlined, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Add to Playlist',
            onPressed: _showAddToPlaylistDialog,
            icon: const Icon(Icons.playlist_add_rounded, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Favorite',
            onPressed: () async {
              final next = await _service.toggleFavorite(widget.item);
              if (mounted) setState(() => _isFavorite = next);
            },
            icon: Icon(
              _isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: _isFavorite ? Colors.redAccent : Colors.white,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            // Historical Radio / Archived Broadcast Notice (Part 12.2)
            if (widget.item.contentType == 'radio' ||
                widget.item.isArchivedBroadcast)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.history_edu_rounded,
                      color: Colors.amber,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'ARCHIVED HISTORICAL RECORDING • '
                        '${widget.item.originalRecordingDate != null ? "Recorded ${widget.item.originalRecordingDate}" : "Preserved Broadcast"} '
                        '(Not a live radio stream)',
                        style: const TextStyle(
                          color: Colors.amber,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Cover Art & Metadata Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    widget.item.accentColor.withValues(alpha: 0.25),
                    const Color(0xFF151726),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: widget.item.accentColor.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.network(
                      widget.item.thumbnailUrl,
                      height: 180,
                      width: 180,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        height: 180,
                        width: 180,
                        color: const Color(0xFF1F2235),
                        child: Icon(
                          widget.item.typeIcon,
                          size: 64,
                          color: widget.item.accentColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    widget.item.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    currentTrack?.title ??
                        widget.item.creator ??
                        'Internet Archive Audio Preservation',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (widget.item.creator != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      widget.item.creator!,
                      style: TextStyle(
                        color: widget.item.accentColor,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Progress Slider & Transport Controls
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_errorMessage != null)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: () => _loadTrack(_currentTrackIndex),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Retry Audio Stream'),
                    ),
                  ],
                ),
              )
            else ...[
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: widget.item.accentColor,
                  inactiveTrackColor: Colors.white24,
                  thumbColor: widget.item.accentColor,
                ),
                child: Slider(
                  value: dur.inSeconds > 0
                      ? pos.inSeconds.clamp(0, dur.inSeconds).toDouble()
                      : 0,
                  max: dur.inSeconds > 0 ? dur.inSeconds.toDouble() : 1,
                  onChanged: (val) {
                    ctrl?.seekTo(Duration(seconds: val.round()));
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _formatTime(pos),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      '-${_formatTime(dur > pos ? dur - pos : Duration.zero)}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: 'Previous Chapter / Track',
                    onPressed: _currentTrackIndex > 0
                        ? () => _loadTrack(_currentTrackIndex - 1)
                        : null,
                    icon: const Icon(Icons.skip_previous_rounded, size: 32),
                    color: Colors.white,
                  ),
                  IconButton(
                    tooltip: 'Rewind 15 seconds',
                    onPressed: () {
                      final target = pos - const Duration(seconds: 15);
                      ctrl?.seekTo(
                        target < Duration.zero ? Duration.zero : target,
                      );
                    },
                    icon: const Icon(Icons.replay_10_rounded, size: 30),
                    color: Colors.white,
                  ),
                  GestureDetector(
                    onTap: () {
                      if (ctrl == null) return;
                      if (isPlaying) {
                        ctrl.pause();
                        _persistCurrentProgress();
                      } else {
                        ctrl.play();
                      }
                      setState(() {});
                    },
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: widget.item.accentColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color:
                                widget.item.accentColor.withValues(alpha: 0.45),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                      child: Icon(
                        isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 38,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Forward 15 seconds',
                    onPressed: () {
                      final target = pos + const Duration(seconds: 15);
                      ctrl?.seekTo(target > dur ? dur : target);
                    },
                    icon: const Icon(Icons.forward_10_rounded, size: 30),
                    color: Colors.white,
                  ),
                  IconButton(
                    tooltip: 'Next Chapter / Track',
                    onPressed: _currentTrackIndex + 1 < _tracks.length
                        ? () => _loadTrack(_currentTrackIndex + 1)
                        : null,
                    icon: const Icon(Icons.skip_next_rounded, size: 32),
                    color: Colors.white,
                  ),
                ],
              ),
            ],

            const SizedBox(height: 18),

            // Speed, Sleep Timer & Repeat Bar (Part 11.2)
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                // Speed selector
                PopupMenuButton<double>(
                  initialValue: _playbackSpeed,
                  color: const Color(0xFF1A1D2D),
                  onSelected: (spd) {
                    setState(() => _playbackSpeed = spd);
                    _audioController?.setPlaybackSpeed(spd);
                    _persistCurrentProgress();
                  },
                  itemBuilder: (_) => _speedOptions
                      .map(
                        (s) => PopupMenuItem<double>(
                          value: s,
                          child: Text(
                            '${s}x Speed',
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      )
                      .toList(),
                  child: Chip(
                    backgroundColor: const Color(0xFF1A1D2D),
                    avatar: Icon(
                      Icons.speed_rounded,
                      size: 18,
                      color: widget.item.accentColor,
                    ),
                    label: Text(
                      '${_playbackSpeed}x Speed',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),

                // Sleep Timer
                PopupMenuButton<int>(
                  color: const Color(0xFF1A1D2D),
                  onSelected: _setSleepTimer,
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 0,
                      child: Text(
                        'Sleep Timer: Off',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    PopupMenuItem(
                      value: 15,
                      child: Text(
                        '15 Minutes',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    PopupMenuItem(
                      value: 30,
                      child: Text(
                        '30 Minutes',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    PopupMenuItem(
                      value: 60,
                      child: Text(
                        '60 Minutes',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                  child: Chip(
                    backgroundColor: const Color(0xFF1A1D2D),
                    avatar: Icon(
                      Icons.bedtime_outlined,
                      size: 18,
                      color: _sleepTimerMinutesRemaining > 0
                          ? Colors.amber
                          : Colors.white70,
                    ),
                    label: Text(
                      _sleepTimerMinutesRemaining > 0
                          ? 'Sleep: ${_sleepTimerMinutesRemaining}m'
                          : 'Sleep Timer',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),

                // Repeat toggle
                ActionChip(
                  backgroundColor: _isRepeat
                      ? widget.item.accentColor.withValues(alpha: 0.25)
                      : const Color(0xFF1A1D2D),
                  avatar: Icon(
                    Icons.repeat_rounded,
                    size: 18,
                    color: _isRepeat ? widget.item.accentColor : Colors.white70,
                  ),
                  label: Text(
                    _isRepeat ? 'Repeat On' : 'Repeat Off',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  onPressed: () => setState(() => _isRepeat = !_isRepeat),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Chapters / Tracks List
            Text(
              widget.item.contentType == 'audiobook'
                  ? 'Chapters (${_tracks.length})'
                  : 'Tracks & Recordings (${_tracks.length})',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            ...List.generate(_tracks.length, (idx) {
              final t = _tracks[idx];
              final selected = idx == _currentTrackIndex;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: selected
                      ? widget.item.accentColor.withValues(alpha: 0.18)
                      : const Color(0xFF141624),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected
                        ? widget.item.accentColor
                        : Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                child: ListTile(
                  onTap: () => _loadTrack(idx),
                  leading: CircleAvatar(
                    backgroundColor: selected
                        ? widget.item.accentColor
                        : const Color(0xFF22263A),
                    child: Icon(
                      selected && isPlaying
                          ? Icons.equalizer_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                    ),
                  ),
                  title: Text(
                    t.title,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                      fontSize: 13.5,
                    ),
                  ),
                  subtitle: Text(
                    t.fileFormat.toUpperCase(),
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ),
              );
            }),

            // Saved Bookmarks Section
            if (_bookmarks.isNotEmpty) ...[
              const SizedBox(height: 20),
              const Text(
                'Saved Audio Bookmarks',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              ..._bookmarks.map((bm) {
                final tIdx = (bm['track_index'] as num?)?.toInt() ?? 0;
                final sec = (bm['position_seconds'] as num?)?.toInt() ?? 0;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  leading: Icon(
                    Icons.bookmark_rounded,
                    color: widget.item.accentColor,
                  ),
                  title: Text(
                    (bm['label'] ?? 'Bookmark').toString(),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                  onTap: () => _loadTrack(tIdx, startPositionSeconds: sec),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../../../services/video_player_service.dart';
import '../../../services/api/backend_api_service.dart';

/// Full-screen video player screen with advanced custom Netflix-style controls.
class VideoPlayerScreen extends StatefulWidget {
  final int movieId;
  final String title;
  final String? posterUrl;

  const VideoPlayerScreen({
    super.key,
    required this.movieId,
    required this.title,
    this.posterUrl,
  });

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  late final VideoPlayerService _player;
  final BackendApiService _api = BackendApiService.instance;

  bool _controlsVisible = true;
  bool _loadingStream = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _player = VideoPlayerService();
    _loadStream();
  }

  Future<void> _loadStream() async {
    try {
      final data = await _api.getStreamUrl(widget.movieId);
      await _player.initialise(
        movieId: widget.movieId,
        streamUrl: data['stream_url'] ?? '',
        drmLicenseUrl: data['drm_license_url'],
        startAtSeconds: data['resume_position'] ?? 0,
      );
      _player.updateDuration(data['duration_seconds'] ?? 7200);
      _player.play();
    } catch (e) {
      _error = 'Could not load stream. Please try again.';
    } finally {
      if (mounted) setState(() => _loadingStream = false);
    }
  }

  @override
  void dispose() {
    _player.stop();
    _player.dispose();
    super.dispose();
  }

  void _toggleControls() {
    if (!_player.isLocked) {
      setState(() => _controlsVisible = !_controlsVisible);
    }
  }

  void _fireNextEpisodeEvent() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Loading next episode...')),
    );
  }

  void _firePrevEpisodeEvent() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Loading previous episode...')),
    );
  }

  void _showSettingsModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _SettingsModal(player: _player),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: _toggleControls,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Video Surface
            Container(
              color: Colors.black,
              child: Center(
                child: _loadingStream
                    ? const CircularProgressIndicator(color: Color(0xFFF43F5E))
                    : _error != null
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.error_outline, color: Colors.red, size: 48),
                              const SizedBox(height: 12),
                              Text(_error!, style: const TextStyle(color: Colors.white70)),
                            ],
                          )
                        : ListenableBuilder(
                            listenable: _player,
                            builder: (context, _) => Opacity(
                              opacity: 0.3,
                              child: widget.posterUrl != null
                                  ? Image.network(widget.posterUrl!, fit: BoxFit.cover)
                                  : const Icon(Icons.movie, size: 120, color: Colors.white24),
                            ),
                          ),
              ),
            ),

            // Controls Overlay
            if (_controlsVisible && !_loadingStream && _error == null) ...[
              // Dark Gradient Backdrops
              Positioned(
                top: 0, left: 0, right: 0,
                height: 120,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter, end: Alignment.bottomCenter,
                      colors: [Colors.black.withValues(alpha: 0.9), Colors.transparent],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 0, left: 0, right: 0,
                height: 160,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter, end: Alignment.topCenter,
                      colors: [Colors.black.withValues(alpha: 0.9), Colors.transparent],
                    ),
                  ),
                ),
              ),

              ListenableBuilder(
                listenable: _player,
                builder: (context, _) {
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      // --- TOP BAR ---
                      Positioned(
                        top: 16, left: 16, right: 16,
                        child: SafeArea(
                          child: Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.arrow_back, color: Colors.white, size: 28),
                                onPressed: () => Navigator.of(context).pop(),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Text(
                                  widget.title,
                                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              // Screen Lock
                              IconButton(
                                icon: Icon(_player.isLocked ? Icons.lock : Icons.lock_open, color: _player.isLocked ? Colors.red : Colors.white),
                                onPressed: _player.toggleScreenLock,
                              ),
                              // PiP
                              IconButton(
                                icon: Icon(_player.isPiP ? Icons.picture_in_picture_alt : Icons.picture_in_picture, color: _player.isPiP ? Colors.blue : Colors.white),
                                onPressed: _player.togglePiP,
                              ),
                            ],
                          ),
                        ),
                      ),

                      if (!_player.isLocked) ...[
                        // --- DYNAMIC ACTION CHIPS (Skip Intro/Recap) ---
                        if (_player.positionSeconds < 120) 
                          Positioned(
                            bottom: 140, right: 24,
                            child: Row(
                              children: [
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.white12, foregroundColor: Colors.white),
                                  icon: const Icon(Icons.skip_next, size: 16),
                                  label: const Text('Skip Recap'),
                                  onPressed: _player.skipRecap,
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.white12, foregroundColor: Colors.white),
                                  icon: const Icon(Icons.fast_forward, size: 16),
                                  label: const Text('Skip Intro'),
                                  onPressed: _player.skipIntro,
                                ),
                              ],
                            ),
                          ),

                        // --- CENTER CONTROLS ---
                        Center(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              // Quick Seek Back
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(icon: const Icon(Icons.replay_10, color: Colors.white, size: 36), onPressed: () => _player.seekRelative(-10)),
                                  IconButton(icon: const Icon(Icons.replay_30, color: Colors.white, size: 36), onPressed: () => _player.seekRelative(-30)),
                                ],
                              ),
                              const SizedBox(width: 24),
                              
                              // Stop
                              IconButton(icon: const Icon(Icons.stop_circle_outlined, color: Colors.white70, size: 48), onPressed: _player.stop),
                              
                              // Play/Pause
                              GestureDetector(
                                onTap: _player.togglePlayPause,
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), shape: BoxShape.circle),
                                  child: Icon(
                                    _player.isPlaying ? Icons.pause : Icons.play_arrow,
                                    color: Colors.white, size: 72,
                                  ),
                                ),
                              ),

                              // Restart
                              IconButton(icon: const Icon(Icons.restart_alt, color: Colors.white70, size: 48), onPressed: _player.restart),

                              const SizedBox(width: 24),
                              
                              // Quick Seek Forward
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(icon: const Icon(Icons.forward_10, color: Colors.white, size: 36), onPressed: () => _player.seekRelative(10)),
                                  IconButton(icon: const Icon(Icons.forward_30, color: Colors.white, size: 36), onPressed: () => _player.seekRelative(30)),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // --- BOTTOM BAR ---
                        Positioned(
                          bottom: 0, left: 0, right: 0,
                          child: SafeArea(
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // Progress Slider
                                  Row(
                                    children: [
                                      Text(_player.positionFormatted, style: const TextStyle(color: Colors.white, fontSize: 12)),
                                      Expanded(
                                        child: SliderTheme(
                                          data: SliderThemeData(
                                            trackHeight: 4,
                                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                                            activeTrackColor: const Color(0xFFF43F5E),
                                            inactiveTrackColor: Colors.white30,
                                            thumbColor: const Color(0xFFF43F5E),
                                          ),
                                          child: Slider(
                                            value: _player.positionSeconds.toDouble(),
                                            min: 0.0,
                                            max: _player.durationSeconds > 0 ? _player.durationSeconds.toDouble() : 1.0,
                                            onChanged: (v) => _player.seekTo(v.toInt()),
                                          ),
                                        ),
                                      ),
                                      Text(_player.durationFormatted, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                    ],
                                  ),
                                  
                                  // Bottom Controls
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      // Playlist controls
                                      Row(
                                        children: [
                                          IconButton(icon: const Icon(Icons.skip_previous, color: Colors.white), onPressed: _firePrevEpisodeEvent),
                                          IconButton(icon: const Icon(Icons.skip_next, color: Colors.white), onPressed: _fireNextEpisodeEvent),
                                          IconButton(icon: Icon(Icons.repeat, color: _player.isRepeating ? Colors.greenAccent : Colors.white), onPressed: _player.toggleRepeat),
                                          IconButton(icon: Icon(Icons.shuffle, color: _player.isShuffling ? Colors.greenAccent : Colors.white), onPressed: _player.toggleShuffle),
                                        ],
                                      ),
                                      // Settings / Screen / Quality
                                      Row(
                                        children: [
                                          TextButton(
                                            onPressed: () {}, 
                                            child: Text('SPEED: ${_player.playbackSpeed}x', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                          ),
                                          IconButton(icon: const Icon(Icons.settings, color: Colors.white), onPressed: _showSettingsModal),
                                          IconButton(icon: const Icon(Icons.fullscreen, color: Colors.white), onPressed: () {}),
                                        ],
                                      )
                                    ],
                                  )
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── SETTINGS MODAL BOTTOM SHEET ──────────────────────────────────────────────

class _SettingsModal extends StatefulWidget {
  final VideoPlayerService player;

  const _SettingsModal({required this.player});

  @override
  State<_SettingsModal> createState() => _SettingsModalState();
}

class _SettingsModalState extends State<_SettingsModal> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 400,
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E2A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        children: [
          TabBar(
            controller: _tabController,
            labelColor: const Color(0xFFF43F5E),
            unselectedLabelColor: Colors.white54,
            indicatorColor: const Color(0xFFF43F5E),
            tabs: const [
              Tab(text: 'Audio'),
              Tab(text: 'Subtitles'),
              Tab(text: 'Playback'),
            ],
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: widget.player,
              builder: (context, _) {
                return TabBarView(
                  controller: _tabController,
                  children: [
                    _buildAudioTab(),
                    _buildSubtitlesTab(),
                    _buildPlaybackTab(),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAudioTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SwitchListTile(
          title: const Text('Stereo Mode', style: TextStyle(color: Colors.white)),
          value: widget.player.stereoMode,
          onChanged: (v) => widget.player.updateAudioPreferences(stereoMode: v),
          activeThumbColor: const Color(0xFFF43F5E),
        ),
        const SizedBox(height: 8),
        _buildSliderRow('Volume', widget.player.volume, 0, 1, (v) => widget.player.updateAudioPreferences(volume: v)),
        _buildSliderRow('Bass Boost', widget.player.bassBoost, 0, 1, (v) => widget.player.updateAudioPreferences(bassBoost: v)),
        _buildSliderRow('Treble', widget.player.treble, 0, 1, (v) => widget.player.updateAudioPreferences(treble: v)),
        _buildSliderRow('Audio Delay (ms)', widget.player.audioDelayMs.toDouble(), -500, 500, (v) => widget.player.updateAudioPreferences(audioDelayMs: v.toInt())),
        
        ListTile(
          title: const Text('Equalizer Preset', style: TextStyle(color: Colors.white)),
          trailing: DropdownButton<String>(
            value: widget.player.equalizer,
            dropdownColor: const Color(0xFF2A2A3A),
            style: const TextStyle(color: Colors.white),
            items: VideoPlayerService.availableEqs.map((eq) => DropdownMenuItem(value: eq, child: Text(eq))).toList(),
            onChanged: (v) => widget.player.updateAudioPreferences(equalizer: v),
          ),
        ),
        ListTile(
          title: const Text('Audio Language', style: TextStyle(color: Colors.white)),
          trailing: DropdownButton<String>(
            value: widget.player.audioLanguage,
            dropdownColor: const Color(0xFF2A2A3A),
            style: const TextStyle(color: Colors.white),
            items: ['en', 'es', 'fr', 'de'].map((l) => DropdownMenuItem(value: l, child: Text(l.toUpperCase()))).toList(),
            onChanged: (v) => widget.player.updateAudioPreferences(audioLanguage: v),
          ),
        ),
      ],
    );
  }

  Widget _buildSubtitlesTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ListTile(
          title: const Text('Subtitle Language', style: TextStyle(color: Colors.white)),
          trailing: DropdownButton<String>(
            value: widget.player.subtitleLanguage,
            dropdownColor: const Color(0xFF2A2A3A),
            style: const TextStyle(color: Colors.white),
            items: ['off', 'en', 'es', 'fr', 'de'].map((l) => DropdownMenuItem(value: l, child: Text(l.toUpperCase()))).toList(),
            onChanged: (v) => widget.player.updateSubtitlePreferences(language: v),
          ),
        ),
        ListTile(
          title: const Text('Subtitle Size', style: TextStyle(color: Colors.white)),
          trailing: DropdownButton<String>(
            value: widget.player.subtitleSize,
            dropdownColor: const Color(0xFF2A2A3A),
            style: const TextStyle(color: Colors.white),
            items: VideoPlayerService.availableSubSizes.map((s) => DropdownMenuItem(value: s, child: Text(s.toUpperCase()))).toList(),
            onChanged: (v) => widget.player.updateSubtitlePreferences(size: v),
          ),
        ),
        ListTile(
          title: const Text('Subtitle Color', style: TextStyle(color: Colors.white)),
          trailing: DropdownButton<String>(
            value: widget.player.subtitleColor,
            dropdownColor: const Color(0xFF2A2A3A),
            style: const TextStyle(color: Colors.white),
            items: VideoPlayerService.availableSubColors.map((c) => DropdownMenuItem(value: c, child: Text(c.toUpperCase()))).toList(),
            onChanged: (v) => widget.player.updateSubtitlePreferences(color: v),
          ),
        ),
      ],
    );
  }

  Widget _buildPlaybackTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Playback Speed', style: TextStyle(color: Colors.white70, fontSize: 14)),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: VideoPlayerService.availableSpeeds.map((s) {
            final active = widget.player.playbackSpeed == s;
            return ChoiceChip(
              label: Text('${s}x', style: TextStyle(color: active ? Colors.white : Colors.white70)),
              selected: active,
              selectedColor: const Color(0xFFF43F5E),
              backgroundColor: Colors.white12,
              onSelected: (_) => widget.player.setPlaybackSpeed(s),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildSliderRow(String label, double value, double min, double max, ValueChanged<double> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
      child: Row(
        children: [
          SizedBox(width: 100, child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 14))),
          Expanded(
            child: Slider(
              value: value,
              min: min,
              max: max,
              activeColor: const Color(0xFFF43F5E),
              onChanged: onChanged,
            ),
          ),
          SizedBox(width: 40, child: Text(value.toStringAsFixed(1), style: const TextStyle(color: Colors.white54, fontSize: 12))),
        ],
      ),
    );
  }
}

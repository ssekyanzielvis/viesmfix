import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'dart:async';
import '../../../../services/api/backend_api_service.dart';

class MoviePlayerScreen extends StatefulWidget {
  final int movieId;
  final String title;

  const MoviePlayerScreen({
    super.key,
    required this.movieId,
    required this.title,
  });

  @override
  State<MoviePlayerScreen> createState() => _MoviePlayerScreenState();
}

class _MoviePlayerScreenState extends State<MoviePlayerScreen> {
  late VideoPlayerController _controller;
  bool _isInitialized = false;
  bool _controlsVisible = true;
  final FocusNode _focusNode = FocusNode();
  String _currentQuality = 'Auto';
  final List<String> _qualities = ['Auto', '4K', '1440p', '1080p', '720p', '480p', '360p', '240p'];
  Timer? _hideTimer;
  Timer? _progressTimer;
  final BackendApiService _api = BackendApiService.instance;
  int _lastSavedPosition = -1;

  @override
  void initState() {
    super.initState();
    _focusNode.requestFocus();
    _initPlayer();
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _hideTimer?.cancel();
    _progressTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _initPlayer() async {
    // Check for saved progress first
    final savedProgress = await _api.getPlaybackProgress(widget.movieId);

    // Fetch dynamic HLS stream URL from backend
    String streamUrl = 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8';
    try {
      final streamData = await _api.getStreamUrl(widget.movieId);
      if (streamData['stream_url'] != null && (streamData['stream_url'] as String).isNotEmpty) {
        streamUrl = streamData['stream_url'] as String;
      }
    } catch (_) {
      // Use fallback test stream
    }

    _controller = VideoPlayerController.networkUrl(
      Uri.parse(streamUrl),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    )..initialize().then((_) {
        if (!mounted) return;
        setState(() {
          _isInitialized = true;
        });

        if (savedProgress > 0 && savedProgress < _controller.value.duration.inSeconds) {
          _promptContinue(savedProgress);
        } else {
          _controller.play();
          _startProgressTracking();
        }
        _startHideTimer();
      }).catchError((error) {
        debugPrint('VideoPlayerController initialization error: $error');
      });
  }

  void _showQualitySettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E2A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16.0),
                child: Text('Streaming Quality', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              const Divider(color: Colors.white10, height: 1),
              Expanded(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _qualities.length,
                  itemBuilder: (context, index) {
                    final q = _qualities[index];
                    final isSelected = q == _currentQuality;
                    return ListTile(
                      title: Text(q, style: TextStyle(color: isSelected ? const Color(0xFFF43F5E) : Colors.white)),
                      trailing: isSelected ? const Icon(Icons.check, color: Color(0xFFF43F5E)) : null,
                      onTap: () {
                        Navigator.pop(context);
                        _changeQuality(q);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _changeQuality(String quality) {
    setState(() {
      _currentQuality = quality;
    });
  }

  void _promptContinue(int savedSeconds) {
    final minutes = savedSeconds ~/ 60;
    final seconds = savedSeconds % 60;
    final timeString = '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E2A),
        title: const Text('Continue Watching?', style: TextStyle(color: Colors.white)),
        content: Text('Would you like to resume from $timeString?', style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _controller.play();
              _startProgressTracking();
            },
            child: const Text('Start Over', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF43F5E)),
            onPressed: () {
              Navigator.pop(context);
              _controller.seekTo(Duration(seconds: savedSeconds));
              _controller.play();
              _startProgressTracking();
            },
            child: const Text('Resume'),
          ),
        ],
      ),
    );
  }

  void _startProgressTracking() {
    _progressTimer = Timer.periodic(const Duration(seconds: 15), (timer) {
      if (_controller.value.isPlaying) {
        final currentPos = _controller.value.position.inSeconds;
        if (currentPos != _lastSavedPosition) {
          _lastSavedPosition = currentPos;
          _api.savePlaybackProgress(
            widget.movieId,
            currentPos,
            _controller.value.duration.inSeconds,
          );
        }
      }
    });
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _controller.value.isPlaying) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _startHideTimer();
  }

  void _seek(int seconds) {
    final newPos = _controller.value.position + Duration(seconds: seconds);
    _controller.seekTo(newPos);
    _startHideTimer();
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    String twoDigitMinutes = twoDigits(duration.inMinutes.remainder(60));
    String twoDigitSeconds = twoDigits(duration.inSeconds.remainder(60));
    return "${twoDigits(duration.inHours)}:$twoDigitMinutes:$twoDigitSeconds";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: KeyboardListener(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: (KeyEvent event) {
            if (event is KeyDownEvent) {
              if (event.logicalKey == LogicalKeyboardKey.space) {
                _controller.value.isPlaying ? _controller.pause() : _controller.play();
                setState(() {});
              } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
                _controller.seekTo(_controller.value.position + const Duration(seconds: 10));
              } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                _controller.seekTo(_controller.value.position - const Duration(seconds: 10));
              }
            }
          },
          child: GestureDetector(
            onTap: _toggleControls,
            onHorizontalDragUpdate: (details) {
              // Swipe to seek (prototype implementation)
              if (details.delta.dx > 0) {
                _controller.seekTo(_controller.value.position + const Duration(seconds: 1));
              } else if (details.delta.dx < 0) {
                _controller.seekTo(_controller.value.position - const Duration(seconds: 1));
              }
            },
            onVerticalDragUpdate: (details) {
               // Mock volume/brightness swipe gestures
               // Real implementation would use system channels
            },
            child: Container(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_isInitialized)
                    Center(
                      child: AspectRatio(
                        aspectRatio: _controller.value.aspectRatio,
                        child: VideoPlayer(_controller),
                      ),
                    )
                  else
                    const Center(child: CircularProgressIndicator(color: Color(0xFFF43F5E))),
                  
                  if (_controlsVisible)
                    Container(color: Colors.black54),

                  if (_controlsVisible) ...[
                    Positioned(
                      top: 16, left: 16, right: 16,
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.arrow_back, color: Colors.white),
                            onPressed: () {
                              // Save progress on exit immediately
                              _api.savePlaybackProgress(
                                widget.movieId,
                                _controller.value.position.inSeconds,
                                _controller.value.duration.inSeconds,
                              );
                              Navigator.pop(context);
                            },
                          ),
                          Expanded(
                            child: Text(widget.title, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(12)),
                            child: Text(_currentQuality, style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                          const SizedBox(width: 8),
                          IconButton(icon: const Icon(Icons.settings, color: Colors.white), onPressed: _showQualitySettings),
                        ],
                      ),
                    ),

                    Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            iconSize: 48,
                            icon: const Icon(Icons.replay_10, color: Colors.white),
                            onPressed: () => _seek(-10),
                          ),
                          const SizedBox(width: 24),
                          IconButton(
                            iconSize: 64,
                            icon: Icon(
                              _controller.value.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
                              color: Colors.white,
                            ),
                            onPressed: () {
                              setState(() {
                                _controller.value.isPlaying ? _controller.pause() : _controller.play();
                              });
                              _startHideTimer();
                            },
                          ),
                          const SizedBox(width: 24),
                          IconButton(
                            iconSize: 48,
                            icon: const Icon(Icons.forward_30, color: Colors.white),
                            onPressed: () => _seek(30),
                          ),
                        ],
                      ),
                    ),

                    if (!_controller.value.isPlaying && _isInitialized)
                      Positioned(
                        right: 32,
                        bottom: 120,
                        child: Container(
                          width: 300,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFF43F5E).withValues(alpha: 0.5)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.lightbulb, color: Colors.yellow, size: 20),
                                  SizedBox(width: 8),
                                  Text('Quick Trivia!', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: 12),
                              const Text('Who directed this movie?', style: TextStyle(color: Colors.white70)),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white10,
                                  minimumSize: const Size(double.infinity, 36),
                                ),
                                onPressed: () {},
                                child: const Text('Steven Spielberg', style: TextStyle(color: Colors.white)),
                              ),
                              const SizedBox(height: 8),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white10,
                                  minimumSize: const Size(double.infinity, 36),
                                ),
                                onPressed: () {
                                  // Correct answer mock
                                },
                                child: const Text('Christopher Nolan', style: TextStyle(color: Colors.white)),
                              ),
                            ],
                          ),
                        ),
                      ),

                    Positioned(
                      bottom: 32, left: 16, right: 16,
                      child: Column(
                        children: [
                          VideoProgressIndicator(
                            _controller,
                            allowScrubbing: true,
                            colors: const VideoProgressColors(
                              playedColor: Color(0xFFF43F5E),
                              bufferedColor: Colors.white24,
                              backgroundColor: Colors.white10,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              ValueListenableBuilder(
                                valueListenable: _controller,
                                builder: (context, VideoPlayerValue value, child) {
                                  return Text(_formatDuration(value.position), style: const TextStyle(color: Colors.white));
                                },
                              ),
                              Text(_formatDuration(_controller.value.duration), style: const TextStyle(color: Colors.white)),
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

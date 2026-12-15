import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../../../services/sports_streaming_service.dart';

class LivePlayerScreen extends StatefulWidget {
  final String streamId;
  final String title;
  final String streamUrl;
  final int viewerCount;
  final bool isLive;
  final String? homeTeam;
  final String? awayTeam;
  final int? homeScore;
  final int? awayScore;
  final String? leagueName;
  final String? matchStatus;

  const LivePlayerScreen({
    super.key,
    required this.streamId,
    required this.title,
    required this.streamUrl,
    required this.viewerCount,
    required this.isLive,
    this.homeTeam,
    this.awayTeam,
    this.homeScore,
    this.awayScore,
    this.leagueName,
    this.matchStatus,
  });

  @override
  State<LivePlayerScreen> createState() => _LivePlayerScreenState();
}

class _LivePlayerScreenState extends State<LivePlayerScreen>
    with SingleTickerProviderStateMixin {
  VideoPlayerController? _controller;
  late TabController _tabController;
  late SportsStreamingService _engine;

  bool _isInitialized = false;
  bool _streamUnavailable = false;
  bool _useSimulatedLivePlayer = false;
  bool _isSimulatedPlaying = true;
  double _simulatedProgress = 0.95;
  String _currentQuality = 'Auto';
  final List<String> _qualities = [
    'Auto',
    '4K',
    '1440p',
    '1080p',
    '720p',
    '480p',
    '360p',
    '240p',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);

    _engine = SportsStreamingService(
      streamId: widget.streamId,
      type: widget.isLive ? StreamType.live : StreamType.vod,
    );

    if (widget.streamUrl.trim().isEmpty) {
      _isInitialized = true;
      _streamUnavailable = true;
      return;
    }

    if (defaultTargetPlatform == TargetPlatform.windows) {
      _activateSimulatedLivePlayer();
      return;
    }

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.streamUrl),
    );
    _controller = controller;
    controller
        .initialize()
        .then((_) {
          if (!mounted) return;
          setState(() {
            _isInitialized = true;
            _useSimulatedLivePlayer = false;
            controller.play();
          });

          controller.addListener(() {
            _engine.updatePlayhead(
              controller.value.position.inSeconds,
              controller.value.duration.inSeconds,
            );
          });
        })
        .catchError((_) {
          if (!mounted) return;
          setState(() {
            _isInitialized = true;
            _useSimulatedLivePlayer = true;
          });
          _engine.updatePlayhead(4920, 4920);
        });
  }

  void _activateSimulatedLivePlayer() {
    _isInitialized = true;
    _useSimulatedLivePlayer = true;
    _engine.updatePlayhead(4920, 4920);
  }

  void _changeQuality(String newQuality) async {
    if (_currentQuality == newQuality) return;
    if (_useSimulatedLivePlayer || _controller == null) {
      setState(() {
        _currentQuality = newQuality;
      });
      return;
    }

    final currentPos = _controller!.value.position;

    setState(() {
      _currentQuality = newQuality;
      _isInitialized = false;
    });

    try {
      final newController = VideoPlayerController.networkUrl(
        Uri.parse(widget.streamUrl),
      );

      await newController.initialize();
      await newController.seekTo(currentPos);
      newController.play();

      newController.addListener(() {
        _engine.updatePlayhead(
          newController.value.position.inSeconds,
          newController.value.duration.inSeconds,
        );
      });

      if (!mounted) return;
      setState(() {
        final oldController = _controller;
        _controller = newController;
        _isInitialized = true;
        oldController?.dispose();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isInitialized = true;
        _useSimulatedLivePlayer = true;
      });
    }
  }

  void _showQualitySettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E2A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16.0),
                child: Text(
                  'Streaming Quality',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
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
                      title: Text(
                        q,
                        style: TextStyle(
                          color: isSelected
                              ? const Color(0xFFF43F5E)
                              : Colors.white,
                        ),
                      ),
                      trailing: isSelected
                          ? const Icon(Icons.check, color: Color(0xFFF43F5E))
                          : null,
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

  void _showCastPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E2A),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16.0),
                child: Text(
                  'Cast to Device',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.tv, color: Colors.white),
                title: const Text(
                  'Living Room TV',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _engine.initiateCast('Living Room TV');
                },
              ),
              ListTile(
                leading: const Icon(Icons.cast, color: Colors.white),
                title: const Text(
                  'Chromecast Ultra',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _engine.initiateCast('Chromecast Ultra');
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _engine.dispose();
    _controller?.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide =
                constraints.maxWidth >= 900 && constraints.maxHeight >= 450;

            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 3,
                    child: Container(
                      color: Colors.black,
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: _buildVideoPlayerStack(),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 380,
                    child: _buildMatchCenter(compactHeader: false),
                  ),
                ],
              );
            }

            final maxVideoHeight = (constraints.maxHeight * 0.42).clamp(
              160.0,
              420.0,
            );

            return Column(
              children: [
                // Video Player Container constrained so Match Center always fits
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: maxVideoHeight,
                    maxWidth: constraints.maxWidth,
                  ),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: _buildVideoPlayerStack(),
                    ),
                  ),
                ),

                // Match Center
                Expanded(
                  child: _buildMatchCenter(
                    compactHeader: constraints.maxHeight < 650,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildVideoPlayerStack() {
    final controller = _controller;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_streamUnavailable)
          const Center(
            child: Text(
              'Live video stream is not available for this fixture.',
              style: TextStyle(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
          )
        else if (_isInitialized && _useSimulatedLivePlayer)
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF0F2027),
                  Color(0xFF203A43),
                  Color(0xFF2C5364),
                ],
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  'https://images.unsplash.com/photo-1522778119026-d647f0596c20?w=1200&q=80',
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
                Container(color: Colors.black.withValues(alpha: 0.45)),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        iconSize: 64,
                        icon: Icon(
                          _isSimulatedPlaying
                              ? Icons.pause_circle_filled
                              : Icons.play_circle_filled,
                          color: Colors.white,
                        ),
                        onPressed: () {
                          setState(
                            () => _isSimulatedPlaying = !_isSimulatedPlaying,
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else if (_isInitialized && controller != null)
          Center(
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio > 0
                  ? controller.value.aspectRatio
                  : 16 / 9,
              child: VideoPlayer(controller),
            ),
          )
        else
          const Center(
            child: CircularProgressIndicator(color: Color(0xFFF43F5E)),
          ),

        // Top overlay row
        Positioned(
          top: 8,
          left: 8,
          right: 8,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back,
                  color: Colors.white,
                  shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                ),
                onPressed: () => Navigator.pop(context),
              ),
              Row(
                children: [
                  if (widget.isLive)
                    Container(
                      margin: const EdgeInsets.only(right: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF43F5E),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, color: Colors.white, size: 8),
                          SizedBox(width: 4),
                          Text(
                            'LIVE',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ListenableBuilder(
                    listenable: _engine,
                    builder: (context, _) {
                      final isCasting =
                          _engine.castState != CastState.disconnected;
                      final isConnecting =
                          _engine.castState == CastState.connecting;
                      return IconButton(
                        icon: isConnecting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                isCasting ? Icons.cast_connected : Icons.cast,
                                color: isCasting
                                    ? Colors.blueAccent
                                    : Colors.white,
                              ),
                        onPressed: isCasting
                            ? () => _engine.stopCast()
                            : _showCastPicker,
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),

        // Bottom Controls Overlay (DVR, Quality)
        if (_isInitialized)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.8),
                    Colors.transparent,
                  ],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // DVR Scrubber
                  if (_useSimulatedLivePlayer)
                    SizedBox(
                      height: 16,
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 5,
                          ),
                          activeTrackColor: const Color(0xFFF43F5E),
                          inactiveTrackColor: Colors.white24,
                          thumbColor: const Color(0xFFF43F5E),
                        ),
                        child: Slider(
                          value: _simulatedProgress,
                          onChanged: (v) {
                            setState(() => _simulatedProgress = v);
                            _engine.updatePlayhead((v * 5000).toInt(), 5000);
                          },
                        ),
                      ),
                    )
                  else if (controller != null)
                    SizedBox(
                      height: 10,
                      child: VideoProgressIndicator(
                        controller,
                        allowScrubbing: true,
                        colors: const VideoProgressColors(
                          playedColor: Color(0xFFF43F5E),
                          bufferedColor: Colors.white24,
                          backgroundColor: Colors.white10,
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // DVR "Go to Live" Button
                      ListenableBuilder(
                        listenable: _engine,
                        builder: (context, _) {
                          if (widget.isLive && !_engine.isAtLiveEdge) {
                            return InkWell(
                              onTap: () {
                                if (_useSimulatedLivePlayer) {
                                  setState(() => _simulatedProgress = 1.0);
                                  _engine.updatePlayhead(5000, 5000);
                                } else if (controller != null) {
                                  controller.seekTo(controller.value.duration);
                                  controller.play();
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white24,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'Go to Live',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            );
                          }
                          return const SizedBox.shrink();
                        },
                      ),

                      // Quality Selector
                      InkWell(
                        onTap: _showQualitySettings,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black45,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Row(
                            children: [
                              Text(
                                _currentQuality,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.settings,
                                color: Colors.white,
                                size: 14,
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
    );
  }

  Widget _buildMatchCenter({bool compactHeader = false}) {
    return Container(
      color: const Color(0xFF1E1E2A),
      child: Column(
        children: [
          _buildScoreboardHeader(compact: compactHeader),
          TabBar(
            controller: _tabController,
            indicatorColor: const Color(0xFFF43F5E),
            labelColor: const Color(0xFFF43F5E),
            unselectedLabelColor: Colors.white54,
            isScrollable: true,
            tabs: const [
              Tab(text: 'TIMELINE'),
              Tab(text: 'STATS'),
              Tab(text: 'LINEUPS'),
              Tab(text: 'CHAT'),
            ],
          ),
          const Divider(color: Colors.white10, height: 1),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildTimelineTab(),
                _buildStatsTab(),
                _buildLineupsTab(),
                _buildChatTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScoreboardHeader({bool compact = false}) {
    final hasMatchData = widget.homeTeam != null && widget.awayTeam != null;
    return Container(
      padding: EdgeInsets.all(compact ? 10 : 16),
      decoration: const BoxDecoration(
        color: Color(0xFF13131A),
        border: Border(bottom: BorderSide(color: Colors.white10)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: compact ? 32 : 40,
                      height: compact ? 32 : 40,
                      decoration: BoxDecoration(
                        color: Colors.red[700],
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          _teamCode(widget.homeTeam),
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        widget.homeTeam ?? widget.title,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: compact ? 15 : 18,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    hasMatchData &&
                            widget.homeScore != null &&
                            widget.awayScore != null
                        ? '${widget.homeScore} - ${widget.awayScore}'
                        : widget.isLive
                        ? 'LIVE'
                        : 'SCHEDULED',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: compact ? 22 : 28,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white10,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      widget.matchStatus ??
                          (widget.isLive
                              ? 'Live data unavailable'
                              : 'Not started'),
                      style: TextStyle(
                        color: Color(0xFFF43F5E),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        widget.awayTeam ?? 'Match details unavailable',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: compact ? 15 : 18,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: compact ? 32 : 40,
                      height: compact ? 32 : 40,
                      decoration: BoxDecoration(
                        color: Colors.blue[800],
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          _teamCode(widget.awayTeam),
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!compact && hasMatchData) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Live match events are supplied by the data provider.',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      widget.matchStatus ?? 'Live data unavailable',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimelineTab() {
    if (widget.homeTeam == null || widget.awayTeam == null) {
      return Center(
        child: Text(
          'Live match events are unavailable for this stream.',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }
    return Center(
      child: Text(
        'Live match events are not provided by the current feed.',
        style: TextStyle(color: Colors.white54),
      ),
    );

    /* return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: events.length,
      itemBuilder: (context, index) {
        final event = events[index];
        final isHome = event['team'] == 'home';

        IconData iconData;
        Color iconColor;
        switch (event['type']) {
          case 'goal':
            iconData = Icons.sports_soccer;
            iconColor = Colors.white;
            break;
          case 'yellow':
            iconData = Icons.square;
            iconColor = Colors.yellow;
            break;
          case 'sub':
            iconData = Icons.sync;
            iconColor = Colors.green;
            break;
          case 'var':
            iconData = Icons.monitor;
            iconColor = Colors.blue;
            break;
          default:
            iconData = Icons.info;
            iconColor = Colors.white70;
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Row(
            mainAxisAlignment: isHome
                ? MainAxisAlignment.start
                : MainAxisAlignment.end,
            children: [
              if (!isHome) const Spacer(),
              if (isHome) ...[
                Text(
                  event['time'],
                  style: const TextStyle(
                    color: Colors.white54,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 12),
                Icon(iconData, color: iconColor, size: 16),
                const SizedBox(width: 12),
                Text(
                  event['player'],
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ] else ...[
                Text(
                  event['player'],
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 12),
                Icon(iconData, color: iconColor, size: 16),
                const SizedBox(width: 12),
                Text(
                  event['time'],
                  style: const TextStyle(
                    color: Colors.white54,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
              if (isHome) const Spacer(),
            ],
          ),
        );
      },
    ); */
  }

  String _teamCode(String? team) {
    if (team == null || team.trim().isEmpty) return 'LIVE';
    final compact = team.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    return compact.length <= 3
        ? compact.toUpperCase()
        : compact.substring(0, 3).toUpperCase();
  }

  Widget _buildStatsTab() {
    return const Center(
      child: Text(
        'Live match statistics are not provided by the current feed.',
        style: TextStyle(color: Colors.white54),
      ),
    );
  }

  Widget _buildLineupsTab() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.stadium, size: 64, color: Colors.white24),
          SizedBox(height: 16),
          Text(
            'Lineups & Heat Maps',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Tactical data will be available soon.',
            style: TextStyle(color: Colors.white54),
          ),
        ],
      ),
    );
  }

  Widget _buildChatTab() {
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: 20,
            itemBuilder: (context, index) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 12,
                      backgroundColor: Colors.white24,
                      child: Icon(Icons.person, size: 16, color: Colors.white),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'User${index * 321}',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'What a match! 🔥',
                        style: TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: const BoxDecoration(
            color: Colors.black26,
            border: Border(top: BorderSide(color: Colors.white10)),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Chat publicly...',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: Colors.white10,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.send, color: Color(0xFFF43F5E)),
                onPressed: () {},
              ),
            ],
          ),
        ),
      ],
    );
  }
}

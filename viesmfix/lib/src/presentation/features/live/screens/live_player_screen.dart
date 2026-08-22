import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../../../services/sports_streaming_service.dart';

class LivePlayerScreen extends StatefulWidget {
  final String streamId;
  final String title;
  final String streamUrl;
  final int viewerCount;
  final bool isLive;

  const LivePlayerScreen({
    super.key,
    required this.streamId,
    required this.title,
    required this.streamUrl,
    required this.viewerCount,
    required this.isLive,
  });

  @override
  State<LivePlayerScreen> createState() => _LivePlayerScreenState();
}

class _LivePlayerScreenState extends State<LivePlayerScreen> with SingleTickerProviderStateMixin {
  late VideoPlayerController _controller;
  late TabController _tabController;
  late SportsStreamingService _engine;
  
  bool _isInitialized = false;
  String _currentQuality = 'Auto';
  final List<String> _qualities = ['Auto', '4K', '1440p', '1080p', '720p', '480p', '360p', '240p'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    
    _engine = SportsStreamingService(
      streamId: widget.streamId,
      type: widget.isLive ? StreamType.live : StreamType.vod,
    );

    // Using Sintel temporarily as it has a defined duration for DVR scrubbing simulation
    _controller = VideoPlayerController.networkUrl(Uri.parse(
        'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/Sintel.mp4'
    ))
      ..initialize().then((_) {
        setState(() {
          _isInitialized = true;
          _controller.play();
        });
        
        _controller.addListener(() {
          _engine.updatePlayhead(
            _controller.value.position.inSeconds, 
            _controller.value.duration.inSeconds
          );
        });
      }).catchError((_) {});
  }

  void _changeQuality(String newQuality) async {
    if (_currentQuality == newQuality) return;
    
    final currentPos = _controller.value.position;
    
    setState(() {
      _currentQuality = newQuality;
      _isInitialized = false; 
    });

    final newController = VideoPlayerController.networkUrl(Uri.parse(
        'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/Sintel.mp4?quality=$newQuality'));
        
    await newController.initialize();
    await newController.seekTo(currentPos); // Seek back for DVR continuity
    newController.play();
    
    newController.addListener(() {
      _engine.updatePlayhead(
        newController.value.position.inSeconds, 
        newController.value.duration.inSeconds
      );
    });
    
    setState(() {
      final oldController = _controller;
      _controller = newController;
      _isInitialized = true;
      oldController.dispose();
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
                child: Text('Cast to Device', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              ListTile(
                leading: const Icon(Icons.tv, color: Colors.white),
                title: const Text('Living Room TV', style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(context);
                  _engine.initiateCast('Living Room TV');
                },
              ),
              ListTile(
                leading: const Icon(Icons.cast, color: Colors.white),
                title: const Text('Chromecast Ultra', style: TextStyle(color: Colors.white)),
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
    _controller.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // Video Player Container
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                children: [
                  if (_isInitialized)
                    VideoPlayer(_controller)
                  else
                    const Center(child: CircularProgressIndicator(color: Color(0xFFF43F5E))),
                  
                  // Top overlay row
                  Positioned(
                    top: 8, left: 8, right: 8,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back, color: Colors.white, shadows: [Shadow(blurRadius: 4, color: Colors.black)]),
                          onPressed: () => Navigator.pop(context),
                        ),
                        Row(
                          children: [
                            if (widget.isLive)
                              Container(
                                margin: const EdgeInsets.only(right: 12),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(color: const Color(0xFFF43F5E), borderRadius: BorderRadius.circular(4)),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.circle, color: Colors.white, size: 8),
                                    SizedBox(width: 4),
                                    Text('LIVE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ListenableBuilder(
                              listenable: _engine,
                              builder: (context, _) {
                                final isCasting = _engine.castState != CastState.disconnected;
                                final isConnecting = _engine.castState == CastState.connecting;
                                return IconButton(
                                  icon: isConnecting 
                                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                    : Icon(isCasting ? Icons.cast_connected : Icons.cast, color: isCasting ? Colors.blueAccent : Colors.white),
                                  onPressed: isCasting ? () => _engine.stopCast() : _showCastPicker,
                                );
                              }
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Bottom Controls Overlay (DVR, Quality)
                  if (_isInitialized)
                    Positioned(
                      bottom: 0, left: 0, right: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [Colors.black.withValues(alpha: 0.8), Colors.transparent],
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // DVR Scrubber
                            SizedBox(
                              height: 10,
                              child: VideoProgressIndicator(
                                _controller,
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
                                          _controller.seekTo(_controller.value.duration);
                                          _controller.play();
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)),
                                          child: const Text('Go to Live', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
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
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.black45,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Colors.white24),
                                    ),
                                    child: Row(
                                      children: [
                                        Text(_currentQuality, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                        const SizedBox(width: 4),
                                        const Icon(Icons.settings, color: Colors.white, size: 14),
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
              ),
            ),
            
            // Match Center
            Expanded(
              child: Container(
                color: const Color(0xFF1E1E2A),
                child: Column(
                  children: [
                    _buildScoreboardHeader(),
                    TabBar(
                      controller: _tabController,
                      indicatorColor: const Color(0xFFF43F5E),
                      labelColor: const Color(0xFFF43F5E),
                      unselectedLabelColor: Colors.white54,
                      isScrollable: true,
                      tabs: const [Tab(text: 'TIMELINE'), Tab(text: 'STATS'), Tab(text: 'LINEUPS'), Tab(text: 'CHAT')],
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
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScoreboardHeader() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: Color(0xFF13131A),
        border: Border(bottom: BorderSide(color: Colors.white10)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(color: Colors.red[700], shape: BoxShape.circle),
                      child: const Center(child: Text('LIV', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                    ),
                    const SizedBox(width: 12),
                    const Flexible(
                      child: Text(
                        'Liverpool', 
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                children: [
                  const Text('2 - 1', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: 2)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(12)),
                    child: const Text('82\'', style: TextStyle(color: Color(0xFFF43F5E), fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    const Flexible(
                      child: Text(
                        'Chelsea', 
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(color: Colors.blue[800], shape: BoxShape.circle),
                      child: const Center(child: Text('CHE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('⚽ Salah 15\'', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  Text('⚽ Diaz 67\'', style: TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('⚽ Palmer 74\'', style: TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineTab() {
    final List<Map<String, dynamic>> events = [
      {'time': "74'", 'type': 'goal', 'player': 'Palmer', 'team': 'away'},
      {'time': "67'", 'type': 'goal', 'player': 'Diaz', 'team': 'home'},
      {'time': "55'", 'type': 'yellow', 'player': 'Enzo', 'team': 'away'},
      {'time': "45'", 'type': 'sub', 'player': 'Nunez (IN)', 'team': 'home'},
      {'time': "32'", 'type': 'var', 'player': 'No Penalty', 'team': 'home'},
      {'time': "15'", 'type': 'goal', 'player': 'Salah', 'team': 'home'},
    ];

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: events.length,
      itemBuilder: (context, index) {
        final event = events[index];
        final isHome = event['team'] == 'home';
        
        IconData iconData;
        Color iconColor;
        switch(event['type']) {
          case 'goal': iconData = Icons.sports_soccer; iconColor = Colors.white; break;
          case 'yellow': iconData = Icons.square; iconColor = Colors.yellow; break;
          case 'sub': iconData = Icons.sync; iconColor = Colors.green; break;
          case 'var': iconData = Icons.monitor; iconColor = Colors.blue; break;
          default: iconData = Icons.info; iconColor = Colors.white70;
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Row(
            mainAxisAlignment: isHome ? MainAxisAlignment.start : MainAxisAlignment.end,
            children: [
              if (!isHome) const Spacer(),
              if (isHome) ...[
                Text(event['time'], style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.bold)),
                const SizedBox(width: 12),
                Icon(iconData, color: iconColor, size: 16),
                const SizedBox(width: 12),
                Text(event['player'], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ] else ...[
                Text(event['player'], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                const SizedBox(width: 12),
                Icon(iconData, color: iconColor, size: 16),
                const SizedBox(width: 12),
                Text(event['time'], style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.bold)),
              ],
              if (isHome) const Spacer(),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatsTab() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _buildStatBar('Possession', 62, 38, true),
        const SizedBox(height: 24),
        _buildStatBar('Shots', 18, 7, false),
        const SizedBox(height: 24),
        _buildStatBar('Shots on Target', 7, 3, false),
        const SizedBox(height: 24),
        _buildStatBar('Expected Goals (xG)', 2.1, 0.8, false),
        const SizedBox(height: 24),
        _buildStatBar('Corners', 9, 3, false),
        const SizedBox(height: 24),
        _buildStatBar('Fouls', 10, 14, false),
      ],
    );
  }

  Widget _buildStatBar(String title, num homeVal, num awayVal, bool isPercentage) {
    final total = homeVal + awayVal;
    final homeRatio = total == 0 ? 0.5 : homeVal / total;
    
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('${isPercentage ? homeVal.toStringAsFixed(0) + '%' : homeVal}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            Text(title, style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
            Text('${isPercentage ? awayVal.toStringAsFixed(0) + '%' : awayVal}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Row(
            children: [
              Expanded(
                flex: (homeRatio * 100).toInt(),
                child: Container(height: 6, color: Colors.red[700]),
              ),
              Expanded(
                flex: ((1 - homeRatio) * 100).toInt(),
                child: Container(height: 6, color: Colors.blue[800]),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLineupsTab() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.stadium, size: 64, color: Colors.white24),
          SizedBox(height: 16),
          Text('Lineups & Heat Maps', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          SizedBox(height: 8),
          Text('Tactical data will be available soon.', style: TextStyle(color: Colors.white54)),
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
                      style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.bold, fontSize: 12),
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
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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

import 'package:flutter/material.dart';

class LiveMatchCenterScreen extends StatefulWidget {
  final String homeTeam;
  final String awayTeam;
  final String matchStatus; // e.g. "82'" or "HALF TIME"

  const LiveMatchCenterScreen({
    super.key,
    this.homeTeam = 'Liverpool',
    this.awayTeam = 'Chelsea',
    this.matchStatus = "82'",
  });

  @override
  State<LiveMatchCenterScreen> createState() => _LiveMatchCenterScreenState();
}

class _LiveMatchCenterScreenState extends State<LiveMatchCenterScreen> with SingleTickerProviderStateMixin {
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
      color: const Color(0xFF13131A),
      child: Column(
        children: [
          // Scoreboard Header
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF1E1E2A), Color(0xFF13131A)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: Column(
              children: [
                const Text('Premier League', style: TextStyle(color: Colors.white54, fontSize: 14, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildTeam(widget.homeTeam, 'LIV', Colors.red),
                    Column(
                      children: [
                        const Text('2 - 1', style: TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.bold)),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(color: const Color(0xFFF43F5E).withValues(alpha: 0.2), borderRadius: BorderRadius.circular(16)),
                          child: Text(widget.matchStatus, style: const TextStyle(color: Color(0xFFF43F5E), fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    _buildTeam(widget.awayTeam, 'CHE', Colors.blue),
                  ],
                ),
              ],
            ),
          ),
          
          // Tabs
          TabBar(
            controller: _tabController,
            indicatorColor: const Color(0xFFF43F5E),
            labelColor: const Color(0xFFF43F5E),
            unselectedLabelColor: Colors.white54,
            tabs: const [
              Tab(text: 'TIMELINE'),
              Tab(text: 'STATISTICS'),
              Tab(text: 'LINEUPS'),
            ],
          ),
          
          // Content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildTimelineTab(),
                _buildStatsTab(),
                const Center(child: Text('Lineups & Heatmaps coming soon', style: TextStyle(color: Colors.white54))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeam(String name, String code, Color color) {
    return Column(
      children: [
        CircleAvatar(
          radius: 30,
          backgroundColor: color.withValues(alpha: 0.2),
          child: Text(code, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 18)),
        ),
        const SizedBox(height: 8),
        Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildTimelineTab() {
    final List<Map<String, dynamic>> events = [
      {'minute': 74, 'type': 'GOAL', 'team': 'away', 'player': 'Palmer', 'assist': 'Sterling'},
      {'minute': 67, 'type': 'GOAL', 'team': 'home', 'player': 'Diaz', 'assist': 'Nunez'},
      {'minute': 55, 'type': 'YELLOW', 'team': 'home', 'player': 'Mac Allister', 'assist': null},
      {'minute': 45, 'type': 'HALF_TIME', 'team': 'none', 'player': 'Half Time', 'assist': null},
      {'minute': 32, 'type': 'VAR', 'team': 'none', 'player': 'VAR Decision: No Penalty', 'assist': null},
      {'minute': 15, 'type': 'GOAL', 'team': 'home', 'player': 'Salah', 'assist': 'Arnold'},
    ];

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: events.length,
      itemBuilder: (context, index) {
        final event = events[index];
        final isHome = event['team'] == 'home';
        final isNeutral = event['team'] == 'none';
        
        Widget eventIcon;
        switch(event['type']) {
          case 'GOAL': eventIcon = const Text('⚽', style: TextStyle(fontSize: 20)); break;
          case 'YELLOW': eventIcon = Container(width: 16, height: 24, color: Colors.yellow); break;
          case 'RED': eventIcon = Container(width: 16, height: 24, color: Colors.red); break;
          case 'VAR': eventIcon = const Icon(Icons.monitor, color: Colors.white); break;
          default: eventIcon = const Icon(Icons.sports, color: Colors.white54);
        }

        if (isNeutral) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(16)),
                child: Text('${event['minute']}\' - ${event['player']}', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
              ),
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: isHome ? MainAxisAlignment.start : MainAxisAlignment.end,
            children: [
              if (!isHome) const Spacer(),
              if (isHome) Text('${event['minute']}\'', style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.bold, fontSize: 16)),
              if (isHome) const SizedBox(width: 16),
              
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(color: Colors.white10, shape: BoxShape.circle),
                child: Center(child: eventIcon),
              ),
              
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: isHome ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                children: [
                  Text(event['player'], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                  if (event['assist'] != null) Text('Assist: ${event['assist']}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ],
              ),
              
              if (!isHome) const SizedBox(width: 16),
              if (!isHome) Text('${event['minute']}\'', style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.bold, fontSize: 16)),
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
        _buildStatRow('Possession', 62, 38, true),
        _buildStatRow('Shots', 18, 7, false),
        _buildStatRow('Shots on Target', 8, 3, false),
        _buildStatRow('Corners', 9, 3, false),
        _buildStatRow('Fouls', 10, 14, false),
        _buildStatRow('Expected Goals (xG)', 2.4, 0.8, false, maxVal: 3.0),
      ],
    );
  }

  Widget _buildStatRow(String label, num homeVal, num awayVal, bool isPercentage, {num? maxVal}) {
    final double total = maxVal != null ? maxVal.toDouble() * 2 : (homeVal + awayVal).toDouble();
    final double homeFlex = total == 0 ? 0.5 : homeVal / total;
    final double awayFlex = total == 0 ? 0.5 : awayVal / total;

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${isPercentage ? homeVal.toInt() : homeVal}${isPercentage ? '%' : ''}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
              Text(label, style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.bold)),
              Text('${isPercentage ? awayVal.toInt() : awayVal}${isPercentage ? '%' : ''}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                flex: (homeFlex * 100).toInt(),
                child: Container(height: 8, decoration: const BoxDecoration(color: Colors.red, borderRadius: BorderRadius.only(topLeft: Radius.circular(4), bottomLeft: Radius.circular(4)))),
              ),
              const SizedBox(width: 4),
              Expanded(
                flex: (awayFlex * 100).toInt(),
                child: Container(height: 8, decoration: const BoxDecoration(color: Colors.blue, borderRadius: BorderRadius.only(topRight: Radius.circular(4), bottomRight: Radius.circular(4)))),
              ),
            ],
          )
        ],
      ),
    );
  }
}

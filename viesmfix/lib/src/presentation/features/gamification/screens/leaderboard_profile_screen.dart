import 'package:flutter/material.dart';

class GamificationProfileScreen extends StatefulWidget {
  const GamificationProfileScreen({super.key});

  @override
  State<GamificationProfileScreen> createState() => _GamificationProfileScreenState();
}

class _GamificationProfileScreenState extends State<GamificationProfileScreen> with SingleTickerProviderStateMixin {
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
    return Scaffold(
      backgroundColor: const Color(0xFF13131A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E1E2A),
        title: const Text('Gamification Hub'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFFF43F5E),
          labelColor: const Color(0xFFF43F5E),
          unselectedLabelColor: Colors.white54,
          tabs: const [
            Tab(text: 'PROFILE'),
            Tab(text: 'LEADERBOARDS'),
            Tab(text: 'CHALLENGES'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildProfileTab(),
          _buildLeaderboardTab(),
          _buildChallengesTab(),
        ],
      ),
    );
  }

  Widget _buildProfileTab() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // User Banner
        Center(
          child: Column(
            children: [
              const CircleAvatar(
                radius: 50,
                backgroundColor: Color(0xFFF43F5E),
                child: Icon(Icons.person, size: 60, color: Colors.white),
              ),
              const SizedBox(height: 16),
              const Text('Sarah (You)', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
              
              // Level and Streak Banner
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFFF43F5E).withValues(alpha: 0.2), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFF43F5E))),
                    child: const Text('Level 42', style: TextStyle(color: Color(0xFFF43F5E), fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.orange)),
                    child: const Row(
                      children: [
                        Icon(Icons.local_fire_department, color: Colors.orange, size: 16),
                        SizedBox(width: 4),
                        Text('15 Day Streak', style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.star, color: Colors.yellow, size: 20),
                  const SizedBox(width: 8),
                  const Text('9,500 XP', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(width: 16),
                  Container(
                    width: 150,
                    height: 8,
                    decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(4)),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: 0.95, // 9500 / 10000 to next level
                      child: Container(decoration: BoxDecoration(color: Colors.yellow, borderRadius: BorderRadius.circular(4))),
                    ),
                  )
                ],
              ),
            ],
          ),
        ),
        
        const SizedBox(height: 32),
        const Text('Achievements & Badges', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        
        // Badges Grid
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 3,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          children: [
            _buildBadge('Marvel Master', Icons.shield, 'LEGENDARY'),
            _buildBadge('Horror Expert', Icons.visibility, 'EPIC'),
            _buildBadge('100% Accuracy', Icons.verified, 'RARE'),
            _buildBadge('Daily Winner', Icons.emoji_events, 'RARE'),
            _buildBadge('First Steps', Icons.directions_walk, 'COMMON'),
            _buildBadge('Week Warrior', Icons.timer, 'EPIC'),
          ],
        ),
      ],
    );
  }

  Widget _buildBadge(String title, IconData icon, String rarity) {
    Color rarityColor;
    Color bgColor;
    
    switch (rarity) {
      case 'LEGENDARY': rarityColor = Colors.yellow; bgColor = Colors.yellow.withValues(alpha: 0.2); break;
      case 'EPIC': rarityColor = Colors.purpleAccent; bgColor = Colors.purple.withValues(alpha: 0.2); break;
      case 'RARE': rarityColor = Colors.lightBlueAccent; bgColor = Colors.blue.withValues(alpha: 0.2); break;
      case 'COMMON': default: rarityColor = Colors.white54; bgColor = Colors.white10; break;
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E2A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: rarityColor.withValues(alpha: 0.5), width: rarity == 'LEGENDARY' ? 3 : 1),
        boxShadow: rarity == 'LEGENDARY' ? [BoxShadow(color: Colors.yellow.withValues(alpha: 0.2), blurRadius: 10, spreadRadius: 2)] : [],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(shape: BoxShape.circle, color: bgColor),
            child: Icon(icon, color: rarityColor, size: 28),
          ),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _buildLeaderboardTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildFilterChip('Global', true),
              _buildFilterChip('United Kingdom', false),
              _buildFilterChip('Friends', false),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: 10,
            itemBuilder: (context, index) {
              final isMe = index == 2;
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: index == 0 ? Colors.yellow : index == 1 ? Colors.grey : index == 2 ? Colors.orange : Colors.white10,
                  child: Text('${index + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
                title: Text(isMe ? 'Sarah (You)' : 'Player ${index + 100}', style: TextStyle(color: isMe ? const Color(0xFFF43F5E) : Colors.white, fontWeight: FontWeight.bold)),
                subtitle: Text('Level ${100 - index}', style: const TextStyle(color: Colors.white54)),
                trailing: Text('${10000 - (index * 250)} XP', style: const TextStyle(color: Colors.yellow, fontWeight: FontWeight.bold, fontSize: 16)),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label, bool isSelected) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isSelected ? const Color(0xFFF43F5E) : Colors.white10,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildChallengesTab() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text('Today\'s AI Challenge', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Colors.purple, Colors.blue]),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.smart_toy, color: Colors.white),
                  SizedBox(width: 8),
                  Text('Generated just for you', style: TextStyle(color: Colors.white70)),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Complete 3 Action Quizzes', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('Reward: +200 XP', style: TextStyle(color: Colors.yellow, fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 24),
              LinearProgressIndicator(value: 0.33, backgroundColor: Colors.black26, color: Colors.white, minHeight: 8, borderRadius: BorderRadius.circular(4)),
              const SizedBox(height: 8),
              const Text('1 / 3 Completed', style: TextStyle(color: Colors.white)),
            ],
          ),
        ),
        
        const SizedBox(height: 32),
        const Text('Weekly Tournament', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E2A),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.red.withValues(alpha: 0.5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Marvel Week 🦸‍♂️', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('Top 100 players win a Premium Subscription!', style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () {},
                child: const Text('Enter Tournament', style: TextStyle(color: Colors.white)),
              )
            ],
          ),
        ),
      ],
    );
  }
}

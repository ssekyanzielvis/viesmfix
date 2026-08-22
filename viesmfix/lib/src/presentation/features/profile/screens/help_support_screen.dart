import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Help & Support', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.3)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('How can we help?', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                  SizedBox(height: 8),
                  Text(
                    'Welcome to the ViesMFix Help Center. Below you will find comprehensive guides on how to use every feature of the application.',
                    style: TextStyle(color: Colors.white70, height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            const Text('Application Guides', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 16),
            
            _buildExpansionTile(
              context,
              icon: Icons.home_outlined,
              title: 'Home & Content Discovery',
              content: '• The Home screen features personalized recommendations based on your Watch History.\n'
                       '• Use the top carousel to discover trending and featured content.\n'
                       '• Scroll down to explore rows organized by genres, continue watching, and new releases.\n'
                       '• Tap any movie or show to view its details, cast, and add it to your watchlist.',
            ),
            
            _buildExpansionTile(
              context,
              icon: Icons.live_tv_outlined,
              title: 'Live Sports & Watch Parties',
              content: '• Navigate to the "Live Sports" tab to see currently ongoing and upcoming matches.\n'
                       '• Live matches feature real-time score updates and streaming capabilities.\n'
                       '• Watch Parties: You can invite friends to watch a live game with you. Look for the "Start Watch Party" icon on any live event to sync your streams and chat.',
            ),

            _buildExpansionTile(
              context,
              icon: Icons.psychology_outlined,
              title: 'AI Hub (Movie DNA)',
              content: '• The AI Hub is your personal smart assistant for finding content.\n'
                       '• Ask the AI for specific recommendations (e.g., "Show me sci-fi movies from the 90s with a dark tone").\n'
                       '• The Movie DNA engine analyzes thousands of attributes to find the perfect match for your mood.',
            ),

            _buildExpansionTile(
              context,
              icon: Icons.emoji_events_outlined,
              title: 'Gamification & Leaderboards',
              content: '• Earn points by watching content, leaving reviews, and predicting sports outcomes.\n'
                       '• Check the Gamification Dashboard to see your current rank, badges, and achievements.\n'
                       '• Compete with friends on the global leaderboard to unlock exclusive Premium rewards.',
            ),

            _buildExpansionTile(
              context,
              icon: Icons.download_outlined,
              title: 'Offline Downloads',
              content: '• Before traveling, look for the download icon next to any movie or episode.\n'
                       '• Downloaded content can be found in the "My Stuff" > "Downloads" tab.\n'
                       '• Downloads automatically expire after 30 days or 48 hours after you press play.',
            ),

            _buildExpansionTile(
              context,
              icon: Icons.person_outline,
              title: 'Profile & Settings',
              content: '• Manage your account, avatar, and subscription from the User Profile screen.\n'
                       '• Your "My Stuff" dashboard holds all your personal data including Watch History, Favorites, and User Ratings.\n'
                       '• Use the Settings menu to customize app appearance, language, subtitles, and accessibility options.',
            ),
            
            const SizedBox(height: 48),
            
            // Contact Support
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Icon(Icons.support_agent, size: 48, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 16),
                  const Text('Still need help?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                  const SizedBox(height: 8),
                  const Text('Our support team is available 24/7.', style: TextStyle(color: Colors.white70), textAlign: TextAlign.center),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () {
                      context.push('/contact-support');
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                    ),
                    child: const Text('Contact Support'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildExpansionTile(BuildContext context, {required IconData icon, required String title, required String content}) {
    return Card(
      color: Theme.of(context).colorScheme.surface,
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.2)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
          iconColor: Theme.of(context).colorScheme.primary,
          collapsedIconColor: Colors.white54,
          childrenPadding: const EdgeInsets.only(left: 24, right: 24, bottom: 24, top: 8),
          children: [
            Text(
              content,
              style: const TextStyle(color: Colors.white70, height: 1.6, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../widgets/avatar_editor.dart';
import '../../../../core/themes/colors.dart';
import 'my_stuff_screen.dart';
import '../../../screens/settings_screen.dart';

import 'personal_info_screen.dart';
import 'subscription_screen.dart';
import 'help_support_screen.dart';

import 'package:go_router/go_router.dart';
import '../../../../core/router/app_router.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/widgets/auth_prompt_sheet.dart';
import '../../gamification/screens/gamification_dashboard.dart';
import '../../multimedia/screens/multimedia_hub_screen.dart';
import '../../community/screens/community_hub_screen.dart';

class UserProfileScreen extends ConsumerStatefulWidget {
  const UserProfileScreen({super.key});

  @override
  ConsumerState<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends ConsumerState<UserProfileScreen> {

  @override
  void initState() {
    super.initState();
  }

  void _onNavigateToMyStuff() {
    final isAuthenticated = ref.read(authStateProvider).isAuthenticated;
    if (!isAuthenticated) {
      AuthPromptSheet.show(context);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const MyStuffScreen()),
    );
  }

  void _onNavigateToPersonalInfo() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const PersonalInfoScreen()),
    );
  }

  void _onNavigateToSubscription() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const SubscriptionScreen()),
    );
  }

  void _onNavigateToSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const SettingsScreen()),
    );
  }

  void _onNavigateToHelp() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const HelpSupportScreen()),
    );
  }

  void _onNavigateToGamification() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const GamificationDashboard()),
    );
  }

  void _onNavigateToMultimediaHub() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const MultimediaHubScreen()),
    );
  }

  void _onNavigateToCommunityHub() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const CommunityHubScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final isAuthenticated = authState.isAuthenticated;
    final user = authState.userProfile;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Profile', style: TextStyle(fontWeight: FontWeight.bold)),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Header Profile Section
            Container(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  bottom: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                ),
              ),
              child: Column(
                children: [
                  AvatarEditor(
                    currentAvatarUrl: user?.avatarUrl,
                    size: 100,
                    onImageSelected: isAuthenticated ? (file) async {
                      try {
                        await ref.read(authStateProvider.notifier).updateAvatar(file);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Avatar updated successfully')),
                        );
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Failed to update avatar: $e')),
                        );
                      }
                    } : null,
                    onBytesSelected: isAuthenticated ? (bytes, fileName) async {
                      try {
                        final ext = fileName.split('.').last;
                        await ref.read(authStateProvider.notifier).updateAvatar(null, bytes: bytes, fileExtension: ext);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Avatar updated successfully')),
                        );
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Failed to update avatar: $e')),
                        );
                      }
                    } : null,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    user?.username ?? 'Guest',
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    user?.email ?? 'Sign in to sync your profile',
                    style: const TextStyle(fontSize: 14, color: Colors.white54),
                  ),
                  const SizedBox(height: 16),
                  if (isAuthenticated)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.workspace_premium, color: Theme.of(context).colorScheme.primary, size: 16),
                          const SizedBox(width: 8),
                          Text(
                            user?.preferences?['role'] == 'premium' ? 'Premium Member' : 'Free Member',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ElevatedButton(
                      onPressed: () => context.push(AppRoutes.login),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                      child: const Text('Sign In / Sign Up', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            ),
            
            // Menu Section
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 8, bottom: 8, top: 8),
                    child: Text('ACCOUNT', style: TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
                  ),
                  _buildMenuItem(
                    icon: Icons.movie_filter_outlined,
                    title: 'My Stuff',
                    subtitle: 'Watch history, downloads, and favorites',
                    onTap: _onNavigateToMyStuff,
                  ),
                  _buildMenuItem(
                    icon: Icons.groups_outlined,
                    title: 'Entertainment Community',
                    subtitle: 'Public collections, discussions, picks & profiles',
                    onTap: _onNavigateToCommunityHub,
                  ),
                  _buildMenuItem(
                    icon: Icons.library_music_outlined,
                    title: 'Multimedia Hub',
                    subtitle: 'Audiobooks, documentaries & digital books',
                    onTap: _onNavigateToMultimediaHub,
                  ),
                  _buildMenuItem(
                    icon: Icons.emoji_events_outlined,
                    title: 'Gamification & Rewards',
                    subtitle: 'XP, levels, streaks, quizzes & Free Watch Hours',
                    onTap: _onNavigateToGamification,
                  ),
                  if (isAuthenticated)
                    _buildMenuItem(
                      icon: Icons.manage_accounts_outlined,
                      title: 'Personal Info',
                      subtitle: 'Update your email and password',
                      onTap: _onNavigateToPersonalInfo,
                    ),
                  _buildMenuItem(
                    icon: Icons.subscriptions_outlined,
                    title: 'Subscription & Plans',
                    subtitle: 'Free, Silver, Gold, Diamond & Family • MoMo, Airtel & Cards',
                    onTap: _onNavigateToSubscription,
                  ),
                  const SizedBox(height: 16),
                  const Padding(
                    padding: EdgeInsets.only(left: 8, bottom: 8, top: 8),
                    child: Text('PREFERENCES', style: TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
                  ),
                  _buildMenuItem(
                    icon: Icons.settings_outlined,
                    title: 'App Settings',
                    subtitle: 'Theme, language, and display',
                    onTap: _onNavigateToSettings,
                  ),
                  _buildMenuItem(
                    icon: Icons.help_outline,
                    title: 'Help & Support',
                    subtitle: 'FAQ and contact us',
                    onTap: _onNavigateToHelp,
                  ),
                  const SizedBox(height: 24),
                  if (isAuthenticated)
                    _buildMenuItem(
                      icon: Icons.logout,
                      title: 'Log Out',
                      titleColor: errorRed,
                      iconColor: errorRed,
                      onTap: () async {
                        try {
                          await ref.read(authStateProvider.notifier).signOut();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Logged out successfully')),
                          );
                        } catch (e) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Error logging out: $e')),
                          );
                        }
                      },
                    ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
    Color? iconColor,
    Color? titleColor,
  }) {
    return Card(
      color: Colors.white.withValues(alpha: 0.05),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: (iconColor ?? Theme.of(context).colorScheme.primary).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: iconColor ?? Theme.of(context).colorScheme.primary),
        ),
        title: Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: titleColor ?? Colors.white)),
        subtitle: subtitle != null ? Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 12)) : null,
        trailing: const Icon(Icons.chevron_right, color: Colors.white38),
        onTap: onTap,
      ),
    );
  }
}

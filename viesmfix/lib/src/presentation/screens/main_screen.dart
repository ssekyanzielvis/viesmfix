import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/widgets/responsive_builder.dart';
import '../widgets/app_navigation.dart';
import '../features/home/screens/home_screen.dart';
import '../features/search/screens/search_screen.dart';
import '../features/live/screens/live_hub_screen.dart';
import '../features/profile/screens/my_stuff_screen.dart';
import '../features/watchlist/screens/watchlist_screen.dart';
import '../features/gamification/screens/gamification_dashboard.dart';
import '../features/movie_dna/screens/movie_dna_screen.dart';
import '../features/profile/screens/user_profile_screen.dart';
import '../features/auth/providers/auth_provider.dart';
import '../features/auth/widgets/auth_prompt_sheet.dart';
import 'news_screen.dart';
import 'settings_screen.dart';

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key});

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen> {
  int _currentIndex = 0;

  final List<Widget> _screens = [
    const HomeScreen(),
    const SearchScreen(),
    const LiveHubScreen(),
    const NewsScreen(),
    const MovieDNAScreen(),
    const WatchlistScreen(),
    const MyStuffScreen(), // Replace Downloads placeholder with MyStuffScreen
    const GamificationDashboard(),
    const UserProfileScreen(), // Replace ProfileScreen with UserProfileScreen
    const SettingsScreen(),
  ];

  int get _bottomNavIndex {
    switch (_currentIndex) {
      case 0: return 0; // Home
      case 1: return 1; // Search
      case 2: return 2; // Live
      case 3: return 3; // News
      case 5: return 4; // Watchlist
      case 6: return 5; // Downloads
      case 4: return 6; // AI Hub
      case 8: return 7; // Profile
      default: return 0;
    }
  }

  void _onBottomNavTapped(int index) {
    int targetIndex = 0;
    switch (index) {
      case 0: targetIndex = 0; break;
      case 1: targetIndex = 1; break;
      case 2: targetIndex = 2; break;
      case 3: targetIndex = 3; break;
      case 4: targetIndex = 5; break; // Watchlist
      case 5: targetIndex = 6; break; // Route Downloads to MyStuffScreen
      case 6: targetIndex = 4; break;
      case 7: targetIndex = 8; break; // Profile to UserProfileScreen
    }

    // Auth Guard for gated sections
    final isAuthenticated = ref.read(authStateProvider).isAuthenticated;
    if ((targetIndex == 5 || targetIndex == 6) && !isAuthenticated) {
      AuthPromptSheet.show(context);
      return;
    }

    setState(() => _currentIndex = targetIndex);
  }

  void _onSideNavTapped(int index) {
    // Auth Guard for gated sections
    final isAuthenticated = ref.read(authStateProvider).isAuthenticated;
    if ((index == 5 || index == 6) && !isAuthenticated) {
      AuthPromptSheet.show(context);
      return;
    }
    
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return ResponsiveBuilder(
      mobile: (context, constraints) => Scaffold(
        body: _screens[_currentIndex], 
        bottomNavigationBar: AppBottomNavigation(
          currentIndex: _bottomNavIndex,
          onTap: _onBottomNavTapped,
        ),
      ),
      tablet: (context, constraints) => Scaffold(
        body: Row(
          children: [
            AppSideNav(
              currentIndex: _currentIndex,
              onTap: _onSideNavTapped,
            ),
            Expanded(child: _screens[_currentIndex]),
          ],
        ),
      ),
      desktop: (context, constraints) => Scaffold(
        body: Row(
          children: [
            AppSideNav(
              currentIndex: _currentIndex,
              onTap: _onSideNavTapped,
            ),
            Expanded(child: _screens[_currentIndex]),
          ],
        ),
      ),
    );
  }
}

class _PlaceholderScreen extends StatelessWidget {
  final String title;
  final IconData icon;
  
  const _PlaceholderScreen({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 64,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              '$title Coming Soon',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ],
        ),
      ),
    );
  }
}

class _WatchlistPlaceholder extends StatelessWidget {
  const _WatchlistPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Watchlist')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.bookmark_outline,
              size: 64,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'Watchlist Coming Soon',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Save your favorite movies here',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

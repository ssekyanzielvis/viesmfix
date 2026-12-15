import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/widgets/responsive_builder.dart';
import '../widgets/app_navigation.dart';
import '../features/home/screens/home_screen.dart';
import '../features/movie/screens/movies_catalog_screen.dart';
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
import '../features/notifications/screens/notifications_screen.dart';
import '../features/profile/screens/contact_support_screen.dart';

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key});

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen> {
  int _currentIndex = 0;

  List<Widget> get _screens => const [
    HomeScreen(),
    MoviesCatalogScreen(),
    SearchScreen(),
    LiveHubScreen(),
    NewsScreen(),
    MovieDNAScreen(),
    WatchlistScreen(),
    MyStuffScreen(), // Replace Downloads placeholder with MyStuffScreen
    GamificationDashboard(),
    UserProfileScreen(), // Replace ProfileScreen with UserProfileScreen
    SettingsScreen(),
    NotificationsScreen(),
    ContactSupportScreen(),
  ];

  int get _bottomNavIndex {
    switch (_currentIndex) {
      case 0:
        return 0; // Home
      case 1:
        return 1; // Movies
      case 2:
        return 2; // Search
      case 3:
        return 3; // Live Sports
      case 8:
        return 4; // Gamification (Rewards)
      case 4:
        return 5; // News
      case 6:
        return 6; // Watchlist
      case 7:
        return 7; // Downloads
      case 5:
        return 8; // AI Hub
      case 9:
        return 9; // Profile
      case 10:
        return 10; // Settings
      case 11:
        return 11; // Notifications
      case 12:
        return 12; // Feedback
      default:
        return 0;
    }
  }

  void _onBottomNavTapped(int index) {
    int targetIndex = 0;
    switch (index) {
      case 0:
        targetIndex = 0;
        break; // Home
      case 1:
        targetIndex = 1;
        break; // Movies
      case 2:
        targetIndex = 2;
        break; // Search
      case 3:
        targetIndex = 3;
        break; // Live Sports
      case 4:
        targetIndex = 8;
        break; // Gamification (Rewards)
      case 5:
        targetIndex = 4;
        break; // News
      case 6:
        targetIndex = 6;
        break; // Watchlist
      case 7:
        targetIndex = 7;
        break; // Route Downloads to MyStuffScreen
      case 8:
        targetIndex = 5;
        break; // AI Hub
      case 9:
        targetIndex = 9;
        break; // Profile to UserProfileScreen
      case 10:
        targetIndex = 10;
        break; // Settings
      case 11:
        targetIndex = 11;
        break; // Notifications
      case 12:
        targetIndex = 12;
        break; // Feedback
    }

    // Auth Guard for gated sections
    final isAuthenticated = ref.read(authStateProvider).isAuthenticated;
    if ((targetIndex == 6 || targetIndex == 7) && !isAuthenticated) {
      AuthPromptSheet.show(context);
      return;
    }

    setState(() => _currentIndex = targetIndex);
  }

  void _onSideNavTapped(int index) {
    // Auth Guard for gated sections
    final isAuthenticated = ref.read(authStateProvider).isAuthenticated;
    if ((index == 6 || index == 7) && !isAuthenticated) {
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
            AppSideNav(currentIndex: _currentIndex, onTap: _onSideNavTapped),
            Expanded(child: _screens[_currentIndex]),
          ],
        ),
      ),
      desktop: (context, constraints) => Scaffold(
        body: Row(
          children: [
            AppSideNav(currentIndex: _currentIndex, onTap: _onSideNavTapped),
            Expanded(child: _screens[_currentIndex]),
          ],
        ),
      ),
    );
  }
}

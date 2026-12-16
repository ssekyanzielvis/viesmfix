import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/themes/colors.dart';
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
import '../features/profile/screens/subscription_screen.dart';
import '../features/auth/providers/auth_provider.dart';
import '../features/auth/widgets/auth_prompt_sheet.dart';
import '../features/explore/screens/explore_screen.dart';
import '../features/discovery/screens/unified_discovery_screen.dart';
import '../features/series/screens/series_discover_screen.dart';
import '../features/multimedia/screens/multimedia_hub_screen.dart';
import '../features/community/screens/community_hub_screen.dart';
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
  final GlobalKey<ScaffoldState> _mobileScaffoldKey = GlobalKey<ScaffoldState>();
  int _currentIndex = 0;

  void _openMobileSidebar() {
    _mobileScaffoldKey.currentState?.openDrawer();
  }

  List<Widget> get _screens => [
    HomeScreen(onOpenSidebar: _openMobileSidebar),
    const MoviesCatalogScreen(),
    const SearchScreen(),
    const LiveHubScreen(),
    const NewsScreen(),
    const MovieDNAScreen(),
    const WatchlistScreen(),
    const MyStuffScreen(),
    const GamificationDashboard(),
    const UserProfileScreen(),
    const SettingsScreen(),
    const NotificationsScreen(),
    const ContactSupportScreen(),
  ];

  void _selectTab(int index) {
    final isAuthenticated = ref.read(authStateProvider).isAuthenticated;
    if ((index == 6 || index == 7) && !isAuthenticated) {
      AuthPromptSheet.show(context);
      return;
    }
    setState(() => _currentIndex = index);
  }

  void _pushFromDrawer(Widget screen) {
    Navigator.of(context).pop();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  void _selectFromDrawer(int index) {
    Navigator.of(context).pop();
    _selectTab(index);
  }

  Widget _buildDrawerSection(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white38,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _buildDrawerNavTile({
    required IconData icon,
    required String title,
    String? subtitle,
    Color? accentColor,
    bool isSelected = false,
    int badgeCount = 0,
    required VoidCallback onTap,
  }) {
    final Color color = accentColor ?? primaryPurpleLight;
    final ShapeBorder tileShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: isSelected
          ? BorderSide(color: primaryPurpleLight.withValues(alpha: 0.45))
          : BorderSide.none,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
      child: Material(
        color: isSelected
            ? primaryPurple.withValues(alpha: 0.22)
            : Colors.transparent,
        shape: tileShape,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
          shape: tileShape,
          leading: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: (isSelected ? primaryPurple : color).withValues(alpha: isSelected ? 0.35 : 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon,
              size: 18,
              color: isSelected ? Colors.white : color,
            ),
          ),
          title: Text(
            title,
            style: TextStyle(
              color: isSelected ? Colors.white : Colors.white.withValues(alpha: 0.9),
              fontSize: 13.5,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          subtitle: subtitle != null
              ? Text(
                  subtitle,
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              : null,
          trailing: badgeCount > 0
              ? Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: errorRed,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badgeCount > 99 ? '99+' : '$badgeCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
              : (isSelected
                  ? const Icon(Icons.circle, size: 7, color: primaryPurpleLight)
                  : const Icon(Icons.chevron_right_rounded, color: Colors.white24, size: 17)),
          onTap: onTap,
        ),
      ),
    );
  }

  Widget _buildUnifiedSidebarDrawer(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final user = authState.userProfile;
    final notificationsState = ref.watch(notificationsProvider);
    int unreadCount = 0;
    if (notificationsState.hasValue) {
      unreadCount = notificationsState.value!
          .where((n) => n['is_read'] != true)
          .length;
    }

    return Drawer(
      backgroundColor: const Color(0xFF0E0D16),
      surfaceTintColor: Colors.transparent,
      width: 298,
      child: SafeArea(
        child: Column(
          children: [
            // Branded Header
            Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 10, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    primaryPurple.withValues(alpha: 0.30),
                    const Color(0xFF0E0D16),
                  ],
                ),
                border: Border(
                  bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [primaryPurple, Color(0xFF9333EA)],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.movie_filter_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ViesMFix',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                          ),
                        ),
                        Text(
                          authState.isAuthenticated
                              ? (user?.username ?? user?.email ?? 'Signed-in Member')
                              : 'Guest Explorer',
                          style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close Sidebar',
                    icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // All AppBar + BottomBar Navigation Shifted into Unified Sidebar
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                children: [
                  _buildDrawerSection('DISCOVER & STREAM'),
                  _buildDrawerNavTile(
                    icon: Icons.home_rounded,
                    title: 'Home',
                    subtitle: 'Personalized cinema & spotlight',
                    isSelected: _currentIndex == 0,
                    onTap: () => _selectFromDrawer(0),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.movie_outlined,
                    title: 'Movies',
                    subtitle: 'Full movies catalog',
                    isSelected: _currentIndex == 1,
                    onTap: () => _selectFromDrawer(1),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.tv_rounded,
                    title: 'TV Series & Episodes',
                    subtitle: 'Seasons, episodes & recaps',
                    accentColor: const Color(0xFFA78BFA),
                    onTap: () => _pushFromDrawer(const SeriesDiscoverScreen()),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.search_rounded,
                    title: 'Search',
                    subtitle: 'Titles, cast & smart search',
                    accentColor: const Color(0xFF38BDF8),
                    isSelected: _currentIndex == 2,
                    onTap: () => _selectFromDrawer(2),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.tune_rounded,
                    title: 'Explore & Filters',
                    subtitle: 'Genre, year, country & rating',
                    accentColor: primaryPurpleLight,
                    onTap: () => _pushFromDrawer(const ExploreScreen()),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.explore_outlined,
                    title: 'Unified Discovery',
                    subtitle: 'Playable catalog & alerts',
                    accentColor: const Color(0xFF34D399),
                    onTap: () => _pushFromDrawer(const UnifiedDiscoveryScreen()),
                  ),

                  _buildDrawerSection('LIVE & MEDIA'),
                  _buildDrawerNavTile(
                    icon: Icons.live_tv_rounded,
                    title: 'Live Sports & TV',
                    subtitle: 'Live scores, fixtures & broadcasts',
                    accentColor: const Color(0xFF10B981),
                    isSelected: _currentIndex == 3,
                    onTap: () => _selectFromDrawer(3),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.newspaper_rounded,
                    title: 'News',
                    subtitle: 'Entertainment, cinema & sports news',
                    accentColor: const Color(0xFF60A5FA),
                    isSelected: _currentIndex == 4,
                    onTap: () => _selectFromDrawer(4),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.library_music_outlined,
                    title: 'Multimedia Hub',
                    subtitle: 'Audiobooks, documentaries & e-books',
                    accentColor: const Color(0xFFF472B6),
                    onTap: () => _pushFromDrawer(const MultimediaHubScreen()),
                  ),

                  _buildDrawerSection('AI & COMMUNITY'),
                  _buildDrawerNavTile(
                    icon: Icons.auto_awesome_rounded,
                    title: 'Vies AI Hub & Movie DNA',
                    subtitle: 'Gemini chat, Deep Dive & Watch Plan',
                    accentColor: const Color(0xFF818CF8),
                    isSelected: _currentIndex == 5,
                    onTap: () => _selectFromDrawer(5),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.groups_outlined,
                    title: 'Entertainment Community',
                    subtitle: 'Collections, discussions & profiles',
                    accentColor: const Color(0xFF2DD4BF),
                    onTap: () => _pushFromDrawer(const CommunityHubScreen()),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.emoji_events_rounded,
                    title: 'Quizzes & Rewards',
                    subtitle: 'XP, badges & watch-hour rewards',
                    accentColor: const Color(0xFFF59E0B),
                    isSelected: _currentIndex == 8,
                    onTap: () => _selectFromDrawer(8),
                  ),

                  _buildDrawerSection('MY STUFF & ACCOUNT'),
                  _buildDrawerNavTile(
                    icon: Icons.bookmark_outline_rounded,
                    title: 'Watchlist',
                    subtitle: 'Saved movies & series',
                    accentColor: const Color(0xFFC084FC),
                    isSelected: _currentIndex == 6,
                    onTap: () => _selectFromDrawer(6),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.download_outlined,
                    title: 'Downloads & History',
                    subtitle: 'Offline titles, favorites & history',
                    accentColor: const Color(0xFF38BDF8),
                    isSelected: _currentIndex == 7,
                    onTap: () => _selectFromDrawer(7),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.person_outline_rounded,
                    title: 'Profile',
                    subtitle: 'Account & personal info',
                    accentColor: Colors.white70,
                    isSelected: _currentIndex == 9,
                    onTap: () => _selectFromDrawer(9),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.workspace_premium_outlined,
                    title: 'Subscription & Plans',
                    subtitle: 'Free, Silver, Gold, Diamond & Family',
                    accentColor: const Color(0xFFFBBF24),
                    onTap: () => _pushFromDrawer(const SubscriptionScreen()),
                  ),

                  _buildDrawerSection('ALERTS & SETTINGS'),
                  _buildDrawerNavTile(
                    icon: Icons.notifications_outlined,
                    title: 'Notifications',
                    subtitle: unreadCount > 0
                        ? '$unreadCount unread alert${unreadCount == 1 ? '' : 's'}'
                        : 'Releases & system updates',
                    accentColor: const Color(0xFFFB7185),
                    isSelected: _currentIndex == 11,
                    badgeCount: unreadCount,
                    onTap: () => _selectFromDrawer(11),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.settings_outlined,
                    title: 'Settings',
                    subtitle: 'Theme, language & playback',
                    accentColor: Colors.white60,
                    isSelected: _currentIndex == 10,
                    onTap: () => _selectFromDrawer(10),
                  ),
                  _buildDrawerNavTile(
                    icon: Icons.feedback_outlined,
                    title: 'Feedback & Support',
                    subtitle: 'Help center & contact support',
                    accentColor: Colors.white60,
                    isSelected: _currentIndex == 12,
                    onTap: () => _selectFromDrawer(12),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ResponsiveBuilder(
      mobile: (context, constraints) => Scaffold(
        key: _mobileScaffoldKey,
        drawer: _buildUnifiedSidebarDrawer(context),
        drawerEdgeDragWidth: 48,
        body: Stack(
          children: [
            _screens[_currentIndex],
            // Discreet left-edge Sidebar handle on non-Home tabs so switching screens
            // is always 1 tap or 1 edge-swipe away without any bottom bar clutter.
            if (_currentIndex != 0)
              Positioned(
                left: 0,
                top: MediaQuery.sizeOf(context).height * 0.44,
                child: Tooltip(
                  message: 'Open Navigation Sidebar',
                  child: GestureDetector(
                    onTap: _openMobileSidebar,
                    onHorizontalDragEnd: (details) {
                      if ((details.primaryVelocity ?? 0) > 80) {
                        _openMobileSidebar();
                      }
                    },
                    child: Container(
                      width: 24,
                      height: 56,
                      decoration: BoxDecoration(
                        color: const Color(0xFF141222).withValues(alpha: 0.88),
                        borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(14),
                        ),
                        border: Border(
                          top: BorderSide(color: primaryPurpleLight.withValues(alpha: 0.45)),
                          right: BorderSide(color: primaryPurpleLight.withValues(alpha: 0.45)),
                          bottom: BorderSide(color: primaryPurpleLight.withValues(alpha: 0.45)),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.4),
                            blurRadius: 8,
                            offset: const Offset(2, 0),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.menu_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      tablet: (context, constraints) => Scaffold(
        body: Row(
          children: [
            AppSideNav(currentIndex: _currentIndex, onTap: _selectTab),
            Expanded(child: _screens[_currentIndex]),
          ],
        ),
      ),
      desktop: (context, constraints) => Scaffold(
        body: Row(
          children: [
            AppSideNav(currentIndex: _currentIndex, onTap: _selectTab),
            Expanded(child: _screens[_currentIndex]),
          ],
        ),
      ),
    );
  }
}

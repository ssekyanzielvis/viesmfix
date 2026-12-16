import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/navigation/content_navigator.dart';
import '../../../../core/themes/colors.dart';
import '../../../../core/utils/image_utils.dart';
import '../../../../data/mappers/movie_mapper.dart';
import '../../../../domain/entities/movie_entity.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../../../services/api/tmdb_service.dart';
import '../../../providers/movie_providers.dart';
import '../../../widgets/loading_shimmer.dart';
import '../../../widgets/movie_card.dart';
import '../../movie/screens/movie_player_screen.dart';
import '../../movie/screens/movies_catalog_screen.dart';
import '../../movie_dna/screens/movie_dna_screen.dart';
import '../../explore/screens/explore_screen.dart';
import '../../series/screens/episode_player_screen.dart';
import '../../multimedia/screens/multimedia_hub_screen.dart';
import '../../notifications/screens/notifications_screen.dart';
import '../../profile/screens/user_profile_screen.dart';
import '../../search/screens/search_screen.dart';
import '../../discovery/screens/unified_discovery_screen.dart';
import '../../series/screens/series_discover_screen.dart';
import '../../gamification/screens/gamification_dashboard.dart';
import '../../community/screens/community_hub_screen.dart';
import '../../profile/screens/subscription_screen.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../screens/settings_screen.dart';

final homePersonalizedDnaProvider =
    FutureProvider<Map<String, dynamic>>((ref) async {
      final api = BackendApiService.instance;
      final res = await Future.wait<Map<String, dynamic>>([
        api.getViesAiMovieDna().catchError((_) => <String, dynamic>{}),
        api.getSmartRecommendationsForYou(limit: 12).catchError((_) => <String, dynamic>{}),
      ]);
      final dnaBundle = Map<String, dynamic>.from(res[0]);
      final smartBundle = res[1];
      final smartRecs = (smartBundle['recommendations'] as List?) ?? const [];
      if (smartRecs.isNotEmpty) {
        dnaBundle['recommendations'] = smartRecs;
        dnaBundle['dominant_clusters'] = smartBundle['dominant_clusters'];
        dnaBundle['signal_summary'] = smartBundle['signal_summary'];
      }
      return dnaBundle;
    });

final homeSmartCollectionsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
      return BackendApiService.instance.getSmartCollections();
    });

final homeContinueWatchingProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
      final api = BackendApiService.instance;
      final results = await Future.wait<List<Map<String, dynamic>>>([
        api.getUserHistory().catchError((_) => <Map<String, dynamic>>[]),
        api.getSeriesContinueWatching().catchError((_) => <Map<String, dynamic>>[]),
      ]);
      final merged = <Map<String, dynamic>>[];
      for (final ep in results[1]) {
        merged.add({...ep, '_item_kind': 'series_episode'});
      }
      for (final mv in results[0]) {
        final pos = (mv['current_position'] as num?)?.toInt() ?? 0;
        final dur = (mv['duration'] as num?)?.toInt() ?? 1;
        final pct = dur > 0 ? (pos / dur).clamp(0.0, 1.0) : 0.0;
        if (pct < 0.95) {
          merged.add({
            ...mv,
            '_item_kind': 'movie',
            'progress_percent': (pct * 100).round(),
          });
        }
      }
      return merged.take(12).toList();
    });

final homeBecauseYouWatchedProvider =
    FutureProvider<Map<String, dynamic>?>((ref) async {
      final api = BackendApiService.instance;
      int? anchorId;
      String? anchorTitle;
      try {
        final history = await api.getUserHistory();
        if (history.isNotEmpty) {
          anchorId = (history.first['movie_id'] as num?)?.toInt();
          anchorTitle = history.first['title']?.toString();
        }
      } catch (_) {}
      if (anchorId == null) {
        try {
          final favs = await api.getUserFavorites();
          if (favs.isNotEmpty) {
            anchorId = (favs.first['id'] as num?)?.toInt();
            anchorTitle = favs.first['title']?.toString();
          }
        } catch (_) {}
      }
      if (anchorId == null || anchorId <= 0) return null;
      final tmdb = TMDBService();
      var resp = await tmdb.getMovieRecommendations(anchorId);
      if (resp.results.isEmpty) {
        try {
          final det = await tmdb.getMovieDetails(anchorId);
          if (det.similar?.results.isNotEmpty == true) {
            resp = det.similar!;
          }
          anchorTitle ??= det.title;
        } catch (_) {}
      }
      if (resp.results.isEmpty) return null;
      return {
        'anchor_title': anchorTitle ?? 'your recent watch',
        'movies': MovieMapper.fromTMDBModelList(resp.results.take(14).toList()),
      };
    });

class HomeHubState {
  final String mediaType; // 'all', 'movie', 'tv'
  final String selectedGroup; // 'ALL' or group name
  final String countryCode; // 'ALL', 'UG', 'NG', 'US', 'IN', etc.
  final String ageRating; // 'all', 'family', 'pg', '16+', '18+'
  final String sortBy;

  const HomeHubState({
    this.mediaType = 'all',
    this.selectedGroup = 'ALL',
    this.countryCode = 'ALL',
    this.ageRating = 'all',
    this.sortBy = 'popularity.desc',
  });

  HomeHubState copyWith({
    String? mediaType,
    String? selectedGroup,
    String? countryCode,
    String? ageRating,
    String? sortBy,
  }) {
    return HomeHubState(
      mediaType: mediaType ?? this.mediaType,
      selectedGroup: selectedGroup ?? this.selectedGroup,
      countryCode: countryCode ?? this.countryCode,
      ageRating: ageRating ?? this.ageRating,
      sortBy: sortBy ?? this.sortBy,
    );
  }
}

final homeHubStateProvider = StateProvider<HomeHubState>(
  (ref) => const HomeHubState(),
);

const List<Map<String, dynamic>> _kHubGroups = [
  {'id': 'ALL', 'label': 'All 39 Rows', 'icon': Icons.auto_awesome_mosaic_rounded},
  {'id': 'Featured & Format', 'label': 'Featured & Series', 'icon': Icons.local_fire_department_rounded},
  {'id': 'Regional & Cultural', 'label': 'Local, Afro, Nollywood & Global', 'icon': Icons.public_rounded},
  {'id': 'Action & Martial Arts', 'label': 'Action, Kung Fu & War', 'icon': Icons.sports_martial_arts_rounded},
  {'id': 'Sci-Fi, Fantasy & Supernatural', 'label': 'Sci-Fi, Fantasy, Witches & Horror', 'icon': Icons.rocket_launch_rounded},
  {'id': 'Drama, Romance & Suspense', 'label': 'Drama, High School, Romance & Crime', 'icon': Icons.theater_comedy_rounded},
  {'id': 'Knowledge, Faith & Society', 'label': 'Business, Political, Faith & Docs', 'icon': Icons.lightbulb_rounded},
];

class HomeScreen extends ConsumerStatefulWidget {
  final VoidCallback? onOpenSidebar;

  const HomeScreen({super.key, this.onOpenSidebar});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final PageController _heroPageController = PageController();
  final ValueNotifier<int> _heroIndexNotifier = ValueNotifier<int>(0);
  Timer? _heroTimer;
  int _visibleRowCount = 6;
  int _heroCount = 1;

  @override
  void initState() {
    super.initState();
    _heroTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted || !_heroPageController.hasClients || _heroCount <= 1) return;
      final nextPage = (_heroIndexNotifier.value + 1) % _heroCount;
      _heroPageController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _heroTimer?.cancel();
    _heroIndexNotifier.dispose();
    _heroPageController.dispose();
    super.dispose();
  }

  Future<bool> _confirmAdult18Access(BuildContext context) async {
    final alreadyVerified = ref.read(adult18VerifiedProvider);
    if (alreadyVerified) return true;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFDC2626), width: 1.2),
        ),
        title: const Row(
          children: [
            Icon(Icons.eighteen_up_rating, color: Color(0xFFEF4444), size: 30),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                '18+ Age Verification & Parental Guidance',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: const Text(
          'This section or title contains mature content intended strictly for viewers aged 18 and above.\n\n'
          'Please confirm that you are at least 18 years old or have parental permission to proceed.',
          style: TextStyle(color: Colors.white70, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Cancel (Keep Safe Mode)',
              style: TextStyle(color: Colors.white70),
            ),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.verified_user, size: 18),
            label: const Text('I am 18 or Older'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      ref.read(adult18VerifiedProvider.notifier).state = true;
      return true;
    }
    return false;
  }

  Future<void> _openMovieOrSeries(
    BuildContext context,
    MovieEntity movie,
  ) async {
    if (movie.isAdult18Plus) {
      final ok = await _confirmAdult18Access(context);
      if (!ok || !context.mounted) return;
    }
    await ContentNavigator.openEntity(context, movie);
  }

  void _openCategoryFullScreen(
    BuildContext context,
    CatalogCategoryItem category,
    HomeHubState hubState,
  ) {
    ref.read(catalogFilterProvider.notifier).state = CatalogFilterState(
      categoryId: category.id,
      mediaType: category.id == 'series' ? 'tv' : hubState.mediaType,
      countryCode: hubState.countryCode,
      ageRating: hubState.ageRating,
      sortBy: hubState.sortBy,
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const MoviesCatalogScreen(),
      ),
    );
  }

  Widget _buildTopBarIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    Color? iconColor,
    bool isActive = false,
    int badgeCount = 0,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(19),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: isActive
                ? primaryPurple.withValues(alpha: 0.85)
                : Colors.black.withValues(alpha: 0.45),
            shape: BoxShape.circle,
            border: Border.all(
              color: isActive
                  ? primaryPurpleLight
                  : Colors.white.withValues(alpha: 0.16),
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Icon(icon, size: 20, color: iconColor ?? Colors.white),
              if (badgeCount > 0)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: errorRed,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.black, width: 1.2),
                    ),
                    child: Text(
                      badgeCount > 9 ? '9+' : '$badgeCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDrawerSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Text(
        title,
        style: const TextStyle(
          color: Colors.white38,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _buildDrawerTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    String? subtitle,
    Color? iconColor,
    int badgeCount = 0,
    required VoidCallback onTap,
  }) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: (iconColor ?? primaryPurpleLight).withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 19, color: iconColor ?? primaryPurpleLight),
      ),
      title: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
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
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            )
          : const Icon(Icons.chevron_right_rounded, color: Colors.white24, size: 18),
      onTap: () {
        Navigator.of(context).pop();
        onTap();
      },
    );
  }

  Widget _buildSidebarDrawer(
    BuildContext context,
    void Function(Widget screen) pushScreen,
  ) {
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
      width: 296,
      child: SafeArea(
        child: Column(
          children: [
            // Branded Cinematic Sidebar Header
            Container(
              padding: const EdgeInsets.fromLTRB(16, 18, 12, 16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    primaryPurple.withValues(alpha: 0.28),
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
                    tooltip: 'Close Menu',
                    icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Scrollable Sidebar Items
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                children: [
                  _buildDrawerSectionHeader('DISCOVER & STREAM'),
                  _buildDrawerTile(
                    context: context,
                    icon: Icons.search_rounded,
                    title: 'Search',
                    subtitle: 'Movies, series, cast & natural queries',
                    iconColor: const Color(0xFF38BDF8),
                    onTap: () => pushScreen(const SearchScreen()),
                  ),
                  _buildDrawerTile(
                    context: context,
                    icon: Icons.tune_rounded,
                    title: 'Explore & Filters',
                    subtitle: 'Genre, year, country, rating & runtime',
                    iconColor: primaryPurpleLight,
                    onTap: () => pushScreen(const ExploreScreen()),
                  ),
                  _buildDrawerTile(
                    context: context,
                    icon: Icons.explore_outlined,
                    title: 'Unified Discovery',
                    subtitle: 'Playable catalog & availability alerts',
                    iconColor: const Color(0xFF34D399),
                    onTap: () => pushScreen(const UnifiedDiscoveryScreen()),
                  ),
                  _buildDrawerTile(
                    context: context,
                    icon: Icons.live_tv_outlined,
                    title: 'TV Series & Episodes',
                    subtitle: 'Seasons, episode picker & recaps',
                    iconColor: const Color(0xFFA78BFA),
                    onTap: () => pushScreen(const SeriesDiscoverScreen()),
                  ),
                  _buildDrawerTile(
                    context: context,
                    icon: Icons.library_music_outlined,
                    title: 'Multimedia Hub',
                    subtitle: 'Audiobooks, documentaries & e-books',
                    iconColor: const Color(0xFFF472B6),
                    onTap: () => pushScreen(const MultimediaHubScreen()),
                  ),

                  _buildDrawerSectionHeader('INTELLIGENCE & COMMUNITY'),
                  _buildDrawerTile(
                    context: context,
                    icon: Icons.auto_awesome_rounded,
                    title: 'Vies AI Hub & Movie DNA',
                    subtitle: 'Gemini assistant, Deep Dive & Watch Plan',
                    iconColor: const Color(0xFF818CF8),
                    onTap: () => pushScreen(const MovieDNAScreen()),
                  ),
                  _buildDrawerTile(
                    context: context,
                    icon: Icons.groups_outlined,
                    title: 'Entertainment Community',
                    subtitle: 'Collections, discussions & public profiles',
                    iconColor: const Color(0xFF2DD4BF),
                    onTap: () => pushScreen(const CommunityHubScreen()),
                  ),
                  _buildDrawerTile(
                    context: context,
                    icon: Icons.emoji_events_rounded,
                    title: 'Quizzes & Rewards',
                    subtitle: 'XP, badges, trivia & watch-hour rewards',
                    iconColor: const Color(0xFFF59E0B),
                    onTap: () => pushScreen(const GamificationDashboard()),
                  ),

                  _buildDrawerSectionHeader('ACCOUNT & ALERTS'),
                  _buildDrawerTile(
                    context: context,
                    icon: Icons.notifications_outlined,
                    title: 'Notifications',
                    subtitle: unreadCount > 0
                        ? '$unreadCount unread alert${unreadCount == 1 ? '' : 's'}'
                        : 'Releases, episodes & system alerts',
                    iconColor: const Color(0xFFFB7185),
                    badgeCount: unreadCount,
                    onTap: () => pushScreen(const NotificationsScreen()),
                  ),
                  _buildDrawerTile(
                    context: context,
                    icon: Icons.person_outline_rounded,
                    title: 'My Profile',
                    subtitle: 'Account, watch history & downloads',
                    iconColor: Colors.white70,
                    onTap: () => pushScreen(const UserProfileScreen()),
                  ),
                  _buildDrawerTile(
                    context: context,
                    icon: Icons.workspace_premium_outlined,
                    title: 'Subscription & Plans',
                    subtitle: 'Free, Silver, Gold, Diamond & Family',
                    iconColor: const Color(0xFFFBBF24),
                    onTap: () => pushScreen(const SubscriptionScreen()),
                  ),
                  _buildDrawerTile(
                    context: context,
                    icon: Icons.settings_outlined,
                    title: 'App Settings',
                    subtitle: 'Theme, language & playback preferences',
                    iconColor: Colors.white60,
                    onTap: () => pushScreen(const SettingsScreen()),
                  ),
                  const SizedBox(height: 12),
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
    final hubState = ref.watch(homeHubStateProvider);
    final heroRowAsync = ref.watch(
      heroSpotlightMoviesProvider(
        HomeRowRequest(
          categoryId: 'trending',
          mediaType: hubState.mediaType,
          countryCode: hubState.countryCode,
          ageRating: hubState.ageRating,
          sortBy: hubState.sortBy,
        ),
      ),
    );

    final dnaForSort = ref.watch(homePersonalizedDnaProvider).valueOrNull;
    final dominantGenres = ((dnaForSort?['dna_profile'] is Map
            ? (dnaForSort!['dna_profile'] as Map)['dominant_genres']
            : null) as List? ??
        [])
        .map((e) => e.toString().toLowerCase())
        .toList();

    List<CatalogCategoryItem> baseCategories = hubState.selectedGroup == 'ALL'
        ? List<CatalogCategoryItem>.from(kCatalogCategories)
        : kCatalogCategories
            .where((c) => c.group == hubState.selectedGroup)
            .toList();

    // Dynamically prioritize rows matching user's Movie DNA top genres after the 7 core editorial rows
    if (hubState.selectedGroup == 'ALL' && dominantGenres.isNotEmpty && baseCategories.length > 7) {
      final core = baseCategories.take(7).toList();
      final rest = baseCategories.skip(7).toList();
      rest.sort((a, b) {
        final aHit = dominantGenres.any((g) => a.label.toLowerCase().contains(g) || a.id.toLowerCase().contains(g));
        final bHit = dominantGenres.any((g) => b.label.toLowerCase().contains(g) || b.id.toLowerCase().contains(g));
        if (aHit == bHit) return 0;
        return aHit ? -1 : 1;
      });
      baseCategories = [...core, ...rest];
    }

    final allMatchingCategories = baseCategories;
    final visibleCategories = allMatchingCategories
        .take(_visibleRowCount.clamp(1, allMatchingCategories.length))
        .toList();

    void pushScreen(Widget screen) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      drawer: widget.onOpenSidebar == null
          ? _buildSidebarDrawer(context, pushScreen)
          : null,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 8,
        leading: Builder(
          builder: (drawerCtx) => Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Center(
              child: Consumer(
                builder: (context, ref, child) {
                  final notificationsState = ref.watch(notificationsProvider);
                  int unreadCount = 0;
                  if (notificationsState.hasValue) {
                    unreadCount = notificationsState.value!
                        .where((n) => n['is_read'] != true)
                        .length;
                  }
                  return _buildTopBarIconButton(
                    tooltip: 'Open Menu',
                    icon: Icons.menu_rounded,
                    badgeCount: unreadCount,
                    onPressed: () {
                      if (widget.onOpenSidebar != null) {
                        widget.onOpenSidebar!();
                      } else {
                        Scaffold.of(drawerCtx).openDrawer();
                      }
                    },
                  );
                },
              ),
            ),
          ),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [primaryPurple, Color(0xFF9333EA)],
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'ViesMFix',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    letterSpacing: 0.8,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            if (hubState.countryCode != 'ALL') ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  kCatalogCountries
                      .firstWhere(
                        (c) => c.code == hubState.countryCode,
                        orElse: () => kCatalogCountries.first,
                      )
                      .flag,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ],
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.88),
                Colors.black.withValues(alpha: 0.45),
                Colors.transparent,
              ],
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(heroSpotlightMoviesProvider);
          ref.invalidate(homePersonalizedDnaProvider);
          ref.invalidate(homeSmartCollectionsProvider);
          ref.invalidate(homeContinueWatchingProvider);
          ref.invalidate(homeBecauseYouWatchedProvider);
          for (final cat in visibleCategories.take(6)) {
            ref.invalidate(
              homeCategoryRowProvider(
                HomeRowRequest(
                  categoryId: cat.id,
                  mediaType: hubState.mediaType,
                  countryCode: hubState.countryCode,
                  ageRating: hubState.ageRating,
                  sortBy: hubState.sortBy,
                ),
              ),
            );
          }
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification.metrics.axis == Axis.vertical &&
                notification.metrics.pixels >=
                    notification.metrics.maxScrollExtent - 650 &&
                _visibleRowCount < allMatchingCategories.length) {
              setState(() {
                _visibleRowCount = (_visibleRowCount + 6)
                    .clamp(1, allMatchingCategories.length);
              });
            }
            return false;
          },
          child: CustomScrollView(
            slivers: [
              // 1. Dynamic Interactive Hero Spotlight Carousel
              SliverToBoxAdapter(
                child: RepaintBoundary(
                  child: _buildHeroCarousel(context, heroRowAsync),
                ),
              ),

              // 2. Smart Discovery Control Bar (Format, Age/PG/18+, Country, Sort, and Category Hubs)
              SliverToBoxAdapter(
                child: _buildDiscoveryControlDeck(context, hubState),
              ),

              // 2a. Continue Watching (Real Playback Progress for Movies & Series)
              SliverToBoxAdapter(
                child: _buildContinueWatchingSection(context),
              ),

              // 2a-ii. Vies AI Recommended For You & Quick Discovery Strip
              SliverToBoxAdapter(
                child: _buildViesAiPersonalizedSection(context),
              ),

              // 2a-iii. Because You Watched... Dynamic Behavioral Row
              SliverToBoxAdapter(
                child: _buildBecauseYouWatchedSection(context),
              ),

              // 2a-iii-b. Auto-Curated Smart Collections
              SliverToBoxAdapter(
                child: _buildSmartCollectionsSection(context),
              ),

              // 2a-iv. Gamification & Free Watching Hours Banner
              SliverToBoxAdapter(
                child: _buildGamificationBanner(context),
              ),

              // 2b. Unified Multimedia Universe Discovery Bar (Docs, Audio, Books, TV, Learning, Retro)
              SliverToBoxAdapter(
                child: _buildMultimediaUniverseDeck(context),
              ),

              // 3. Virtualized Progressive Horizontal Rows for All 39 Categories
              SliverList.builder(
                itemCount: visibleCategories.length,
                itemBuilder: (context, index) {
                  final category = visibleCategories[index];
                  final previousGroup =
                      index > 0 ? visibleCategories[index - 1].group : null;
                  final showGroupBanner =
                      hubState.selectedGroup == 'ALL' &&
                      category.group != previousGroup;

                  return RepaintBoundary(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (showGroupBanner)
                          _buildThematicGroupDivider(category.group),
                        _HomeCategoryRowWidget(
                          category: category,
                          hubState: hubState,
                          isTop10Row: category.id == 'trending' && index == 0,
                          onMovieTap: (movie) =>
                              _openMovieOrSeries(context, movie),
                          onExploreAll: () => _openCategoryFullScreen(
                            context,
                            category,
                            hubState,
                          ),
                          onUnlock18Plus: () => _confirmAdult18Access(context),
                        ),
                      ],
                    ),
                  );
                },
              ),

              if (_visibleRowCount < allMatchingCategories.length)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 16,
                    ),
                    child: Center(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: primaryPurpleLight,
                          side: const BorderSide(color: primaryPurple),
                        ),
                        onPressed: () {
                          setState(() {
                            _visibleRowCount = (_visibleRowCount + 8)
                                .clamp(1, allMatchingCategories.length);
                          });
                        },
                        icon: const Icon(Icons.expand_more_rounded),
                        label: Text(
                          'Load More Categories (${visibleCategories.length}/${allMatchingCategories.length})',
                        ),
                      ),
                    ),
                  ),
                ),

              const SliverToBoxAdapter(
                child: SizedBox(height: 48),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroCarousel(
    BuildContext context,
    AsyncValue<List<MovieEntity>> heroRowAsync,
  ) {
    return heroRowAsync.when(
      data: (movies) {
        if (movies.isEmpty) {
          return const SizedBox(height: kToolbarHeight + 32);
        }
        final spotlight = movies;
        _heroCount = spotlight.length;
        return SizedBox(
          height: 460,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _heroPageController,
                itemCount: spotlight.length,
                onPageChanged: (idx) {
                  _heroIndexNotifier.value = idx;
                },
                itemBuilder: (context, idx) {
                  final movie = spotlight[idx];
                  final backdropUrl = ImageUtils.getBackdropUrl(
                    movie.backdropPath ?? movie.posterPath,
                    highQuality: false,
                  );

                  return GestureDetector(
                    onTap: () => _openMovieOrSeries(context, movie),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (backdropUrl.isNotEmpty)
                          CachedNetworkImage(
                            imageUrl: backdropUrl,
                            fit: BoxFit.cover,
                            memCacheWidth: 720,
                            fadeInDuration: const Duration(milliseconds: 180),
                            alignment: Alignment.topCenter,
                            errorWidget: (_, _, _) =>
                                const ColoredBox(color: darkSurfaceVariant),
                          )
                        else
                          const ColoredBox(color: darkSurfaceVariant),

                        // Cinematic vignette gradient
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.35),
                                Colors.transparent,
                                darkBackground.withValues(alpha: 0.85),
                                darkBackground,
                              ],
                              stops: const [0.0, 0.35, 0.78, 1.0],
                            ),
                          ),
                        ),

                        // Hero Metadata & Action Overlay
                        Positioned(
                          left: 20,
                          right: 20,
                          bottom: 32,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Badges Row
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: primaryPurple,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '#${idx + 1} SPOTLIGHT',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: movie.isSeries
                                          ? const Color(0xFF0EA5E9)
                                          : Colors.white.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      movie.isSeries ? 'TV SERIES' : 'MOVIE',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: movie.isAdult18Plus
                                          ? const Color(0xFFDC2626)
                                          : const Color(0xFFD97706)
                                              .withValues(alpha: 0.85),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      movie.computedAgeRating,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      movie.countryBadge,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  if (movie.voteAverage != null &&
                                      movie.voteAverage! > 0)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.star_rounded,
                                          color: accentGold,
                                          size: 16,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          movie.voteAverage!.toStringAsFixed(1),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                movie.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.5,
                                  height: 1.15,
                                ),
                              ),
                              if (movie.overview != null &&
                                  movie.overview!.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  movie.overview!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12.5,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: primaryPurple,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                        vertical: 11,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    onPressed: () =>
                                        _openMovieOrSeries(context, movie),
                                    icon: const Icon(
                                      Icons.play_arrow_rounded,
                                      size: 20,
                                    ),
                                    label: const Text(
                                      'Watch Now',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      side: const BorderSide(
                                        color: Colors.white38,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 11,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    onPressed: () =>
                                        _openMovieOrSeries(context, movie),
                                    icon: const Icon(
                                      Icons.info_outline_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Details'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),

              // Carousel Page Indicators (isolated via ValueListenableBuilder)
              Positioned(
                bottom: 10,
                right: 20,
                child: ValueListenableBuilder<int>(
                  valueListenable: _heroIndexNotifier,
                  builder: (context, currentIndex, _) {
                    final dotCount = spotlight.length > 7 ? 7 : spotlight.length;
                    final activeDot = spotlight.length > 7
                        ? (currentIndex % dotCount)
                        : currentIndex;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${currentIndex + 1} / ${spotlight.length}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        ...List.generate(dotCount, (i) {
                          final active = i == activeDot;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            margin: const EdgeInsets.only(left: 5),
                            width: active ? 20 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: active ? primaryPurple : Colors.white30,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          );
                        }),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
      loading: () => Container(
        height: 420,
        color: darkSurfaceVariant,
        child: const Center(
          child: CircularProgressIndicator(color: primaryPurple),
        ),
      ),
      error: (_, _) => const SizedBox(height: kToolbarHeight + 24),
    );
  }

  Widget _buildGamificationBanner(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 2, 14, 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF3B0764),
            Color(0xFF581C87),
            Color(0xFF7C2D12),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const GamificationDashboard(),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.55),
                  ),
                ),
                child: const Icon(
                  Icons.emoji_events_rounded,
                  color: Color(0xFFFBBF24),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Play Movie Quizzes • Win Free Watching Hours',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Maximize quiz scores to unlock Free Watch Hours, XP, streaks, badges & leaderboard rank.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF59E0B),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const GamificationDashboard(),
                    ),
                  );
                },
                child: const Text(
                  'Play & Earn',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMultimediaUniverseDeck(BuildContext context) {
    const portals = <Map<String, dynamic>>[
      {'id': 'all', 'label': 'Multimedia Hub', 'icon': Icons.apps_rounded, 'color': Color(0xFFE50914)},
      {'id': 'documentary', 'label': 'Documentaries', 'icon': Icons.public_rounded, 'color': Color(0xFF10B981)},
      {'id': 'animation', 'label': 'Cartoons', 'icon': Icons.auto_awesome_rounded, 'color': Color(0xFFF59E0B)},
      {'id': 'classic_tv', 'label': 'Classic TV', 'icon': Icons.live_tv_rounded, 'color': Color(0xFF3B82F6)},
      {'id': 'music', 'label': 'Music & Concerts', 'icon': Icons.music_note_rounded, 'color': Color(0xFFEC4899)},
      {'id': 'audiobook', 'label': 'Audiobooks', 'icon': Icons.headphones_rounded, 'color': Color(0xFF8B5CF6)},
      {'id': 'podcast', 'label': 'Podcasts & Radio', 'icon': Icons.podcasts_rounded, 'color': Color(0xFF06B6D4)},
      {'id': 'book', 'label': 'Digital Library', 'icon': Icons.menu_book_rounded, 'color': Color(0xFFD97706)},
      {'id': 'education', 'label': 'Learning Hub', 'icon': Icons.school_rounded, 'color': Color(0xFF14B8A6)},
      {'id': 'cultural_archive', 'label': 'Cultural Archives', 'icon': Icons.account_balance_rounded, 'color': Color(0xFFEAB308)},
      {'id': 'retro_game', 'label': 'Retro Arcade', 'icon': Icons.videogame_asset_rounded, 'color': Color(0xFFA855F7)},
    ];

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: darkSurface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.explore_rounded, color: Colors.amber, size: 17),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Multimedia Ecosystem • Watch, Listen, Read & Learn',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              GestureDetector(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const MultimediaHubScreen(),
                    ),
                  );
                },
                child: const Text(
                  'Open Hub →',
                  style: TextStyle(
                    color: Colors.amber,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: portals.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final p = portals[i];
                final c = p['color'] as Color;
                return ActionChip(
                  backgroundColor: c.withValues(alpha: 0.16),
                  side: BorderSide(color: c.withValues(alpha: 0.45)),
                  avatar: Icon(p['icon'] as IconData, size: 15, color: c),
                  label: Text(
                    p['label'] as String,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => MultimediaHubScreen(
                          initialContentType: p['id'] as String,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDiscoveryControlDeck(
    BuildContext context,
    HomeHubState hubState,
  ) {
    final bool is18 = hubState.ageRating == '18+';
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: darkSurface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: Format (All | Movies | TV Series) + Age Rating + Country + Sort
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFormatPill(
                  label: 'All Formats',
                  icon: Icons.video_library_rounded,
                  selected: hubState.mediaType == 'all',
                  onTap: () => ref.read(homeHubStateProvider.notifier).state =
                      hubState.copyWith(mediaType: 'all'),
                ),
                const SizedBox(width: 6),
                _buildFormatPill(
                  label: 'Movies',
                  icon: Icons.movie_creation_outlined,
                  selected: hubState.mediaType == 'movie',
                  onTap: () => ref.read(homeHubStateProvider.notifier).state =
                      hubState.copyWith(mediaType: 'movie'),
                ),
                const SizedBox(width: 6),
                _buildFormatPill(
                  label: 'TV Series',
                  icon: Icons.live_tv_rounded,
                  selected: hubState.mediaType == 'tv',
                  onTap: () => ref.read(homeHubStateProvider.notifier).state =
                      hubState.copyWith(mediaType: 'tv'),
                ),
                const SizedBox(width: 10),
                Container(width: 1, height: 22, color: Colors.white24),
                const SizedBox(width: 10),

                // Parental Guidance / Age Rating Selector
                Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: is18
                        ? const Color(0xFFDC2626).withValues(alpha: 0.25)
                        : Colors.white.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: is18 ? const Color(0xFFEF4444) : Colors.white12,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: hubState.ageRating,
                      dropdownColor: darkSurface,
                      icon: const Icon(
                        Icons.arrow_drop_down,
                        color: Colors.white70,
                        size: 18,
                      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'all',
                          child: Text('🛡️ Age: All Ratings'),
                        ),
                        DropdownMenuItem(
                          value: 'family',
                          child: Text('👨‍👩‍👧 Family Safe (G)'),
                        ),
                        DropdownMenuItem(
                          value: 'pg',
                          child: Text('⚠️ Parental Guidance (PG/PG-13)'),
                        ),
                        DropdownMenuItem(
                          value: '16+',
                          child: Text('🔞 16+ Mature Teens'),
                        ),
                        DropdownMenuItem(
                          value: '18+',
                          child: Text('🔞 18+ Adults Only'),
                        ),
                      ],
                      onChanged: (value) async {
                        if (value == null) return;
                        if (value == '18+') {
                          final ok = await _confirmAdult18Access(context);
                          if (!ok) return;
                        }
                        ref.read(homeHubStateProvider.notifier).state =
                            hubState.copyWith(ageRating: value);
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // Country Filter Dropdown
                Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: hubState.countryCode != 'ALL'
                        ? primaryPurple.withValues(alpha: 0.25)
                        : Colors.white.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: hubState.countryCode != 'ALL'
                          ? primaryPurple
                          : Colors.white12,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: hubState.countryCode,
                      dropdownColor: darkSurface,
                      icon: const Icon(
                        Icons.arrow_drop_down,
                        color: Colors.white70,
                        size: 18,
                      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      items: kCatalogCountries.map((country) {
                        return DropdownMenuItem<String>(
                          value: country.code,
                          child: Text('${country.flag} ${country.name}'),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        ref.read(homeHubStateProvider.notifier).state =
                            hubState.copyWith(countryCode: value);
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // Sort By Dropdown
                Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: hubState.sortBy,
                      dropdownColor: darkSurface,
                      icon: const Icon(
                        Icons.sort_rounded,
                        color: Colors.white70,
                        size: 16,
                      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'popularity.desc',
                          child: Text('Sort: Popularity'),
                        ),
                        DropdownMenuItem(
                          value: 'vote_average.desc',
                          child: Text('Sort: Top Rated'),
                        ),
                        DropdownMenuItem(
                          value: 'primary_release_date.desc',
                          child: Text('Sort: Newest'),
                        ),
                        DropdownMenuItem(
                          value: 'country_asc',
                          child: Text('Sort: By Country'),
                        ),
                        DropdownMenuItem(
                          value: 'title_asc',
                          child: Text('Sort: Title A–Z'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        ref.read(homeHubStateProvider.notifier).state =
                            hubState.copyWith(sortBy: value);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Second row: Thematic Hub Quick-Jump Filter Pills
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _kHubGroups.map((grp) {
                final String id = grp['id'] as String;
                final String label = grp['label'] as String;
                final IconData icon = grp['icon'] as IconData;
                final bool selected = hubState.selectedGroup == id;

                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    avatar: Icon(
                      icon,
                      size: 15,
                      color: selected ? Colors.white : Colors.white70,
                    ),
                    label: Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: selected ? Colors.white : Colors.white70,
                        fontWeight:
                            selected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    selected: selected,
                    selectedColor: primaryPurple,
                    backgroundColor: Colors.white.withValues(alpha: 0.05),
                    onSelected: (_) {
                      ref.read(homeHubStateProvider.notifier).state =
                          hubState.copyWith(selectedGroup: id);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormatPill({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? primaryPurple
              : Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? primaryPurple : Colors.white12,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? Colors.white : Colors.white70,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white70,
                fontSize: 12,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContinueWatchingSection(BuildContext context) {
    final cwAsync = ref.watch(homeContinueWatchingProvider);
    return cwAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (items) {
        if (items.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.play_circle_filled_rounded, color: primaryPurpleLight, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Continue Watching',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 148,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final isSeries = item['_item_kind'] == 'series_episode';
                    final title = (item['series_title'] ?? item['title'] ?? 'Continue').toString();
                    final subtitle = isSeries
                        ? 'S${item['season_number'] ?? 1} E${item['episode_number'] ?? 1} • ${item['episode_title'] ?? ''}'
                        : 'Resume playback';
                    final imgPath = (item['backdrop_path'] ?? item['still_path'] ?? item['poster_path'])?.toString();
                    final imgUrl = imgPath != null && imgPath.isNotEmpty
                        ? (imgPath.startsWith('http') ? imgPath : ImageUtils.getBackdropUrl(imgPath))
                        : '';
                    final pct = ((item['progress_percent'] as num?)?.toDouble() ?? 35.0).clamp(2.0, 99.0);

                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        if (isSeries) {
                          final epId = (item['episode_id'] as num?)?.toInt();
                          final srId = (item['series_id'] as num?)?.toInt();
                          if (epId != null) {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => EpisodePlayerScreen(
                                  episodeId: epId,
                                  seriesId: srId,
                                  seriesTitle: title,
                                  episodeTitle: item['episode_title']?.toString() ?? 'Episode',
                                ),
                              ),
                            );
                          }
                        } else {
                          final mid = (item['movie_id'] as num?)?.toInt();
                          if (mid != null) {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => MoviePlayerScreen(
                                  movieId: mid,
                                  title: title,
                                ),
                              ),
                            );
                          }
                        }
                      },
                      child: Container(
                        width: 220,
                        decoration: BoxDecoration(
                          color: const Color(0xFF141824),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white12),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (imgUrl.isNotEmpty)
                              CachedNetworkImage(
                                imageUrl: imgUrl,
                                fit: BoxFit.cover,
                                memCacheWidth: 420,
                                errorWidget: (_, _, _) => Container(color: const Color(0xFF1E1B4B)),
                              )
                            else
                              Container(color: const Color(0xFF1E1B4B)),
                            Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.black.withValues(alpha: 0.15),
                                    Colors.black.withValues(alpha: 0.88),
                                  ],
                                ),
                              ),
                            ),
                            const Center(
                              child: CircleAvatar(
                                radius: 22,
                                backgroundColor: Colors.black54,
                                child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 30),
                              ),
                            ),
                            Positioned(
                              left: 10,
                              right: 10,
                              bottom: 10,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: pct / 100.0,
                                      minHeight: 4,
                                      backgroundColor: Colors.white24,
                                      valueColor: const AlwaysStoppedAnimation<Color>(primaryPurpleLight),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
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

  Widget _buildBecauseYouWatchedSection(BuildContext context) {
    final bywAsync = ref.watch(homeBecauseYouWatchedProvider);
    return bywAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (payload) {
        if (payload == null) return const SizedBox.shrink();
        final anchorTitle = payload['anchor_title']?.toString() ?? 'your recent watch';
        final movies = (payload['movies'] as List?)?.whereType<MovieEntity>().toList() ?? [];
        if (movies.isEmpty) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.history_edu_rounded,
                        color: Color(0xFF34D399),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Because You Watched $anchorTitle',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const Text(
                            'Tailored picks inspired by your recent watching activity',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.white54, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 225,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  itemCount: movies.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 14),
                  itemBuilder: (context, index) {
                    final m = movies[index];
                    return SizedBox(
                      width: 150,
                      height: 225,
                      child: MovieCard(
                        movie: m,
                        onTap: () => _openMovieOrSeries(context, m),
                      ),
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

  Widget _buildViesAiPersonalizedSection(BuildContext context) {
    final dnaAsync = ref.watch(homePersonalizedDnaProvider);
    return dnaAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (bundle) {
        final profile = bundle['dna_profile'] is Map
            ? Map<String, dynamic>.from(bundle['dna_profile'] as Map)
            : <String, dynamic>{};
        final recs = ((bundle['recommendations'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (recs.isEmpty) return const SizedBox.shrink();

        final personality =
            profile['personality_type']?.toString() ?? 'Your Movie DNA';

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF1E1B4B).withValues(alpha: 0.92),
                  const Color(0xFF141824),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: const Color(0xFF6366F1).withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.auto_awesome,
                        color: Color(0xFFA5B4FC),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Picked for Your Movie DNA',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '$personality • Personalized by Vies AI',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const MovieDNAScreen(),
                          ),
                        );
                      },
                      child: const Text(
                        'AI Hub',
                        style: TextStyle(
                          color: Color(0xFFA5B4FC),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildAiQuickChip(
                        context,
                        icon: Icons.chat_bubble_outline,
                        label: 'Ask Vies AI',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const MovieDNAScreen(initialTab: 1),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildAiQuickChip(
                        context,
                        icon: Icons.mood_rounded,
                        label: 'Mood & Time',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const MovieDNAScreen(
                              initialTab: 2,
                              initialDiscoverTool: 'mood_time',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildAiQuickChip(
                        context,
                        icon: Icons.help_outline_rounded,
                        label: 'Forgot a Title?',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const MovieDNAScreen(
                              initialTab: 2,
                              initialDiscoverTool: 'movie_finder',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 132,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: recs.length.clamp(0, 8),
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, idx) {
                      final item = recs[idx];
                      final title = item['title']?.toString() ?? 'Title';
                      final matchPct = item['match_percentage'] ?? 90;
                      final reason = item['explanation']?.toString() ??
                          item['match_explanation']?.toString() ??
                          'Matched to your viewing taste';
                      final isPlayable = item['is_playable'] == true;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => ContentNavigator.openMap(context, item),
                        child: Container(
                          width: 224,
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F1320),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF6366F1)
                                          .withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '$matchPct% Match',
                                      style: const TextStyle(
                                        color: Color(0xFFA5B4FC),
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () async {
                                      final mid = (item['id'] as num?)?.toInt();
                                      await BackendApiService.instance
                                          .recordRecommendationSignal(
                                        signalType: 'skip',
                                        movieId: mid,
                                        title: title,
                                        genres: ((item['genres'] as List?) ?? [])
                                            .map((e) => e.toString())
                                            .toList(),
                                        country: item['origin_country']?.toString(),
                                        language: item['original_language']?.toString(),
                                        reason: 'skipped_on_home',
                                      );
                                      ref.invalidate(homePersonalizedDnaProvider);
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text('Skipped "$title" — improving your recommendations.'),
                                            duration: const Duration(seconds: 2),
                                          ),
                                        );
                                      }
                                    },
                                    child: const Padding(
                                      padding: EdgeInsets.all(2),
                                      child: Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: Colors.white38,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    isPlayable
                                        ? Icons.play_circle_fill_rounded
                                        : Icons.arrow_forward_ios_rounded,
                                    size: isPlayable ? 18 : 13,
                                    color: isPlayable
                                        ? const Color(0xFF34D399)
                                        : Colors.white54,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Expanded(
                                child: Text(
                                  reason,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white60,
                                    fontSize: 11,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAiQuickChip(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xFFA5B4FC), size: 14),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSmartCollectionsSection(BuildContext context) {
    final collectionsAsync = ref.watch(homeSmartCollectionsProvider);
    return collectionsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (collections) {
        if (collections.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: collections.take(2).map((col) {
            final colTitle = col['title']?.toString() ?? 'Smart Collection';
            final colSubtitle = col['subtitle']?.toString() ?? '';
            final colBadge = col['badge']?.toString() ?? 'SMART';
            final rawItems = (col['items'] as List? ?? []).whereType<Map>().toList();
            if (rawItems.isEmpty) return const SizedBox.shrink();

            return Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(0xFFA855F7).withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.collections_bookmark_rounded,
                            color: Color(0xFFC084FC),
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      colTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: primaryPurple.withValues(alpha: 0.7),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      colBadge,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (colSubtitle.isNotEmpty)
                                Text(
                                  colSubtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 11.5,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 220,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      itemCount: rawItems.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, idx) {
                        final raw = Map<String, dynamic>.from(rawItems[idx]);
                        final entity = MovieEntity(
                          id: (raw['id'] as num?)?.toInt() ?? 0,
                          title: raw['title']?.toString() ?? 'Title',
                          overview: raw['overview']?.toString(),
                          posterPath: raw['poster_path']?.toString(),
                          backdropPath: raw['backdrop_path']?.toString(),
                          voteAverage: (raw['vote_average'] as num?)?.toDouble(),
                          releaseDate: raw['release_date']?.toString(),
                          mediaType: raw['media_type']?.toString() ?? 'movie',
                          originCountry: raw['origin_country']?.toString(),
                          originalLanguage: raw['original_language']?.toString(),
                        );
                        return SizedBox(
                          width: 146,
                          child: MovieCard(
                            movie: entity,
                            onTap: () => ContentNavigator.openEntity(context, entity),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildThematicGroupDivider(String groupName) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 4),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(
              color: primaryPurple,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            groupName.toUpperCase(),
            style: const TextStyle(
              color: primaryPurpleLight,
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.3,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              height: 1,
              color: Colors.white10,
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeCategoryRowWidget extends ConsumerWidget {
  final CatalogCategoryItem category;
  final HomeHubState hubState;
  final bool isTop10Row;
  final ValueChanged<MovieEntity> onMovieTap;
  final VoidCallback onExploreAll;
  final Future<bool> Function() onUnlock18Plus;

  const _HomeCategoryRowWidget({
    required this.category,
    required this.hubState,
    required this.isTop10Row,
    required this.onMovieTap,
    required this.onExploreAll,
    required this.onUnlock18Plus,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool is18Verified = ref.watch(adult18VerifiedProvider);
    final bool isStrict18Row = category.advisory == '18+';

    final rowRequest = HomeRowRequest(
      categoryId: category.id,
      mediaType: category.id == 'series' ? 'tv' : hubState.mediaType,
      countryCode: hubState.countryCode,
      ageRating: hubState.ageRating,
      sortBy: hubState.sortBy,
    );

    final rowAsync = ref.watch(homeCategoryRowProvider(rowRequest));

    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Creative Row Header with Icon, Title, Subtitle, Advisory Pill & Explore All
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: primaryPurple.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: primaryPurple.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(
                    category.icon,
                    color: primaryPurpleLight,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              category.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildAdvisoryBadge(category.advisory),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        category.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: onExploreAll,
                  style: TextButton.styleFrom(
                    foregroundColor: primaryPurpleLight,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                  ),
                  icon: const Text(
                    'Explore',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  label: const Icon(Icons.arrow_forward_ios_rounded, size: 11),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // If this row is marked 18+ and user is in Family Safe mode, show a protective notice
          if (isStrict18Row && hubState.ageRating == 'family')
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 18),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: const Row(
                children: [
                  Icon(Icons.shield_rounded, color: successGreen, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Family Safe Mode is active. 18+ Horror titles are hidden for younger viewers.',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                ],
              ),
            )
          else
            rowAsync.when(
              data: (movies) {
                if (movies.isEmpty) {
                  final bool hasFilters = hubState.countryCode != 'ALL' ||
                      hubState.ageRating != 'all' ||
                      hubState.mediaType != 'all';
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Container(
                      height: 56,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.filter_list_off_rounded,
                            color: Colors.white54,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              hasFilters
                                  ? 'No ${category.label} titles matched this filter.'
                                  : 'No ${category.label} titles available right now.',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: primaryPurpleLight,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: hasFilters
                                ? () {
                                    ref
                                        .read(homeHubStateProvider.notifier)
                                        .state = const HomeHubState();
                                  }
                                : onExploreAll,
                            child: Text(
                              hasFilters ? 'Reset Filters' : 'Explore Catalog',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return SizedBox(
                  height: 225,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    itemCount: movies.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (context, index) {
                      final movie = movies[index];

                      // Top 10 Ranked Card style for the first row
                      if (isTop10Row && index < 10) {
                        return SizedBox(
                          width: 172,
                          height: 225,
                          child: _Top10RankedCard(
                            rank: index + 1,
                            movie: movie,
                            onTap: () => onMovieTap(movie),
                          ),
                        );
                      }

                      return SizedBox(
                        width: 150,
                        height: 225,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            MovieCard(
                              movie: movie,
                              onTap: () => onMovieTap(movie),
                            ),
                            if (isStrict18Row && !is18Verified)
                              Positioned.fill(
                                child: GestureDetector(
                                  onTap: () async {
                                    final ok = await onUnlock18Plus();
                                    if (ok) onMovieTap(movie);
                                  },
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.72),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: const Color(0xFFDC2626)
                                            .withValues(alpha: 0.6),
                                      ),
                                    ),
                                    child: const Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.lock_outline_rounded,
                                          color: Color(0xFFEF4444),
                                          size: 28,
                                        ),
                                        SizedBox(height: 6),
                                        Text(
                                          '18+ Tap to Unlock',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
              loading: () => SizedBox(
                height: 225,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  itemCount: 6,
                  separatorBuilder: (_, _) => const SizedBox(width: 14),
                  itemBuilder: (_, _) => const MovieCardShimmer(),
                ),
              ),
              error: (err, _) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: Colors.redAccent,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        AppLocalizations.of(context).feedLoadFailed,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          ref.invalidate(homeCategoryRowProvider(rowRequest)),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAdvisoryBadge(String advisory) {
    Color bg;
    if (advisory == '18+') {
      bg = const Color(0xFFDC2626);
    } else if (advisory == '16+') {
      bg = const Color(0xFFEA580C);
    } else if (advisory == 'SERIES') {
      bg = const Color(0xFF0284C7);
    } else if (advisory.contains('G') || advisory.contains('FAMILY')) {
      bg = const Color(0xFF16A34A);
    } else {
      bg = primaryPurple.withValues(alpha: 0.75);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        advisory,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _Top10RankedCard extends StatelessWidget {
  final int rank;
  final MovieEntity movie;
  final VoidCallback onTap;

  const _Top10RankedCard({
    required this.rank,
    required this.movie,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 172,
      height: 225,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 22,
            top: 0,
            bottom: 0,
            right: 0,
            child: MovieCard(
              movie: movie,
              onTap: onTap,
            ),
          ),
          Positioned(
            left: -2,
            bottom: -6,
            child: IgnorePointer(
              child: Text(
                '$rank',
                style: TextStyle(
                  fontSize: 74,
                  fontWeight: FontWeight.w900,
                  height: 1.0,
                  color: Colors.white.withValues(alpha: 0.92),
                  shadows: [
                    Shadow(
                      color: primaryPurple.withValues(alpha: 0.95),
                      blurRadius: 14,
                      offset: const Offset(2, 2),
                    ),
                    const Shadow(
                      color: Colors.black,
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

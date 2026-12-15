import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/navigation/content_navigator.dart';
import '../../../../core/themes/colors.dart';
import '../../../../domain/entities/movie_entity.dart';
import '../../../providers/movie_providers.dart';
import '../../../widgets/loading_shimmer.dart';
import '../../../widgets/movie_card.dart';

class CatalogCategoryItem {
  final String id;
  final String label;
  final String group;
  final IconData icon;
  final String subtitle;
  final String advisory;

  const CatalogCategoryItem({
    required this.id,
    required this.label,
    required this.group,
    required this.icon,
    this.subtitle = 'Curated blockbusters & critically acclaimed titles',
    this.advisory = 'PG-13',
  });
}

class CountryOption {
  final String code;
  final String name;
  final String flag;

  const CountryOption({
    required this.code,
    required this.name,
    required this.flag,
  });
}

const List<CatalogCategoryItem> kCatalogCategories = [
  // Featured & Format (Core Intelligent Home Rows)
  CatalogCategoryItem(
    id: 'trending',
    label: 'Trending Movies',
    group: 'Featured & Format',
    icon: Icons.local_fire_department,
    subtitle: 'Top 10 trending movies & series globally this week',
    advisory: 'TOP 10',
  ),
  CatalogCategoryItem(
    id: 'most_watched',
    label: 'Most Watched',
    group: 'Featured & Format',
    icon: Icons.visibility_rounded,
    subtitle: 'All-time viewer favorites & highest-engagement cinema',
    advisory: 'POPULAR',
  ),
  CatalogCategoryItem(
    id: 'recently_added',
    label: 'Recently Added',
    group: 'Featured & Format',
    icon: Icons.fiber_new_rounded,
    subtitle: 'Fresh releases & newly published titles on ViesMFlix',
    advisory: 'NEW',
  ),
  CatalogCategoryItem(
    id: 'series',
    label: 'Popular TV Series',
    group: 'Featured & Format',
    icon: Icons.live_tv_rounded,
    subtitle: 'Multi-season dramas, miniseries & binge-worthy originals',
    advisory: 'SERIES',
  ),
  CatalogCategoryItem(
    id: 'afro',
    label: 'African Cinema',
    group: 'Regional & Cultural',
    icon: Icons.public_rounded,
    subtitle: 'Uganda, Nigeria, South Africa, Kenya & Pan-African storytelling',
    advisory: 'AFRICA',
  ),
  CatalogCategoryItem(
    id: 'documentary',
    label: 'Documentaries',
    group: 'Society & Knowledge',
    icon: Icons.menu_book_rounded,
    subtitle: 'Real-world investigations, history, nature & biographies',
    advisory: 'DOCS',
  ),
  CatalogCategoryItem(
    id: 'upcoming',
    label: 'Upcoming Releases',
    group: 'Featured & Format',
    icon: Icons.upcoming_rounded,
    subtitle: 'Anticipated premieres arriving soon — tap Notify Me',
    advisory: 'SOON',
  ),
  CatalogCategoryItem(
    id: 'internet_archive',
    label: 'Free Full Movies • Internet Archive',
    group: 'Featured & Format',
    icon: Icons.play_circle_outline_rounded,
    subtitle:
        'Verified full-length public domain & archive feature films ready for instant MP4 playback',
    advisory: 'FREE MP4',
  ),
  CatalogCategoryItem(
    id: 'popular',
    label: 'Popular Blockbusters',
    group: 'Featured & Format',
    icon: Icons.star_rounded,
    subtitle: 'Fan-favorite box office hits & must-watch releases',
    advisory: 'HD',
  ),

  // Regional & Cultural
  CatalogCategoryItem(
    id: 'local',
    label: 'Local (Uganda & East Africa)',
    group: 'Regional & Cultural',
    icon: Icons.place_rounded,
    subtitle: 'Pearlwood, Wakaliwood & East African homegrown stories',
    advisory: 'LOCAL UG',
  ),
  CatalogCategoryItem(
    id: 'nollywood',
    label: 'Nollywood Hits',
    group: 'Regional & Cultural',
    icon: Icons.movie_filter_rounded,
    subtitle: 'Nigerian blockbusters, royal dramas & Lagos stories',
    advisory: 'NG',
  ),
  CatalogCategoryItem(
    id: 'bollywood',
    label: 'Bollywood & Indian Cinema',
    group: 'Regional & Cultural',
    icon: Icons.music_video_rounded,
    subtitle: 'Epic musical romances, action spectacles & Hindi hits',
    advisory: 'IN',
  ),
  CatalogCategoryItem(
    id: 'hollywood',
    label: 'Hollywood Blockbusters',
    group: 'Regional & Cultural',
    icon: Icons.theaters_rounded,
    subtitle: 'Major studio tentpoles, A-list stars & IMAX spectacles',
    advisory: 'US',
  ),

  // Action & Martial Arts
  CatalogCategoryItem(
    id: 'action_paced',
    label: 'Action-Paced Adrenaline',
    group: 'Action & Martial Arts',
    icon: Icons.bolt_rounded,
    subtitle: 'Non-stop chases, explosive stunts & high-stakes missions',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'kung_fu',
    label: 'Kung Fu & Martial Arts',
    group: 'Action & Martial Arts',
    icon: Icons.sports_martial_arts_rounded,
    subtitle: 'Shaolin masters, Wuxia legends & hand-to-hand combat',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'adventure',
    label: 'Epic Adventure & Quests',
    group: 'Action & Martial Arts',
    icon: Icons.explore_rounded,
    subtitle: 'Uncharted worlds, treasure hunts & heroic journeys',
    advisory: 'PG',
  ),
  CatalogCategoryItem(
    id: 'war',
    label: 'War & Military Frontlines',
    group: 'Action & Martial Arts',
    icon: Icons.shield_rounded,
    subtitle: 'Battlefield heroism, tactical operations & historical warfare',
    advisory: '16+',
  ),
  CatalogCategoryItem(
    id: 'catastrophe',
    label: 'Catastrophe & Survival',
    group: 'Action & Martial Arts',
    icon: Icons.warning_amber_rounded,
    subtitle: 'Natural disasters, global crises & edge-of-seat survival',
    advisory: 'PG-13',
  ),

  // Sci-Fi, Fantasy & Supernatural
  CatalogCategoryItem(
    id: 'sci_fi',
    label: 'Science Fiction & Future Worlds',
    group: 'Sci-Fi, Fantasy & Supernatural',
    icon: Icons.rocket_launch_rounded,
    subtitle: 'Interstellar travel, AI, cyberpunk & time paradoxes',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'fantasy',
    label: 'Fantasy Kingdoms & Magic',
    group: 'Sci-Fi, Fantasy & Supernatural',
    icon: Icons.auto_fix_high_rounded,
    subtitle: 'Enchanted realms, dragons, sorcery & epic prophecies',
    advisory: 'PG',
  ),
  CatalogCategoryItem(
    id: 'myths',
    label: 'Myths, Legends & Folklore',
    group: 'Sci-Fi, Fantasy & Supernatural',
    icon: Icons.account_balance_rounded,
    subtitle: 'Ancient gods, pantheons, demigods & timeless folklore',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'witches',
    label: 'Witches, Covens & The Occult',
    group: 'Sci-Fi, Fantasy & Supernatural',
    icon: Icons.auto_awesome_rounded,
    subtitle: 'Spellcraft, dark enchantments & supernatural mysteries',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'halloween',
    label: 'Halloween Specials',
    group: 'Sci-Fi, Fantasy & Supernatural',
    icon: Icons.nights_stay_rounded,
    subtitle: 'Haunted nights, spooky classics & autumn chills',
    advisory: '16+',
  ),
  CatalogCategoryItem(
    id: 'horror',
    label: 'Horrors & Nightmares',
    group: 'Sci-Fi, Fantasy & Supernatural',
    icon: Icons.visibility_rounded,
    subtitle: 'Supernatural terror, slashers & spine-chilling fear',
    advisory: '18+',
  ),

  // Drama, Romance & Suspense
  CatalogCategoryItem(
    id: 'high_school',
    label: 'High School & Coming-of-Age',
    group: 'Drama, Romance & Suspense',
    icon: Icons.school_rounded,
    subtitle: 'Campus life, teen friendships, varsity & young ambition',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'drama',
    label: 'Acclaimed Drama',
    group: 'Drama, Romance & Suspense',
    icon: Icons.theater_comedy_rounded,
    subtitle: 'Powerful human stories, emotional depth & award winners',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'thriller',
    label: 'Psychological Thrillers',
    group: 'Drama, Romance & Suspense',
    icon: Icons.psychology_rounded,
    subtitle: 'Mind games, shocking twists & relentless tension',
    advisory: '16+',
  ),
  CatalogCategoryItem(
    id: 'suspense',
    label: 'Suspense & Whodunit Mystery',
    group: 'Drama, Romance & Suspense',
    icon: Icons.hourglass_bottom_rounded,
    subtitle: 'Clues in the shadows, conspiracies & nail-biting reveals',
    advisory: '16+',
  ),
  CatalogCategoryItem(
    id: 'crime',
    label: 'Crime, Heists & Underworld',
    group: 'Drama, Romance & Suspense',
    icon: Icons.policy_rounded,
    subtitle: 'Detective investigations, syndicates & master heists',
    advisory: '16+',
  ),
  CatalogCategoryItem(
    id: 'love_story',
    label: 'Timeless Love Stories',
    group: 'Drama, Romance & Suspense',
    icon: Icons.favorite_rounded,
    subtitle: 'Soulmates, passionate devotion & unforgettable chemistry',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'romance',
    label: 'Romance & Modern Dating',
    group: 'Drama, Romance & Suspense',
    icon: Icons.volunteer_activism_rounded,
    subtitle: 'Rom-coms, heartfelt connections & swept-off-your-feet moments',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'family',
    label: 'Family & All-Ages',
    group: 'Drama, Romance & Suspense',
    icon: Icons.family_restroom_rounded,
    subtitle: 'Wholesome movie nights safe for kids, parents & grandparents',
    advisory: 'G / FAMILY',
  ),
  CatalogCategoryItem(
    id: 'musical',
    label: 'Musical, Rhythm & Dance',
    group: 'Drama, Romance & Suspense',
    icon: Icons.music_note_rounded,
    subtitle: 'Show-stopping performances, concert films & stage magic',
    advisory: 'PG',
  ),
  CatalogCategoryItem(
    id: 'lgbtq',
    label: 'LGBTQ+ Cinema & Stories',
    group: 'Drama, Romance & Suspense',
    icon: Icons.diversity_1_rounded,
    subtitle: 'Authentic voices, pride stories & queer cinema highlights',
    advisory: '16+',
  ),

  // Knowledge, Faith & Society
  CatalogCategoryItem(
    id: 'business',
    label: 'Business, Empires & Founders',
    group: 'Knowledge, Faith & Society',
    icon: Icons.business_center_rounded,
    subtitle: 'Boardroom battles, startupunicorns & billionaire biographies',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'economic',
    label: 'Economic, Wall Street & Markets',
    group: 'Knowledge, Faith & Society',
    icon: Icons.trending_up_rounded,
    subtitle: 'Financial crashes, global trade, wealth & market insiders',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'political',
    label: 'Political Intrigue & Power',
    group: 'Knowledge, Faith & Society',
    icon: Icons.gavel_rounded,
    subtitle: 'Campaign trails, state secrets, diplomacy & corridors of power',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'history',
    label: 'History & Period Epics',
    group: 'Knowledge, Faith & Society',
    icon: Icons.history_edu_rounded,
    subtitle: 'Civilizations, revolutions, royal courts & true historical events',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'biblical',
    label: 'Biblical & Christian Faith',
    group: 'Knowledge, Faith & Society',
    icon: Icons.menu_book_rounded,
    subtitle: 'Scriptural epics, miracles, prophets & inspirational faith',
    advisory: 'PG',
  ),
  CatalogCategoryItem(
    id: 'quranic',
    label: 'Quranic & Islamic Heritage',
    group: 'Knowledge, Faith & Society',
    icon: Icons.mosque_rounded,
    subtitle: 'Islamic history, prophetic traditions, scholars & golden age',
    advisory: 'PG',
  ),
  CatalogCategoryItem(
    id: 'education',
    label: 'Education, Science & Discovery',
    group: 'Knowledge, Faith & Society',
    icon: Icons.lightbulb_rounded,
    subtitle: 'Cosmos, nature, technology, genius minds & lifelong learning',
    advisory: 'G / ALL',
  ),
  CatalogCategoryItem(
    id: 'games',
    label: 'Games, Sci-Arena & Esports',
    group: 'Knowledge, Faith & Society',
    icon: Icons.sports_esports_rounded,
    subtitle: 'Video game adaptations, virtual worlds & competitive gaming',
    advisory: 'PG-13',
  ),
  CatalogCategoryItem(
    id: 'animation',
    label: 'Animation & Anime Worlds',
    group: 'Knowledge, Faith & Society',
    icon: Icons.animation_rounded,
    subtitle: ' Pixar-style 3D animation, anime masterpieces & family cartoons',
    advisory: 'PG',
  ),
  CatalogCategoryItem(
    id: 'documentary',
    label: 'Documentaries & True Stories',
    group: 'Knowledge, Faith & Society',
    icon: Icons.videocam_rounded,
    subtitle: 'Investigative journalism, wildlife, biographies & real life',
    advisory: 'PG',
  ),
];

const List<CountryOption> kCatalogCountries = [
  CountryOption(code: 'ALL', name: 'All Countries', flag: '🌍'),
  CountryOption(code: 'UG', name: 'Uganda (Local)', flag: '🇺🇬'),
  CountryOption(code: 'NG', name: 'Nigeria (Nollywood)', flag: '🇳🇬'),
  CountryOption(code: 'ZA', name: 'South Africa (Afro)', flag: '🇿🇦'),
  CountryOption(code: 'KE', name: 'Kenya', flag: '🇰🇪'),
  CountryOption(code: 'GH', name: 'Ghana', flag: '🇬🇭'),
  CountryOption(code: 'US', name: 'USA (Hollywood)', flag: '🇺🇸'),
  CountryOption(code: 'IN', name: 'India (Bollywood)', flag: '🇮🇳'),
  CountryOption(code: 'CN', name: 'China / HK (Kung Fu)', flag: '🇨🇳'),
  CountryOption(code: 'GB', name: 'United Kingdom', flag: '🇬🇧'),
  CountryOption(code: 'KR', name: 'South Korea', flag: '🇰🇷'),
  CountryOption(code: 'JP', name: 'Japan', flag: '🇯🇵'),
  CountryOption(code: 'FR', name: 'France', flag: '🇫🇷'),
  CountryOption(code: 'ES', name: 'Spain', flag: '🇪🇸'),
  CountryOption(code: 'BR', name: 'Brazil', flag: '🇧🇷'),
  CountryOption(code: 'EG', name: 'Egypt', flag: '🇪🇬'),
];

class MoviesCatalogScreen extends ConsumerStatefulWidget {
  const MoviesCatalogScreen({super.key});

  @override
  ConsumerState<MoviesCatalogScreen> createState() =>
      _MoviesCatalogScreenState();
}

class _MoviesCatalogScreenState extends ConsumerState<MoviesCatalogScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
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
          'This section or title contains mature themes intended strictly for viewers aged 18 and above.\n\n'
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

  void _openAllCategoriesSheet(BuildContext context, CatalogFilterState filter) {
    final groups = <String, List<CatalogCategoryItem>>{};
    for (final item in kCatalogCategories) {
      groups.putIfAbsent(item.group, () => []).add(item);
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          maxChildSize: 0.92,
          minChildSize: 0.5,
          builder: (_, scrollController) {
            return Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.category_rounded, color: primaryPurple),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Browse Categories, Genres & Themes',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          ref.read(catalogFilterProvider.notifier).state =
                              const CatalogFilterState();
                          _searchController.clear();
                          Navigator.pop(ctx);
                        },
                        child: const Text('Reset All'),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(16),
                    children: groups.entries.map((entry) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.key.toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: entry.value.map((cat) {
                                final isSelected = filter.categoryId == cat.id;
                                return ChoiceChip(
                                  avatar: Icon(
                                    cat.icon,
                                    size: 16,
                                    color: isSelected
                                        ? Colors.white
                                        : Colors.white70,
                                  ),
                                  label: Text(cat.label),
                                  selected: isSelected,
                                  selectedColor: primaryPurple,
                                  backgroundColor: darkSurfaceVariant,
                                  labelStyle: TextStyle(
                                    color: isSelected
                                        ? Colors.white
                                        : Colors.white70,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                  onSelected: (_) {
                                    final current =
                                        ref.read(catalogFilterProvider);
                                    ref
                                        .read(catalogFilterProvider.notifier)
                                        .state = current.copyWith(
                                      categoryId: cat.id,
                                      mediaType: cat.id == 'series'
                                          ? 'tv'
                                          : current.mediaType,
                                    );
                                    Navigator.pop(ctx);
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(catalogFilterProvider);
    final asyncMovies = ref.watch(catalogDiscoveryProvider);
    final activeCategory = kCatalogCategories.firstWhere(
      (c) => c.id == filter.categoryId,
      orElse: () => kCatalogCategories.first,
    );
    final activeCountry = kCatalogCountries.firstWhere(
      (c) => c.code == filter.countryCode,
      orElse: () => kCatalogCountries.first,
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: Row(
          children: [
            const Text(
              'Movies & Series',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: SizedBox(
                  height: 38,
                  child: TextField(
                    controller: _searchController,
                    autofocus: false,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Search movies, series, actors...',
                      hintStyle: const TextStyle(fontSize: 12.5),
                      prefixIcon: const Icon(Icons.search, size: 18),
                      suffixIcon: filter.searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 16),
                              onPressed: () {
                                _searchController.clear();
                                ref.read(catalogFilterProvider.notifier).state =
                                    filter.copyWith(searchQuery: '');
                              },
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.08),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (value) {
                      Future.delayed(const Duration(milliseconds: 350), () {
                        if (mounted && value == _searchController.text) {
                          ref.read(catalogFilterProvider.notifier).state =
                              ref
                                  .read(catalogFilterProvider)
                                  .copyWith(searchQuery: value.trim());
                        }
                      });
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'All Categories & Themes',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => _openAllCategoriesSheet(context, filter),
          ),
          IconButton(
            tooltip: 'Refresh Catalog',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(catalogDiscoveryProvider),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: Format Selector (All | Movies | TV Series) + Age Rating / Parental Guidance + Country & Sort
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            decoration: BoxDecoration(
              color: darkSurface.withValues(alpha: 0.9),
              border: const Border(
                bottom: BorderSide(color: Colors.white10),
              ),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // Format Toggle: All | Movies | TV Series
                  _buildFormatChip(
                    label: 'All Formats',
                    icon: Icons.video_library_rounded,
                    selected: filter.mediaType == 'all',
                    onTap: () => ref.read(catalogFilterProvider.notifier).state =
                        filter.copyWith(mediaType: 'all'),
                  ),
                  const SizedBox(width: 6),
                  _buildFormatChip(
                    label: 'Movies',
                    icon: Icons.movie_creation_outlined,
                    selected: filter.mediaType == 'movie',
                    onTap: () => ref.read(catalogFilterProvider.notifier).state =
                        filter.copyWith(
                      mediaType: 'movie',
                      categoryId: filter.categoryId == 'series'
                          ? 'trending'
                          : filter.categoryId,
                    ),
                  ),
                  const SizedBox(width: 6),
                  _buildFormatChip(
                    label: 'TV Series',
                    icon: Icons.live_tv_rounded,
                    selected: filter.mediaType == 'tv' ||
                        filter.categoryId == 'series',
                    onTap: () => ref.read(catalogFilterProvider.notifier).state =
                        filter.copyWith(mediaType: 'tv'),
                  ),

                  const SizedBox(width: 12),
                  Container(width: 1, height: 22, color: Colors.white24),
                  const SizedBox(width: 12),

                  // Age Rating & Parental Guidance Filter
                  _buildAgeRatingDropdown(context, filter),

                  const SizedBox(width: 10),

                  // Country Filter (Sort / Filter by Country)
                  _buildCountryDropdown(filter, activeCountry),

                  const SizedBox(width: 10),

                  // Sort By Dropdown
                  _buildSortDropdown(filter),
                ],
              ),
            ),
          ),

          // Row 2: Horizontal Category & Genre Discovery Bar (All 39 categories + "Browse All" button)
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                const SizedBox(width: 12),
                ActionChip(
                  avatar: const Icon(
                    Icons.grid_view_rounded,
                    size: 15,
                    color: Colors.white,
                  ),
                  label: const Text(
                    'All 39 Categories',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  backgroundColor: primaryPurple.withValues(alpha: 0.35),
                  side: const BorderSide(color: primaryPurple),
                  onPressed: () => _openAllCategoriesSheet(context, filter),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(right: 12),
                    itemCount: kCatalogCategories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (context, index) {
                      final cat = kCatalogCategories[index];
                      final isSelected = filter.categoryId == cat.id;
                      return ChoiceChip(
                        avatar: Icon(
                          cat.icon,
                          size: 15,
                          color: isSelected ? Colors.white : Colors.white70,
                        ),
                        label: Text(
                          cat.label,
                          style: TextStyle(
                            fontSize: 12,
                            color: isSelected ? Colors.white : Colors.white70,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                        selected: isSelected,
                        selectedColor: primaryPurple,
                        backgroundColor: Colors.white.withValues(alpha: 0.06),
                        onSelected: (_) {
                          ref.read(catalogFilterProvider.notifier).state =
                              filter.copyWith(
                            categoryId: cat.id,
                            mediaType: cat.id == 'series'
                                ? 'tv'
                                : filter.mediaType,
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          // Active filter summary banner + Parental Guidance indicator
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(
              children: [
                Icon(activeCategory.icon, size: 15, color: primaryPurple),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Showing: ${activeCategory.label}'
                    '${filter.countryCode != 'ALL' ? ' • ${activeCountry.flag} ${activeCountry.name}' : ''}'
                    '${filter.ageRating != 'all' ? ' • Rating: ${_ageRatingLabel(filter.ageRating)}' : ''}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (filter.categoryId != 'trending' ||
                    filter.countryCode != 'ALL' ||
                    filter.ageRating != 'all' ||
                    filter.mediaType != 'all' ||
                    filter.searchQuery.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      _searchController.clear();
                      ref.read(catalogFilterProvider.notifier).state =
                          const CatalogFilterState();
                    },
                    child: const Text(
                      'Reset Filters',
                      style: TextStyle(
                        color: primaryPurple,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Movie / Series Grid
          Expanded(
            child: asyncMovies.when(
              data: (movies) {
                if (movies.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.movie_filter_outlined,
                          size: 64,
                          color: Colors.white38,
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'No titles matched your current filter combination.',
                          style: TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: () {
                            _searchController.clear();
                            ref.read(catalogFilterProvider.notifier).state =
                                const CatalogFilterState();
                          },
                          icon: const Icon(Icons.restart_alt),
                          label: const Text('Reset Filters'),
                        ),
                      ],
                    ),
                  );
                }

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    int crossAxisCount = 2;
                    if (width >= 1200) {
                      crossAxisCount = 6;
                    } else if (width >= 900) {
                      crossAxisCount = 5;
                    } else if (width >= 650) {
                      crossAxisCount = 4;
                    } else if (width >= 450) {
                      crossAxisCount = 3;
                    }

                    return RefreshIndicator(
                      onRefresh: () async =>
                          ref.refresh(catalogDiscoveryProvider.future),
                      child: GridView.builder(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          childAspectRatio: 2 / 3,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                        itemCount: movies.length,
                        itemBuilder: (context, index) {
                          final movie = movies[index];
                          return MovieCard(
                            movie: movie,
                            onTap: () => _handleMovieTap(context, movie),
                          );
                        },
                      ),
                    );
                  },
                );
              },
              loading: () => GridView.builder(
                padding: const EdgeInsets.all(14),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 2 / 3,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: 12,
                itemBuilder: (_, _) => const MovieCardShimmer(),
              ),
              error: (err, _) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Colors.redAccent,
                    ),
                    const SizedBox(height: 12),
                    Text('Error loading catalog: $err'),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () => ref.invalidate(catalogDiscoveryProvider),
                      child: const Text('Retry'),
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

  Future<void> _handleMovieTap(BuildContext context, MovieEntity movie) async {
    if (movie.isAdult18Plus) {
      final allowed = await _confirmAdult18Access(context);
      if (!allowed || !context.mounted) return;
    }
    await ContentNavigator.openEntity(context, movie);
  }

  Widget _buildFormatChip({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? primaryPurple
              : Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(18),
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

  Widget _buildAgeRatingDropdown(
    BuildContext context,
    CatalogFilterState filter,
  ) {
    final bool is18 = filter.ageRating == '18+';
    return Container(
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
          value: filter.ageRating,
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
            ref.read(catalogFilterProvider.notifier).state =
                filter.copyWith(ageRating: value);
          },
        ),
      ),
    );
  }

  Widget _buildCountryDropdown(
    CatalogFilterState filter,
    CountryOption activeCountry,
  ) {
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: filter.countryCode != 'ALL'
            ? primaryPurple.withValues(alpha: 0.25)
            : Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: filter.countryCode != 'ALL' ? primaryPurple : Colors.white12,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: filter.countryCode,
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
            ref.read(catalogFilterProvider.notifier).state =
                filter.copyWith(countryCode: value);
          },
        ),
      ),
    );
  }

  Widget _buildSortDropdown(CatalogFilterState filter) {
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: filter.sortBy,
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
              child: Text('Sort: Most Popular'),
            ),
            DropdownMenuItem(
              value: 'vote_average.desc',
              child: Text('Sort: Top Rated'),
            ),
            DropdownMenuItem(
              value: 'primary_release_date.desc',
              child: Text('Sort: Newest Releases'),
            ),
            DropdownMenuItem(
              value: 'country_asc',
              child: Text('Sort: By Country (A–Z)'),
            ),
            DropdownMenuItem(
              value: 'title_asc',
              child: Text('Sort: Title (A–Z)'),
            ),
          ],
          onChanged: (value) {
            if (value == null) return;
            ref.read(catalogFilterProvider.notifier).state =
                filter.copyWith(sortBy: value);
          },
        ),
      ),
    );
  }

  String _ageRatingLabel(String rating) {
    switch (rating) {
      case 'family':
        return 'Family Safe (G)';
      case 'pg':
        return 'Parental Guidance (PG/PG-13)';
      case '16+':
        return '16+ Mature';
      case '18+':
        return '18+ Adults Only';
      default:
        return 'All Ages';
    }
  }
}

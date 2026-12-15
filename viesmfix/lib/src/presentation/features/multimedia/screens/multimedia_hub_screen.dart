import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../services/api/multimedia_api_service.dart';
import '../../movie/screens/movie_player_screen.dart';
import '../models/multimedia_item_model.dart';
import 'audio_player_screen.dart';
import 'digital_book_reader_screen.dart';

/// Unified Multimedia Hub Screen (Parts 5 – 18) supporting all 13 content
/// categories with Universal Search, Child-Friendly Browsing Mode, Subject/Region
/// filters, Personal Library tabs, and direct Video/Audio/Book/Arcade playback.
class MultimediaHubScreen extends StatefulWidget {
  final String initialContentType;

  const MultimediaHubScreen({
    super.key,
    this.initialContentType = 'all',
  });

  @override
  State<MultimediaHubScreen> createState() => _MultimediaHubScreenState();
}

class _MultimediaHubScreenState extends State<MultimediaHubScreen> {
  final MultimediaApiService _service = MultimediaApiService();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late String _selectedType;
  String _selectedSubFilter = 'all';
  bool _childSafeOnly = false;
  bool _isLoading = true;
  bool _isSearchingLiveArchive = false;
  int _currentArchivePage = 1;
  bool _hasMoreArchiveItems = true;

  List<MultimediaItem> _items = [];
  List<Map<String, dynamic>> _continueItems = [];
  List<Map<String, dynamic>> _favoriteItems = [];
  List<Map<String, dynamic>> _playlists = [];

  static const List<Map<String, dynamic>> _categories = [
    {'id': 'all', 'label': 'All Media', 'icon': Icons.apps_rounded},
    {'id': 'documentary', 'label': 'Documentaries', 'icon': Icons.public_rounded},
    {'id': 'animation', 'label': 'Cartoons & Animation', 'icon': Icons.auto_awesome_rounded},
    {'id': 'classic_tv', 'label': 'Classic TV Shows', 'icon': Icons.live_tv_rounded},
    {'id': 'music', 'label': 'Music & Concerts', 'icon': Icons.music_note_rounded},
    {'id': 'audiobook', 'label': 'Audiobooks', 'icon': Icons.headphones_rounded},
    {'id': 'podcast', 'label': 'Podcasts', 'icon': Icons.podcasts_rounded},
    {'id': 'radio', 'label': 'Historical Radio', 'icon': Icons.radio_rounded},
    {'id': 'book', 'label': 'Digital Books', 'icon': Icons.menu_book_rounded},
    {'id': 'education', 'label': 'Learning Hub', 'icon': Icons.school_rounded},
    {'id': 'historical_news', 'label': 'Newsreels', 'icon': Icons.newspaper_rounded},
    {'id': 'cultural_archive', 'label': 'Cultural Archives', 'icon': Icons.account_balance_rounded},
    {'id': 'retro_game', 'label': 'Retro Games', 'icon': Icons.videogame_asset_rounded},
    {'id': 'movie', 'label': 'Archive Movies', 'icon': Icons.movie_creation_outlined},
  ];

  static const Map<String, List<String>> _subFiltersByType = {
    'documentary': [
      'all',
      'Nature',
      'Wildlife',
      'Science',
      'Space',
      'Technology',
      'History',
      'Geography',
      'Culture',
      'Biography',
      'African history',
    ],
    'education': [
      'all',
      'Computer science',
      'Programming',
      'Mathematics',
      'Physics',
      'Biology',
      'History',
      'Engineering',
    ],
    'cultural_archive': [
      'all',
      'East Africa',
      'Africa',
      'Oral histories',
      'Traditional music',
    ],
  };

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialContentType;
    _scrollController.addListener(_onScroll);
    _loadData();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 450 &&
        !_isSearchingLiveArchive &&
        _hasMoreArchiveItems) {
      _loadNextPageFromLiveArchive();
    }
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _currentArchivePage = 1;
      _hasMoreArchiveItems = true;
    });

    final catalog = await _service.getCatalog(
      contentType: _selectedType,
      subject: _selectedSubFilter != 'all' ? _selectedSubFilter : null,
      search: _searchController.text,
      childSafeOnly: _childSafeOnly,
    );
    final progress = await _service.getAllProgress();
    final favs = await _service.getFavorites();
    final pls = await _service.getPlaylists();

    if (!mounted) return;
    setState(() {
      _items = catalog;
      _continueItems = progress;
      _favoriteItems = favs;
      _playlists = pls;
      _isLoading = false;
    });

    // Automatically trigger live archive fetch for this category in background
    _loadInitialPageFromLiveArchive();
  }

  Future<void> _loadInitialPageFromLiveArchive() async {
    if (_isSearchingLiveArchive) return;
    setState(() => _isSearchingLiveArchive = true);

    try {
      final targetType = _selectedType == 'all' ? 'documentary' : _selectedType;
      final liveItems = await _service.searchLiveInternetArchive(
        contentType: targetType,
        query: _searchController.text,
        page: 1,
        rows: 25,
      );
      if (!mounted) return;
      final existingIds = _items.map((e) => e.externalId).toSet();
      final fresh = liveItems.where((it) => !existingIds.contains(it.externalId)).toList();
      setState(() {
        _items = [..._items, ...fresh];
        _currentArchivePage = 1;
        _hasMoreArchiveItems = liveItems.length >= 18;
        _isSearchingLiveArchive = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isSearchingLiveArchive = false);
    }
  }

  Future<void> _loadNextPageFromLiveArchive() async {
    if (_isSearchingLiveArchive || !_hasMoreArchiveItems) return;
    setState(() => _isSearchingLiveArchive = true);

    try {
      final nextPage = _currentArchivePage + 1;
      final targetType = _selectedType == 'all' ? 'documentary' : _selectedType;
      final liveItems = await _service.searchLiveInternetArchive(
        contentType: targetType,
        query: _searchController.text,
        page: nextPage,
        rows: 25,
      );
      if (!mounted) return;
      final existingIds = _items.map((e) => e.externalId).toSet();
      final fresh = liveItems.where((it) => !existingIds.contains(it.externalId)).toList();
      setState(() {
        _items = [..._items, ...fresh];
        _currentArchivePage = nextPage;
        _hasMoreArchiveItems = liveItems.length >= 18;
        _isSearchingLiveArchive = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isSearchingLiveArchive = false);
    }
  }

  void _openItem(MultimediaItem item) {
    if (item.isAudio) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AudioPlayerScreen(item: item),
        ),
      ).then((_) => _loadData());
      return;
    }

    if (item.isBook) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DigitalBookReaderScreen(item: item),
        ),
      ).then((_) => _loadData());
      return;
    }

    if (item.isRetroGame) {
      _showRetroGameSheet(item);
      return;
    }

    // Video categories (movie, documentary, animation, classic_tv, education,
    // historical_news, cultural_archive)
    _service.saveProgress(
      item: item,
      positionSeconds: 15,
      durationSeconds: item.durationSeconds,
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MoviePlayerScreen(
          movieId: item.externalId.hashCode.abs(),
          title: item.title,
          streamUrl: item.primaryStreamUrl,
          iaIdentifier: item.externalId,
        ),
      ),
    ).then((_) => _loadData());
  }

  void _showRetroGameSheet(MultimediaItem item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF151726),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: item.accentColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(item.typeIcon, color: item.accentColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.emulatorSupported
                            ? 'Browser-Emulated via Internet Archive Emularity'
                            : 'Historical Software Preservation Entry',
                        style: TextStyle(
                          color: item.accentColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              item.description,
              style: const TextStyle(color: Colors.white70, fontSize: 13.5),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(Icons.shield_outlined, color: Colors.greenAccent, size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Safety Verified: Runs inside the sandboxed Archive.org Emularity web player. No binary executables are downloaded to your device.',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: item.accentColor,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  final url = item.emulatorUrl ??
                      'https://archive.org/details/${item.externalId}';
                  launchUrl(
                    Uri.parse(url),
                    mode: LaunchMode.externalApplication,
                  );
                },
                icon: const Icon(Icons.open_in_browser_rounded, color: Colors.white),
                label: const Text(
                  'Launch in Internet Archive Web Emulator',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subFilters = _subFiltersByType[_selectedType];

    return Scaffold(
      backgroundColor: const Color(0xFF0A0B12),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0B12),
        elevation: 0,
        title: const Text(
          'Multimedia Universe',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 19,
          ),
        ),
        actions: [
          // Child-Friendly Browsing Mode Toggle (Part 8.2)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilterChip(
              selected: _childSafeOnly,
              selectedColor: Colors.amber.withValues(alpha: 0.25),
              backgroundColor: const Color(0xFF171A29),
              checkmarkColor: Colors.amber,
              avatar: const Icon(
                Icons.child_care_rounded,
                size: 17,
                color: Colors.amber,
              ),
              label: const Text(
                'Kids Safe',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onSelected: (v) {
                setState(() => _childSafeOnly = v);
                _loadData();
              },
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: ListView(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            // Universal Search Input (Part 17)
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF151828),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.09),
                ),
              ),
              child: TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.white),
                onSubmitted: (_) => _loadData(),
                decoration: InputDecoration(
                  hintText:
                      'Search movies, docs, audiobooks, books, radio, courses...',
                  hintStyle: const TextStyle(
                    color: Colors.white54,
                    fontSize: 13,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: Colors.white70,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.clear_rounded,
                            color: Colors.white54,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            _loadData();
                          },
                        )
                      : IconButton(
                          tooltip: 'Search',
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.redAccent,
                          ),
                          onPressed: _loadData,
                        ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 13-Category Horizontal Switcher
            SizedBox(
              height: 42,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (ctx, idx) {
                  final cat = _categories[idx];
                  final id = cat['id'] as String;
                  final selected = _selectedType == id;
                  return ChoiceChip(
                    selected: selected,
                    selectedColor: const Color(0xFFE50914),
                    backgroundColor: const Color(0xFF161826),
                    avatar: Icon(
                      cat['icon'] as IconData,
                      size: 16,
                      color: selected ? Colors.white : Colors.white70,
                    ),
                    label: Text(
                      cat['label'] as String,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                    onSelected: (_) {
                      setState(() {
                        _selectedType = id;
                        _selectedSubFilter = 'all';
                      });
                      _loadData();
                    },
                  );
                },
              ),
            ),

            // Sub-filters for Documentaries / Learning Hub / Cultural Archives
            if (subFilters != null) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: subFilters.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, i) {
                    final sf = subFilters[i];
                    final active = _selectedSubFilter == sf;
                    return ActionChip(
                      backgroundColor: active
                          ? Colors.tealAccent.withValues(alpha: 0.22)
                          : const Color(0xFF141622),
                      label: Text(
                        sf == 'all' ? 'All Subjects' : sf,
                        style: TextStyle(
                          color: active ? Colors.tealAccent : Colors.white70,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: () {
                        setState(() => _selectedSubFilter = sf);
                        _loadData();
                      },
                    );
                  },
                ),
              ),
            ],

            // Honest Educational Notice when in Learning Hub (Part 14.3)
            if (_selectedType == 'education')
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.teal.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.tealAccent.withValues(alpha: 0.35),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.school_outlined, color: Colors.tealAccent, size: 20),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Learning Hub curates open archival lectures & educational videos for self-paced study (non-accredited educational resources).',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),

            // Personal Library Quick Row (Continue Watching / Listening / Reading)
            if (_selectedType == 'all' && _continueItems.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text(
                'Continue Watching, Listening & Reading',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _continueItems.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, idx) {
                    final prog = _continueItems[idx];
                    final matched = _items.where(
                      (it) => it.externalId == prog['content_external_id'],
                    );
                    final item = matched.isNotEmpty
                        ? matched.first
                        : MultimediaItem.fromJson(prog);
                    return GestureDetector(
                      onTap: () => _openItem(item),
                      child: Container(
                        width: 245,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF171928),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: item.accentColor.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(item.typeIcon, color: item.accentColor, size: 28),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item.isBook
                                        ? 'Resume Page ${prog['current_page'] ?? 1}'
                                        : 'Resume ${item.typeBadgeLabel}',
                                    style: TextStyle(
                                      color: item.accentColor,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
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

            const SizedBox(height: 18),

            // Catalog Grid / List
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_items.isEmpty)
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: const Color(0xFF141624),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.folder_open_rounded,
                      size: 46,
                      color: Colors.white38,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No local items matched this filter.',
                      style: TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: _loadInitialPageFromLiveArchive,
                      icon: const Icon(Icons.travel_explore_rounded),
                      label: const Text('Discover on Internet Archive'),
                    ),
                  ],
                ),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Catalog (${_items.length} Items)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_isSearchingLiveArchive)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF38BDF8),
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF161A2B),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color:
                              const Color(0xFF38BDF8).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.cloud_done_rounded,
                            size: 12,
                            color: Color(0xFF38BDF8),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Live Archive (p. $_currentArchivePage)',
                            style: const TextStyle(
                              color: Color(0xFF38BDF8),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              ..._items.map(_buildMultimediaCard),
              if (_isSearchingLiveArchive)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: Color(0xFF38BDF8),
                    ),
                  ),
                ),
            ],

            // Saved Audio Playlists Section (Part 10.3)
            if (_playlists.isNotEmpty &&
                (_selectedType == 'all' ||
                    _selectedType == 'music' ||
                    _selectedType == 'audiobook')) ...[
              const SizedBox(height: 22),
              const Text(
                'My Audio Playlists',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              ..._playlists.map((pl) {
                final tracks = (pl['tracks'] as List?) ?? const [];
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF151828),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.queue_music_rounded,
                        color: Colors.pinkAccent,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (pl['title'] ?? 'Playlist').toString(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${tracks.length} track(s) • Synced to Personal Library',
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMultimediaCard(MultimediaItem item) {
    final isFav = _favoriteItems.any(
      (f) => f['content_external_id'] == item.externalId,
    );

    String actionLabel = 'Watch Now';
    IconData actionIcon = Icons.play_arrow_rounded;
    if (item.isAudio) {
      actionLabel = item.contentType == 'audiobook'
          ? 'Listen Audiobook'
          : 'Play Audio';
      actionIcon = Icons.headphones_rounded;
    } else if (item.isBook) {
      actionLabel = 'Read Book';
      actionIcon = Icons.menu_book_rounded;
    } else if (item.isRetroGame) {
      actionLabel = 'Launch Emulator';
      actionIcon = Icons.videogame_asset_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF141624),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: item.accentColor.withValues(alpha: 0.28),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _openItem(item),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Thumbnail with graceful fallback (Part 5.2)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  item.thumbnailUrl,
                  width: 92,
                  height: 126,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 92,
                    height: 126,
                    color: const Color(0xFF1E2236),
                    child: Icon(
                      item.typeIcon,
                      color: item.accentColor,
                      size: 36,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Badges Row
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: item.accentColor.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            item.typeBadgeLabel,
                            style: TextStyle(
                              color: item.accentColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (item.releaseYear != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${item.releaseYear}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (item.isArchivedBroadcast)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'ARCHIVED RECORDING',
                              style: TextStyle(
                                color: Colors.amber,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (item.subtitle != null || item.creator != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        item.subtitle ?? item.creator ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      item.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Flexible(
                          flex: 0,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: item.accentColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => _openItem(item),
                            icon: Icon(actionIcon, size: 15),
                            label: Text(
                              actionLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.formattedDuration,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: () async {
                            await _service.toggleFavorite(item);
                            _loadData();
                          },
                          icon: Icon(
                            isFav
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            color: isFav ? Colors.redAccent : Colors.white54,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../movie/screens/movie_detail_screen.dart';
import 'episode_player_screen.dart';
import 'series_detail_screen.dart';

class SeriesDiscoverScreen extends StatefulWidget {
  const SeriesDiscoverScreen({super.key});

  @override
  State<SeriesDiscoverScreen> createState() => _SeriesDiscoverScreenState();
}

class _SeriesDiscoverScreenState extends State<SeriesDiscoverScreen> {
  final BackendApiService _api = BackendApiService.instance;
  final TextEditingController _searchCtrl = TextEditingController();

  static const List<Map<String, String>> _categories = [
    {'id': 'trending', 'label': 'Trending'},
    {'id': 'popular', 'label': 'Popular'},
    {'id': 'top_rated', 'label': 'Top Rated'},
    {'id': 'latest', 'label': 'Latest'},
    {'id': 'korean', 'label': 'Korean'},
    {'id': 'indian', 'label': 'Indian'},
    {'id': 'turkish', 'label': 'Turkish'},
    {'id': 'american', 'label': 'American'},
    {'id': 'african', 'label': 'African'},
    {'id': 'animation', 'label': 'Animation'},
    {'id': 'drama', 'label': 'Drama'},
    {'id': 'crime', 'label': 'Crime'},
    {'id': 'sci_fi', 'label': 'Sci-Fi'},
  ];

  String _selectedCategory = 'trending';
  String _searchMediaType = 'all'; // 'all' | 'tv' | 'movie'
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _continueWatching = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final q = _searchCtrl.text.trim();
      final items = await (q.isNotEmpty
          ? _api.searchMoviesAndSeries(query: q, mediaType: _searchMediaType)
          : _api.discoverSeriesByCategory(category: _selectedCategory));
      List<Map<String, dynamic>> cw = [];
      try {
        cw = await _api.getSeriesContinueWatching();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _items = items;
        _continueWatching = cw;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Widget _availabilityBadge(String? status) {
    if (status == 'playable') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: Colors.green.shade700, borderRadius: BorderRadius.circular(6)),
        child: const Text('Playable', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(6)),
      child: Text(
        status == 'metadata_only' ? 'Coming Soon' : 'TMDB Info',
        style: const TextStyle(color: Colors.white70, fontSize: 10),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSearching = _searchCtrl.text.trim().isNotEmpty;
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0C),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('Series & Discovery'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _searchCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Search movies or TV series...',
                hintStyle: const TextStyle(color: Colors.white54),
                prefixIcon: const Icon(Icons.search, color: Colors.white54),
                suffixIcon: isSearching
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: Colors.white54),
                        onPressed: () {
                          _searchCtrl.clear();
                          _load();
                        },
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFF141418),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              onSubmitted: (_) => _load(),
            ),
            const SizedBox(height: 12),
            if (isSearching)
              Wrap(
                spacing: 8,
                children: [
                  for (final t in const [
                    {'id': 'all', 'label': 'All'},
                    {'id': 'tv', 'label': 'TV Series'},
                    {'id': 'movie', 'label': 'Movies'},
                  ])
                    ChoiceChip(
                      label: Text(t['label']!),
                      selected: _searchMediaType == t['id'],
                      onSelected: (_) {
                        setState(() => _searchMediaType = t['id']!);
                        _load();
                      },
                    ),
                ],
              )
            else
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final cat = _categories[idx];
                    return ChoiceChip(
                      label: Text(cat['label']!),
                      selected: _selectedCategory == cat['id'],
                      onSelected: (_) {
                        setState(() => _selectedCategory = cat['id']!);
                        _load();
                      },
                    );
                  },
                ),
              ),
            const SizedBox(height: 18),
            if (_continueWatching.isNotEmpty) ...[
              const Text(
                'Continue Watching Series',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 150,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _continueWatching.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (_, idx) {
                    final cw = _continueWatching[idx];
                    final prog = (cw['progress_seconds'] as num?)?.toInt() ?? 0;
                    final total = (cw['total_seconds'] as num?)?.toInt() ?? 0;
                    final ratio = total > 0 ? (prog / total).clamp(0.0, 1.0) : 0.0;
                    return GestureDetector(
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => EpisodePlayerScreen(
                              episodeId: (cw['episode_id'] as num).toInt(),
                              seriesId: (cw['series_id'] as num?)?.toInt(),
                              seriesTitle: cw['series_title']?.toString() ?? 'Series',
                              episodeTitle: cw['episode_title']?.toString() ?? 'Episode',
                            ),
                          ),
                        );
                        _load();
                      },
                      child: SizedBox(
                        width: 210,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: (cw['thumbnail_url'] ?? '').toString().isNotEmpty
                                    ? CachedNetworkImage(
                                        imageUrl: cw['thumbnail_url'].toString(),
                                        width: 210,
                                        fit: BoxFit.cover,
                                      )
                                    : Container(
                                        color: Colors.white10,
                                        child: const Center(child: Icon(Icons.play_circle, color: Colors.white)),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            LinearProgressIndicator(value: ratio, minHeight: 3),
                            const SizedBox(height: 4),
                            Text(
                              '${cw['series_title']} • S${cw['season_number']}E${cw['episode_number']}',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
            ],
            Text(
              isSearching ? 'Search Results' : '${_categories.firstWhere((c) => c['id'] == _selectedCategory)['label']} Series',
              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(
                  child: Text('No matching series found.', style: TextStyle(color: Colors.white54)),
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 0.65,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: _items.length,
                itemBuilder: (_, idx) {
                  final sr = _items[idx];
                  final mediaType = sr['media_type']?.toString() ?? 'tv';
                  final localId = (sr['local_series_id'] ?? sr['id']) as num?;
                  return GestureDetector(
                    onTap: () {
                      if (mediaType == 'movie' && sr['tmdb_id'] != null) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => MovieDetailScreen(movieId: (sr['tmdb_id'] as num).toInt()),
                          ),
                        );
                      } else {
                        final tmdbId = sr['tmdb_id'] as num?;
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SeriesDetailScreen(
                              seriesId: localId?.toInt(),
                              tmdbId: tmdbId?.toInt(),
                              initialTitle: sr['title']?.toString(),
                            ),
                          ),
                        );
                      }
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: (sr['poster_url'] ?? '').toString().isNotEmpty
                                    ? CachedNetworkImage(
                                        imageUrl: sr['poster_url'].toString(),
                                        width: double.infinity,
                                        height: double.infinity,
                                        fit: BoxFit.cover,
                                      )
                                    : Container(
                                        color: const Color(0xFF141418),
                                        child: const Center(child: Icon(Icons.tv, color: Colors.white38, size: 36)),
                                      ),
                              ),
                              if (mediaType == 'tv')
                                Positioned(
                                  top: 6,
                                  left: 6,
                                  child: _availabilityBadge(sr['availability_status']?.toString()),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          sr['title']?.toString() ?? '',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${sr['release_year'] ?? ''} • ★ ${((sr['vote_average'] as num?) ?? 0).toStringAsFixed(1)}',
                          style: const TextStyle(color: Colors.white54, fontSize: 11),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

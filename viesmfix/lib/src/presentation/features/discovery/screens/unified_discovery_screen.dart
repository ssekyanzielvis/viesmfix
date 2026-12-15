import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../movie/screens/movie_detail_screen.dart';
import '../../series/screens/series_detail_screen.dart';

class UnifiedDiscoveryScreen extends StatefulWidget {
  const UnifiedDiscoveryScreen({super.key});

  @override
  State<UnifiedDiscoveryScreen> createState() => _UnifiedDiscoveryScreenState();
}

class _UnifiedDiscoveryScreenState extends State<UnifiedDiscoveryScreen> {
  final BackendApiService _api = BackendApiService.instance;
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  bool _loading = true;
  String? _error;
  Map<String, dynamic> _home = {};

  bool _isSearching = false;
  String _searchMediaType = 'all';
  String _searchAvailability = 'all';
  List<Map<String, dynamic>> _searchResults = [];

  @override
  void initState() {
    super.initState();
    _loadHome();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadHome() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.getUnifiedHome();
      if (!mounted) return;
      setState(() {
        _home = data;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load entertainment catalog. Pull to refresh.';
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    if (val.trim().isEmpty) {
      setState(() {
        _isSearching = false;
        _searchResults = [];
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), _runSearch);
  }

  Future<void> _runSearch() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() => _isSearching = true);
    try {
      final res = await _api.unifiedSearch(
        query: q,
        mediaType: _searchMediaType,
        availability: _searchAvailability,
      );
      if (!mounted) return;
      setState(() => _searchResults = res);
    } catch (_) {
      // keep previous state on transient error
    }
  }

  Widget _availabilityChip(Map<String, dynamic> item) {
    final playable = item['is_playable'] == true;
    final state = item['availability_state']?.toString() ?? 'metadata_only';
    final label = playable
        ? (state == 'partially_available' ? 'Partial' : 'Watch Now')
        : (state == 'coming_soon' ? 'Coming Soon' : 'Info Only');
    final color = playable ? Colors.green.shade700 : Colors.black87;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
      child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }

  void _openItem(Map<String, dynamic> item) {
    final mediaType = item['media_type']?.toString() ?? 'movie';
    if (mediaType == 'movie') {
      final tmdbId = (item['tmdb_id'] ?? item['id']) as num?;
      if (tmdbId == null) return;
      if (item['is_playable'] == true) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => MovieDetailScreen(movieId: tmdbId.toInt())),
        );
      } else {
        _openMetadataMovieSheet(tmdbId.toInt(), item);
      }
      return;
    }

    final localId = item['local_series_id'] ?? (item['id'] != null && item['in_cms'] == true ? item['id'] : null);
    final tmdbId = item['tmdb_id'] as num?;
    if (localId is num || tmdbId != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SeriesDetailScreen(
            seriesId: localId is num ? localId.toInt() : null,
            tmdbId: tmdbId?.toInt(),
            initialTitle: item['title']?.toString(),
          ),
        ),
      );
    }
  }

  Future<void> _openMetadataMovieSheet(int tmdbId, Map<String, dynamic> summary) async {
    final detail = await _api.getUnifiedMovieDetail(tmdbId) ?? summary;
    if (!mounted) return;
    bool notified = detail['is_notified'] == true;
    final trailerUrl = detail['trailer_url']?.toString() ?? '';

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141418),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(detail['title']?.toString() ?? '', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: Colors.amber.shade900, borderRadius: BorderRadius.circular(8)),
                child: const Text('NOT AVAILABLE TO WATCH YET', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 10),
              Text(detail['description']?.toString() ?? '', style: const TextStyle(color: Colors.white70, fontSize: 13), maxLines: 5, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (trailerUrl.isNotEmpty)
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.play_circle_outline),
                        label: const Text('Trailer'),
                        onPressed: () => launchUrl(Uri.parse(trailerUrl), mode: LaunchMode.externalApplication),
                      ),
                    ),
                  if (trailerUrl.isNotEmpty) const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: Icon(notified ? Icons.notifications_active : Icons.notifications_none),
                      label: Text(notified ? 'Notified' : 'Notify Me'),
                      onPressed: () async {
                        if (notified) {
                          await _api.unsubscribeNotifyMe(mediaType: 'movie', contentId: tmdbId);
                          setModalState(() => notified = false);
                        } else {
                          await _api.subscribeNotifyMe(
                            mediaType: 'movie',
                            contentId: tmdbId,
                            title: detail['title']?.toString() ?? 'Movie',
                            tmdbId: tmdbId,
                          );
                          setModalState(() => notified = true);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHorizontalSection(String title, List<dynamic>? rawList) {
    final list = (rawList ?? []).cast<Map<String, dynamic>>();
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        ),
        SizedBox(
          height: 205,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, idx) {
              final item = list[idx];
              return GestureDetector(
                onTap: () => _openItem(item),
                child: SizedBox(
                  width: 124,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: (item['poster_url'] ?? '').toString().isNotEmpty
                                  ? CachedNetworkImage(
                                      imageUrl: item['poster_url'].toString(),
                                      width: 124,
                                      height: double.infinity,
                                      fit: BoxFit.cover,
                                    )
                                  : Container(color: const Color(0xFF141418)),
                            ),
                            Positioned(top: 6, left: 6, child: _availabilityChip(item)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        item['title']?.toString() ?? '',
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
        const SizedBox(height: 10),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0C),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('Discover'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _onSearchChanged,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Search movies, TV series...',
                hintStyle: const TextStyle(color: Colors.white54),
                prefixIcon: const Icon(Icons.search, color: Colors.white54),
                filled: true,
                fillColor: const Color(0xFF141418),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ),
          if (_isSearching)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final m in const ['all', 'movie', 'tv'])
                    ChoiceChip(
                      label: Text(m == 'all' ? 'All' : (m == 'movie' ? 'Movies' : 'TV Series')),
                      selected: _searchMediaType == m,
                      onSelected: (_) {
                        setState(() => _searchMediaType = m);
                        _runSearch();
                      },
                    ),
                  for (final a in const ['all', 'playable', 'coming_soon'])
                    ChoiceChip(
                      label: Text(a == 'all' ? 'Any Status' : (a == 'playable' ? 'Available to Watch' : 'Coming Soon')),
                      selected: _searchAvailability == a,
                      onSelected: (_) {
                        setState(() => _searchAvailability = a);
                        _runSearch();
                      },
                    ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!, style: const TextStyle(color: Colors.white70)))
                    : _isSearching
                        ? ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _searchResults.length,
                            itemBuilder: (_, idx) {
                              final item = _searchResults[idx];
                              return ListTile(
                                onTap: () => _openItem(item),
                                leading: (item['poster_url'] ?? '').toString().isNotEmpty
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: CachedNetworkImage(imageUrl: item['poster_url'].toString(), width: 44, height: 64, fit: BoxFit.cover),
                                      )
                                    : const Icon(Icons.movie, color: Colors.white54),
                                title: Text(item['title']?.toString() ?? '', style: const TextStyle(color: Colors.white)),
                                subtitle: Text(
                                  '${item['media_type'] == 'tv' ? 'TV Series' : 'Movie'} • ${item['release_year'] ?? ''}',
                                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                                ),
                                trailing: _availabilityChip(item),
                              );
                            },
                          )
                        : RefreshIndicator(
                            onRefresh: _loadHome,
                            child: ListView(
                              children: [
                                _buildHorizontalSection('Watch Now', _home['watch_now'] as List?),
                                _buildHorizontalSection('Trending Today', _home['trending_today'] as List?),
                                _buildHorizontalSection('Popular Movies', _home['popular_movies'] as List?),
                                _buildHorizontalSection('Popular TV Series', _home['popular_series'] as List?),
                                _buildHorizontalSection('Coming Soon', _home['coming_soon'] as List?),
                                _buildHorizontalSection('Top-Rated Movies', _home['top_rated_movies'] as List?),
                                _buildHorizontalSection('Top-Rated Series', _home['top_rated_series'] as List?),
                                _buildHorizontalSection('Recommended to Watch', _home['recommended_to_watch'] as List?),
                                _buildHorizontalSection('Recommended to Discover', _home['recommended_to_discover'] as List?),
                              ],
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

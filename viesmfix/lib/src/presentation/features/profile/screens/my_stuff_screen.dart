import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../../../core/utils/image_utils.dart';

class MyStuffScreen extends StatefulWidget {
  final int initialTabIndex;

  const MyStuffScreen({super.key, this.initialTabIndex = 0});

  @override
  State<MyStuffScreen> createState() => _MyStuffScreenState();
}

class _MyStuffScreenState extends State<MyStuffScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final BackendApiService _api = BackendApiService.instance;

  List<Map<String, dynamic>> _history = [];
  List<Map<String, dynamic>> _completed = [];
  List<Map<String, dynamic>> _partiallyWatched = [];
  List<Map<String, dynamic>> _favorites = [];
  List<Map<String, dynamic>> _downloads = [];
  List<Map<String, dynamic>> _ratings = [];
  List<Map<String, dynamic>> _comments = [];

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 7,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 6),
    );
    _loadProfileData();
  }

  Future<void> _loadProfileData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    final results = await Future.wait([
      _api.getUserHistory(),
      _api.getUserFavorites(),
      _api.getUserDownloads(),
      _api.getUserRatings(),
      _api.getUserComments(),
    ]);

    final rawHistory = results[0];

    final completed = <Map<String, dynamic>>[];
    final partiallyWatched = <Map<String, dynamic>>[];
    for (final item in rawHistory) {
      final pos = (item['current_position'] as num?)?.toInt() ?? 0;
      final dur = (item['duration'] as num?)?.toInt() ?? 1;
      if (dur > 0 && (pos / dur) >= 0.9) {
        completed.add(item);
      } else {
        partiallyWatched.add(item);
      }
    }

    if (!mounted) return;
    setState(() {
      _history = rawHistory;
      _completed = completed;
      _partiallyWatched = partiallyWatched;
      _favorites = results[1];
      _downloads = results[2];
      _ratings = results[3];
      _comments = results[4];
      _isLoading = false;
    });
  }

  Future<void> _clearWatchHistory() async {
    try {
      final supa = Supabase.instance.client;
      final uid = supa.auth.currentUser?.id;
      if (uid != null) {
        await supa.from('watch_history').delete().eq('user_id', uid);
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _history = [];
      _completed = [];
      _partiallyWatched = [];
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Watch history cleared')),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Widget _buildMovieGrid(
    List<Map<String, dynamic>> items, {
    String? emptyMessage,
    IconData emptyIcon = Icons.movie_filter_outlined,
    Widget Function(Map<String, dynamic>)? badgeBuilder,
  }) {
    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(emptyIcon, size: 64, color: Colors.white24),
            const SizedBox(height: 16),
            Text(
              emptyMessage ?? 'Nothing here yet.',
              style: const TextStyle(color: Colors.white54, fontSize: 16),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 2 / 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final posterUrl = ImageUtils.getPosterUrl(
          item['poster_path']?.toString(),
        );
        final movieId = item['movie_id'] ?? item['id'];
        final title = (item['title'] ?? 'Movie').toString();

        return GestureDetector(
          onTap: () {
            if (movieId != null) {
              context.push('/movie/$movieId');
            }
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (posterUrl.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: posterUrl,
                    fit: BoxFit.cover,
                    placeholder: (context, url) =>
                        Container(color: Colors.white10),
                    errorWidget: (context, url, error) => Container(
                      color: Colors.white10,
                      padding: const EdgeInsets.all(8),
                      alignment: Alignment.center,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                else
                  Container(
                    color: Colors.white10,
                    padding: const EdgeInsets.all(8),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.movie, color: Colors.white54),
                        const SizedBox(height: 6),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (badgeBuilder != null)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: badgeBuilder(item),
                  ),
                if (item.containsKey('current_position') &&
                    item.containsKey('duration'))
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(
                      value: ((item['duration'] as num?) ?? 0) > 0
                          ? (((item['current_position'] as num?) ?? 0) /
                                    ((item['duration'] as num?) ?? 1))
                                .clamp(0.0, 1.0)
                                .toDouble()
                          : 0.0,
                      backgroundColor: Colors.black54,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFFF43F5E),
                      ),
                      minHeight: 4,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCommentsList() {
    if (_comments.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.chat_bubble_outline, size: 64, color: Colors.white24),
            SizedBox(height: 16),
            Text(
              'No comments posted yet.',
              style: TextStyle(color: Colors.white54, fontSize: 16),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _comments.length,
      separatorBuilder: (_, _) => const Divider(color: Colors.white10),
      itemBuilder: (context, index) {
        final comment = _comments[index];
        final movieId = comment['movie_id'];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          onTap: movieId != null ? () => context.push('/movie/$movieId') : null,
          title: Text(
            comment['movie_title']?.toString() ?? 'Movie #$movieId',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: Text(
              comment['content']?.toString() ?? '',
              style: const TextStyle(color: Colors.white70),
            ),
          ),
          trailing: Text(
            comment['created_at']?.toString().split('T').first ?? '',
            style: const TextStyle(color: Colors.white38, fontSize: 12),
          ),
        );
      },
    );
  }

  Widget _buildDownloadsList() {
    if (_downloads.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.download_for_offline_outlined,
              size: 64,
              color: Colors.white24,
            ),
            SizedBox(height: 16),
            Text(
              'No offline downloads yet.',
              style: TextStyle(color: Colors.white54, fontSize: 16),
            ),
          ],
        ),
      );
    }

    double totalUsedMB = 0;
    for (final dl in _downloads) {
      totalUsedMB += ((dl['size_mb'] as num?) ?? 0).toDouble();
    }
    final totalUsedGB = (totalUsedMB / 1024).toStringAsFixed(1);
    const totalFreeGB = 12.0;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          color: Colors.black26,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Offline Downloads Storage',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '$totalUsedGB GB Used / $totalFreeGB GB Capacity',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: ((totalUsedMB / 1024) / totalFreeGB).clamp(0.0, 1.0),
                backgroundColor: Colors.white10,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  Color(0xFFF43F5E),
                ),
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _downloads.length,
            itemBuilder: (context, index) {
              final dl = _downloads[index];
              final sizeStr = (((dl['size_mb'] as num?) ?? 0) / 1024)
                  .toStringAsFixed(1);

              String expiresStr = 'Active License';
              if (dl['expires_at'] != null) {
                final expires = DateTime.tryParse(dl['expires_at'].toString());
                if (expires != null) {
                  final days = expires.difference(DateTime.now()).inDays;
                  expiresStr = days > 0 ? 'Expires in $days days' : 'Expired';
                }
              }

              return Card(
                color: Colors.white10,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const Icon(
                    Icons.download_done,
                    color: Color(0xFFF43F5E),
                    size: 32,
                  ),
                  title: Text(
                    dl['title']?.toString() ?? 'Movie #${dl['content_id']}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black45,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                dl['quality']?.toString() ?? '720p',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '$sizeStr GB',
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          expiresStr,
                          style: TextStyle(
                            color: expiresStr == 'Expired'
                                ? Colors.redAccent
                                : Colors.amber,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  trailing: IconButton(
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Colors.white38,
                    ),
                    onPressed: () {
                      _api.deleteDownload(dl['id'].toString());
                      setState(() {
                        _downloads.removeAt(index);
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Download deleted')),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'My Stuff',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _loadProfileData,
          ),
          IconButton(
            icon: const Icon(Icons.delete_sweep),
            tooltip: 'Clear Watch History',
            onPressed: _clearWatchHistory,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: const Color(0xFFF43F5E),
          labelColor: const Color(0xFFF43F5E),
          unselectedLabelColor: Colors.white54,
          tabs: const [
            Tab(text: 'History'),
            Tab(text: 'Favorites'),
            Tab(text: 'Downloads'),
            Tab(text: 'Completed'),
            Tab(text: 'Partially Watched'),
            Tab(text: 'Ratings'),
            Tab(text: 'Comments'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFFF43F5E)),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                _buildMovieGrid(
                  _history,
                  emptyMessage: 'Your watch history is empty.',
                  emptyIcon: Icons.history,
                ),
                _buildMovieGrid(
                  _favorites,
                  emptyMessage: 'You haven\'t favorited any movies yet.',
                  emptyIcon: Icons.favorite_border,
                ),
                _buildDownloadsList(),
                _buildMovieGrid(
                  _completed,
                  emptyMessage: 'No completed movies yet.',
                  emptyIcon: Icons.check_circle_outline,
                ),
                _buildMovieGrid(
                  _partiallyWatched,
                  emptyMessage: 'No movies currently in progress.',
                  emptyIcon: Icons.play_circle_outline,
                ),
                _buildMovieGrid(
                  _ratings,
                  emptyMessage: 'You haven\'t rated any movies yet.',
                  emptyIcon: Icons.star_border,
                  badgeBuilder: (item) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.star, color: Colors.amber, size: 12),
                          const SizedBox(width: 4),
                          Text(
                            '${item['rating'] ?? 0}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                _buildCommentsList(),
              ],
            ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../../../core/utils/image_utils.dart';

class MyStuffScreen extends StatefulWidget {
  const MyStuffScreen({super.key});

  @override
  State<MyStuffScreen> createState() => _MyStuffScreenState();
}

class _MyStuffScreenState extends State<MyStuffScreen> with SingleTickerProviderStateMixin {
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
    _tabController = TabController(length: 7, vsync: this);
    _loadProfileData();
  }

  Future<void> _loadProfileData() async {
    setState(() => _isLoading = true);

    final results = await Future.wait([
      _api.getUserHistory(),
      _api.getUserFavorites(),
      _api.getUserDownloads(),
      _api.getUserRatings(),
      _api.getUserComments(),
    ]);

    final rawHistory = results[0];
    
    // Categorize history
    final completed = <Map<String, dynamic>>[];
    final partiallyWatched = <Map<String, dynamic>>[];
    for (var item in rawHistory) {
      final pos = item['current_position'] as int? ?? 0;
      final dur = item['duration'] as int? ?? 1;
      // If watched > 90%, consider completed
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

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Widget _buildMovieGrid(List<Map<String, dynamic>> items, {String? emptyMessage, Widget Function(Map<String, dynamic>)? badgeBuilder}) {
    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.movie_filter_outlined, size: 64, color: Colors.white24),
            const SizedBox(height: 16),
            Text(emptyMessage ?? 'Nothing here yet.', style: const TextStyle(color: Colors.white54, fontSize: 16)),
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
        final posterUrl = ImageUtils.getPosterUrl(item['poster_path']);
        
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (posterUrl.isNotEmpty)
                CachedNetworkImage(
                  imageUrl: posterUrl,
                  fit: BoxFit.cover,
                  placeholder: (context, url) => Container(color: Colors.white10),
                  errorWidget: (context, url, error) => Container(color: Colors.white10, child: const Icon(Icons.error, color: Colors.white54)),
                )
              else
                Container(color: Colors.white10, child: const Icon(Icons.movie, color: Colors.white54)),
              
              if (badgeBuilder != null)
                Positioned(
                  top: 4, right: 4,
                  child: badgeBuilder(item),
                ),
                
              // Progress bar for history
              if (item.containsKey('current_position') && item.containsKey('duration'))
                Positioned(
                  bottom: 0, left: 0, right: 0,
                  child: LinearProgressIndicator(
                    value: (item['duration'] > 0) ? (item['current_position'] / item['duration']) : 0,
                    backgroundColor: Colors.black54,
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFF43F5E)),
                    minHeight: 4,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCommentsList() {
    if (_comments.isEmpty) {
      return const Center(child: Text('No comments posted.', style: TextStyle(color: Colors.white54)));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _comments.length,
      separatorBuilder: (_, __) => const Divider(color: Colors.white10),
      itemBuilder: (context, index) {
        final comment = _comments[index];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(comment['movie_title'] ?? 'Unknown Movie', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: Text(comment['content'] ?? '', style: const TextStyle(color: Colors.white70)),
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
      return const Center(child: Text('No downloads.', style: TextStyle(color: Colors.white54)));
    }
    
    // Calculate storage usage
    double totalUsedMB = 0;
    for (var dl in _downloads) {
      totalUsedMB += (dl['size_mb'] ?? 0).toDouble();
    }
    final totalUsedGB = (totalUsedMB / 1024).toStringAsFixed(1);
    final totalFreeGB = 12.0; // Mock total capacity
    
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
                  const Text('Device Storage', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  Text('$totalUsedGB GB Used / $totalFreeGB GB Free', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: (totalUsedMB / 1024) / totalFreeGB,
                backgroundColor: Colors.white10,
                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFF43F5E)),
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
              final sizeStr = ((dl['size_mb'] ?? 0) / 1024).toStringAsFixed(1);
              
              // Calculate expiration
              String expiresStr = "Unknown";
              if (dl['expires_at'] != null) {
                final expires = DateTime.parse(dl['expires_at']);
                final days = expires.difference(DateTime.now()).inDays;
                expiresStr = days > 0 ? "Expires in $days days" : "Expired";
              }

              return Card(
                color: Colors.white10,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Icon(Icons.download_done, color: Color(0xFFF43F5E), size: 32),
                      if (dl['drm_key_id'] != null)
                        const Positioned(bottom: -4, right: -4, child: Icon(Icons.lock, color: Colors.greenAccent, size: 12)),
                    ],
                  ),
                  title: Text('Movie #${dl['content_id']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                              decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(4)),
                              child: Text(dl['quality'] ?? 'HD', style: const TextStyle(color: Colors.white70, fontSize: 10)),
                            ),
                            const SizedBox(width: 8),
                            Text('$sizeStr GB', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(expiresStr, style: TextStyle(color: expiresStr == 'Expired' ? Colors.redAccent : Colors.amber, fontSize: 11)),
                      ],
                    ),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.white38),
                    onPressed: () {
                      _api.deleteDownload(dl['id']);
                      setState(() {
                        _downloads.removeAt(index);
                      });
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Download deleted')));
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
        title: const Text('My Stuff', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep),
            tooltip: 'Clear History',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('History cleared (mock)')));
            },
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
            Tab(text: 'Completed'),
            Tab(text: 'Partially Watched'),
            Tab(text: 'Favorites'),
            Tab(text: 'Downloads'),
            Tab(text: 'Ratings'),
            Tab(text: 'Comments'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFF43F5E)))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildMovieGrid(_history, emptyMessage: 'Your watch history is empty.'),
                _buildMovieGrid(_completed, emptyMessage: 'No completed movies yet.'),
                _buildMovieGrid(_partiallyWatched, emptyMessage: 'No movies in progress.'),
                _buildMovieGrid(_favorites, emptyMessage: 'You haven\'t favorited any movies.'),
                _buildDownloadsList(),
                _buildMovieGrid(_ratings, emptyMessage: 'You haven\'t rated any movies.', badgeBuilder: (item) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(4)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star, color: Colors.amber, size: 12),
                        const SizedBox(width: 4),
                        Text('${item['rating'] ?? 0}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  );
                }),
                _buildCommentsList(),
              ],
            ),
    );
  }
}

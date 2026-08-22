import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../services/api/backend_api_service.dart';
import 'live_player_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';

final liveStreamsProvider = FutureProvider.family<List<Map<String, dynamic>>, String?>((ref, category) async {
  final api = BackendApiService.instance;
  return api.getLiveStreams(category: category);
});

class LiveHubScreen extends ConsumerStatefulWidget {
  const LiveHubScreen({super.key});

  @override
  ConsumerState<LiveHubScreen> createState() => _LiveHubScreenState();
}

class _LiveHubScreenState extends ConsumerState<LiveHubScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final List<String> _categories = [
    'All',
    'Movies',
    'TV Shows',
    'Live Sports',
    'Live News',
    'Live TV',
    'Events',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _categories.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Live TV'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: _categories.map((c) => Tab(text: c)).toList(),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: _categories.map((c) {
          final queryCategory = c == 'All' ? null : c;
          return _LiveStreamGrid(category: queryCategory);
        }).toList(),
      ),
    );
  }
}

class _LiveStreamGrid extends ConsumerWidget {
  final String? category;
  
  const _LiveStreamGrid({this.category});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streamsState = ref.watch(liveStreamsProvider(category));

    return streamsState.when(
      data: (streams) {
        if (streams.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.live_tv, size: 64, color: Colors.white24),
                const SizedBox(height: 16),
                Text('No streams available for ${category ?? 'this category'}.'),
              ],
            ),
          );
        }

        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 16 / 9,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: streams.length,
          itemBuilder: (context, index) {
            final stream = streams[index];
            final bool isLive = stream['status'] == 'live';

            return InkWell(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => LivePlayerScreen(
                      streamId: stream['id'],
                      title: stream['title'],
                      streamUrl: stream['stream_url'],
                      viewerCount: stream['viewer_count'] ?? 0,
                      isLive: isLive,
                    ),
                  ),
                );
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CachedNetworkImage(
                      imageUrl: stream['thumbnail_url'] ?? '',
                      fit: BoxFit.cover,
                      placeholder: (context, url) => Container(color: Colors.white10),
                      errorWidget: (context, url, error) => Container(color: Colors.white10, child: const Icon(Icons.error)),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withOpacity(0.8),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isLive ? const Color(0xFFF43F5E) : Colors.grey,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          isLive ? 'LIVE' : stream['status'].toString().toUpperCase(),
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.visibility, color: Colors.white, size: 10),
                            const SizedBox(width: 4),
                            Text(
                              '${stream['viewer_count'] ?? 0}',
                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 8,
                      left: 8,
                      right: 8,
                      child: Text(
                        stream['title'] ?? 'Unknown Stream',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error loading streams: $e')),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../../../domain/entities/movie_entity.dart';
import '../../../providers/theme_provider.dart';
import '../../../widgets/movie_card.dart';
import '../../../widgets/movie_section.dart';
import '../../../widgets/hero_section.dart';
import '../../../widgets/loading_shimmer.dart';
import '../../movie/screens/movie_detail_screen.dart';
import '../../search/screens/search_screen.dart';
import '../../notifications/screens/notifications_screen.dart';
import '../../profile/screens/user_profile_screen.dart';
import '../../../../core/themes/colors.dart';

final homeFeedProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final api = BackendApiService.instance;
  final data = await api.getHomeFeed();
  return List<Map<String, dynamic>>.from(data['categories'] ?? []);
});

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homeFeedState = ref.watch(homeFeedProvider);

    return Scaffold(
      extendBodyBehindAppBar: true, // Allow hero image to flow under AppBar
      appBar: AppBar(
        title: const Text('ViesMFix', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.2)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.8),
                Colors.transparent,
              ],
            ),
          ),
        ),
        actions: [
          Consumer(
            builder: (context, ref, child) {
              final notificationsState = ref.watch(notificationsProvider);
              int unreadCount = 0;
              if (notificationsState.hasValue) {
                unreadCount = notificationsState.value!.where((n) => n['is_read'] != true).length;
              }
              
              return Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.notifications),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (context) => const NotificationsScreen()),
                      );
                    },
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: errorRed,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          unreadCount > 9 ? '9+' : unreadCount.toString(),
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (context) => const SearchScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'Profile',
            icon: const Icon(Icons.person),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (context) => const UserProfileScreen()),
              );
            },
          ),
        ],
      ),
      body: homeFeedState.when(
        data: (categories) {
          if (categories.isEmpty) {
            return const Center(child: Text('No recommendations available.'));
          }

          MovieEntity? heroMovie;
          
          // Try to extract the first valid movie for the hero banner
          for (final cat in categories) {
            final List<dynamic> rawMovies = cat['movies'] ?? [];
            if (rawMovies.isNotEmpty) {
              final m = rawMovies.first;
              heroMovie = MovieEntity(
                id: m['id'],
                title: m['title'],
                overview: m['overview'] ?? '',
                posterPath: m['poster_path'],
                backdropPath: m['backdrop_path'],
                releaseDate: m['release_date'],
                voteAverage: (m['vote_average'] as num?)?.toDouble(),
                voteCount: m['vote_count'] as int?,
                popularity: (m['popularity'] as num?)?.toDouble() ?? 0.0,
              );
              break;
            }
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (heroMovie != null)
                  HeroSection(
                    movie: heroMovie,
                    onPlayPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => MovieDetailScreen(movieId: heroMovie!.id),
                        ),
                      );
                    },
                    onInfoPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => MovieDetailScreen(movieId: heroMovie!.id),
                        ),
                      );
                    },
                  )
                else
                  const SizedBox(height: kToolbarHeight + 40), // Spacing if no hero

                // Render all categories
                ...categories.map((category) {
                  final String title = category['title'];
                  final List<dynamic> rawMovies = category['movies'] ?? [];
                  
                  if (rawMovies.isEmpty) return const SizedBox.shrink();

                  final movies = rawMovies.map((m) => MovieEntity(
                    id: m['id'],
                    title: m['title'],
                    overview: m['overview'] ?? '',
                    posterPath: m['poster_path'],
                    backdropPath: m['backdrop_path'],
                    releaseDate: m['release_date'],
                    voteAverage: (m['vote_average'] as num?)?.toDouble(),
                    voteCount: m['vote_count'] as int?,
                    popularity: (m['popularity'] as num?)?.toDouble() ?? 0.0,
                  )).toList();

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: MovieSection(
                      title: title,
                      children: movies.map((movie) {
                        return MovieCard(
                          movie: movie,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (context) =>
                                    MovieDetailScreen(movieId: movie.id),
                              ),
                            );
                          },
                        );
                      }).toList(),
                    ),
                  );
                }),
              ],
            ),
          );
        },
        loading: () => SingleChildScrollView(
          child: Column(
            children: [
              Container(height: 500, color: darkSurfaceVariant), // Placeholder for Hero
              ...List.generate(4, (index) => Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 24),
                child: MovieSection(
                  title: 'Loading...',
                  children: List.generate(5, (_) => const MovieCardShimmer()),
                ),
              )),
            ],
          ),
        ),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: errorRed),
              const SizedBox(height: 16),
              Text('Failed to load feed: $error'),
              TextButton(
                onPressed: () => ref.refresh(homeFeedProvider),
                child: const Text('Retry'),
              )
            ],
          ),
        ),
      ),
    );
  }
}

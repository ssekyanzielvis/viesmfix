import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/movie_entity.dart';
import '../../data/mappers/movie_mapper.dart';
import '../../data/models/remote/tmdb_movie_model.dart';
import 'app_providers.dart';
import '../../domain/repositories/movie_repository.dart';

class CatalogFilterState {
  final String mediaType; // 'all', 'movie', 'tv'
  final String categoryId; // e.g. 'trending', 'series', 'nollywood', 'kung_fu', etc.
  final String countryCode; // 'ALL', 'UG', 'NG', 'ZA', 'US', 'IN', 'CN', etc.
  final String ageRating; // 'all', 'family', 'pg', '16+', '18+'
  final String sortBy; // 'popularity.desc', 'vote_average.desc', 'primary_release_date.desc', 'country_asc', 'title_asc'
  final String searchQuery;

  const CatalogFilterState({
    this.mediaType = 'all',
    this.categoryId = 'trending',
    this.countryCode = 'ALL',
    this.ageRating = 'all',
    this.sortBy = 'popularity.desc',
    this.searchQuery = '',
  });

  CatalogFilterState copyWith({
    String? mediaType,
    String? categoryId,
    String? countryCode,
    String? ageRating,
    String? sortBy,
    String? searchQuery,
  }) {
    return CatalogFilterState(
      mediaType: mediaType ?? this.mediaType,
      categoryId: categoryId ?? this.categoryId,
      countryCode: countryCode ?? this.countryCode,
      ageRating: ageRating ?? this.ageRating,
      sortBy: sortBy ?? this.sortBy,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

final catalogFilterProvider = StateProvider<CatalogFilterState>(
  (ref) => const CatalogFilterState(),
);

final adult18VerifiedProvider = StateProvider<bool>((ref) => false);

class HomeRowRequest {
  final String categoryId;
  final String mediaType;
  final String countryCode;
  final String ageRating;
  final String sortBy;

  const HomeRowRequest({
    required this.categoryId,
    this.mediaType = 'all',
    this.countryCode = 'ALL',
    this.ageRating = 'all',
    this.sortBy = 'popularity.desc',
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HomeRowRequest &&
          runtimeType == other.runtimeType &&
          categoryId == other.categoryId &&
          mediaType == other.mediaType &&
          countryCode == other.countryCode &&
          ageRating == other.ageRating &&
          sortBy == other.sortBy;

  @override
  int get hashCode =>
      Object.hash(categoryId, mediaType, countryCode, ageRating, sortBy);
}

final homeCategoryRowProvider =
    FutureProvider.family<List<MovieEntity>, HomeRowRequest>((ref, req) async {
      ref.keepAlive();
      final backendService = ref.watch(backendApiServiceProvider);
      final response = await backendService.discoverCatalogContent(
        page: 1,
        mediaType: req.mediaType,
        categoryId: req.categoryId,
        countryCode: req.countryCode,
        ageRating: req.ageRating,
        sortBy: req.sortBy,
      );
      return MovieMapper.fromTMDBModelList(response.results);
    });

/// Fetches curated spotlight movies for the Hero banner with bounded cold-start payload.
final heroSpotlightMoviesProvider =
    FutureProvider.family<List<MovieEntity>, HomeRowRequest>((ref, req) async {
      ref.keepAlive();
      final backendService = ref.watch(backendApiServiceProvider);
      final Map<int, TMDBMovieModel> byId = {};

      // Fetch a bounded set of DB movies + page 1 discovery in parallel for fast cold start
      final dbFuture = backendService
          .getMovies(page: 1, limit: 25)
          .timeout(const Duration(seconds: 3))
          .catchError((_) => <Map<String, dynamic>>[]);

      final discoveryFuture = backendService
          .discoverCatalogContent(
            page: 1,
            mediaType: req.mediaType,
            categoryId: req.categoryId,
            countryCode: req.countryCode,
            ageRating: req.ageRating,
            sortBy: req.sortBy,
          )
          .catchError(
            (_) => TMDBMovieListResponse(
              page: 1,
              results: [],
              totalPages: 1,
              totalResults: 0,
            ),
          );

      final dbMovies = await dbFuture;
      for (final raw in dbMovies) {
        try {
          final m = TMDBMovieModel.fromJson(raw);
          byId[m.id] = m;
        } catch (_) {}
      }

      final resp = await discoveryFuture;
      for (final m in resp.results) {
        byId.putIfAbsent(m.id, () => m);
      }

      final list = byId.values.toList();
      final capped = list.length > 15 ? list.sublist(0, 15) : list;
      return MovieMapper.fromTMDBModelList(capped);
    });

final catalogDiscoveryProvider = FutureProvider<List<MovieEntity>>((ref) async {
  final filter = ref.watch(catalogFilterProvider);
  final backendService = ref.watch(backendApiServiceProvider);

  final response = await backendService.discoverCatalogContent(
    page: 1,
    mediaType: filter.mediaType,
    categoryId: filter.categoryId,
    countryCode: filter.countryCode,
    ageRating: filter.ageRating,
    sortBy: filter.sortBy,
    searchQuery: filter.searchQuery,
  );
  return MovieMapper.fromTMDBModelList(response.results);
});

// Trending Movies Provider
final trendingMoviesProvider = FutureProvider<List<MovieEntity>>((ref) async {
  final repository = ref.watch(movieRepositoryProvider);
  return repository.getTrendingMovies();
});

// Popular Movies Provider
final popularMoviesProvider = FutureProvider<List<MovieEntity>>((ref) async {
  final repository = ref.watch(movieRepositoryProvider);
  return repository.getPopularMovies();
});

// Upcoming Movies Provider
final upcomingMoviesProvider = FutureProvider<List<MovieEntity>>((ref) async {
  final repository = ref.watch(movieRepositoryProvider);
  return repository.getUpcomingMovies();
});

// Now Playing Movies Provider
final nowPlayingMoviesProvider = FutureProvider<List<MovieEntity>>((ref) async {
  final repository = ref.watch(movieRepositoryProvider);
  return repository.getNowPlayingMovies();
});

// Movie Details Provider (with family modifier for different movie IDs)
final movieDetailsProvider = FutureProvider.family<MovieDetailEntity, int>((
  ref,
  movieId,
) async {
  final repository = ref.watch(movieRepositoryProvider);
  return repository.getMovieDetails(movieId);
});

// Search Results Provider
final searchQueryProvider = StateProvider<String>((ref) => '');
final searchFiltersProvider = StateProvider<Map<String, dynamic>>((ref) => {});

final searchResultsProvider = FutureProvider<List<MovieEntity>>((ref) async {
  final query = ref.watch(searchQueryProvider);
  final filters = ref.watch(searchFiltersProvider);
  final repository = ref.watch(movieRepositoryProvider);

  if (query.isEmpty && filters.isEmpty) {
    final trending = await repository.getTrendingMovies();
    if (trending.isNotEmpty) return trending;
    return repository.getPopularMovies();
  }

  return repository.searchMovies(query: query, filters: filters);
});

// Genres Provider
final genresProvider = FutureProvider<List<Genre>>((ref) async {
  final repository = ref.watch(movieRepositoryProvider);
  return repository.getGenres();
});

// Paginated feeds for home sections
class PaginatedMoviesNotifier
    extends StateNotifier<AsyncValue<List<MovieEntity>>> {
  final MovieRepository repository;
  final Future<List<MovieEntity>> Function(int page) fetcher;
  int _page = 1;

  PaginatedMoviesNotifier({required this.repository, required this.fetcher})
    : super(const AsyncValue.loading()) {
    loadInitial();
  }

  Future<void> loadInitial() async {
    state = const AsyncValue.loading();
    try {
      final items = await fetcher(_page);
      state = AsyncValue.data(items);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> loadMore() async {
    final current = state;
    _page++;
    try {
      final nextItems = await fetcher(_page);
      final combined = [
        ...current.valueOrNull ?? const <MovieEntity>[],
        ...nextItems,
      ];
      state = AsyncValue.data(combined);
    } catch (e, st) {
      // rollback page on failure
      _page--;
      state = AsyncValue.error(e, st);
    }
  }
}

final trendingFeedProvider =
    StateNotifierProvider<
      PaginatedMoviesNotifier,
      AsyncValue<List<MovieEntity>>
    >((ref) {
      final repo = ref.watch(movieRepositoryProvider);
      return PaginatedMoviesNotifier(
        repository: repo,
        fetcher: (page) => repo.getTrendingMovies(page: page),
      );
    });

final popularFeedProvider =
    StateNotifierProvider<
      PaginatedMoviesNotifier,
      AsyncValue<List<MovieEntity>>
    >((ref) {
      final repo = ref.watch(movieRepositoryProvider);
      return PaginatedMoviesNotifier(
        repository: repo,
        fetcher: (page) => repo.getPopularMovies(page: page),
      );
    });

final upcomingFeedProvider =
    StateNotifierProvider<
      PaginatedMoviesNotifier,
      AsyncValue<List<MovieEntity>>
    >((ref) {
      final repo = ref.watch(movieRepositoryProvider);
      return PaginatedMoviesNotifier(
        repository: repo,
        fetcher: (page) => repo.getUpcomingMovies(page: page),
      );
    });

final nowPlayingFeedProvider =
    StateNotifierProvider<
      PaginatedMoviesNotifier,
      AsyncValue<List<MovieEntity>>
    >((ref) {
      final repo = ref.watch(movieRepositoryProvider);
      return PaginatedMoviesNotifier(
        repository: repo,
        fetcher: (page) => repo.getNowPlayingMovies(page: page),
      );
    });

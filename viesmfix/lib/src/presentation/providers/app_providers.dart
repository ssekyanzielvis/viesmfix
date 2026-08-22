import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/api/backend_api_service.dart';
import '../../services/api/tmdb_service.dart';
import '../../data/repositories/movie_repository_impl.dart';
import '../../domain/repositories/movie_repository.dart';

// Backend API Service Provider (PRIMARY — the app's movie data source)
final backendApiServiceProvider = Provider<BackendApiService>((ref) {
  return BackendApiService.instance;
});

// TMDB Service Provider (kept available for last-resort use only, e.g. where_to_watch_screen)
// NOT wired into the movie repository.
final tmdbServiceProvider = Provider<TMDBService>((ref) {
  return TMDBService();
});

// Movie Repository Provider — backed by own backend, not TMDB
final movieRepositoryProvider = Provider<MovieRepository>((ref) {
  return MovieRepositoryImpl(ref.watch(backendApiServiceProvider));
});

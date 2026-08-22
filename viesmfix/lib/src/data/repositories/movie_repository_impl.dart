import '../../domain/entities/movie_entity.dart';
import '../../domain/repositories/movie_repository.dart';
import '../../services/api/backend_api_service.dart';
import '../mappers/movie_mapper.dart';

/// Movie repository backed by the platform's own backend API.
/// TMDB is NOT called here — data comes exclusively from /api/v1/catalog/*.
class MovieRepositoryImpl implements MovieRepository {
  final BackendApiService _backendService;

  MovieRepositoryImpl(this._backendService);

  @override
  Future<List<MovieEntity>> getTrendingMovies({int page = 1}) async {
    final response = await _backendService.getTrendingMovies(page: page);
    return MovieMapper.fromTMDBModelList(response.results);
  }

  @override
  Future<List<MovieEntity>> getPopularMovies({int page = 1}) async {
    final response = await _backendService.getPopularMovies(page: page);
    return MovieMapper.fromTMDBModelList(response.results);
  }

  @override
  Future<List<MovieEntity>> getUpcomingMovies({int page = 1}) async {
    final response = await _backendService.getUpcomingMovies(page: page);
    return MovieMapper.fromTMDBModelList(response.results);
  }

  @override
  Future<List<MovieEntity>> getNowPlayingMovies({int page = 1}) async {
    final response = await _backendService.getNowPlayingMovies(page: page);
    return MovieMapper.fromTMDBModelList(response.results);
  }

  @override
  Future<MovieDetailEntity> getMovieDetails(int movieId) async {
    final response = await _backendService.getMovieDetails(movieId);
    return MovieMapper.fromTMDBDetailModel(response);
  }

  @override
  Future<List<MovieEntity>> searchMovies({String? query, Map<String, dynamic>? filters, int page = 1}) async {
    final response = await _backendService.searchMovies(query: query, filters: filters, page: page);
    return MovieMapper.fromTMDBModelList(response.results);
  }

  @override
  Future<List<MovieEntity>> discoverMovies({
    int page = 1,
    List<int>? withGenres,
    String? sortBy,
  }) async {
    final response = await _backendService.discoverMovies(
      page: page,
      withGenres: withGenres,
      sortBy: sortBy,
    );
    return MovieMapper.fromTMDBModelList(response.results);
  }

  @override
  Future<List<Genre>> getGenres() async {
    final response = await _backendService.getGenres();
    return response.map((g) => Genre(id: g.id, name: g.name)).toList();
  }
}

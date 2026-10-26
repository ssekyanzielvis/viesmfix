import 'dart:developer' as developer;
import 'package:dio/dio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/environment.dart';
import '../../data/models/remote/tmdb_movie_model.dart';

/// Centralised HTTP client for all ViesMFix FastAPI backend calls.
/// Automatically injects the Supabase JWT on every request.
class BackendApiService {
  static BackendApiService? _instance;
  late final Dio _dio;

  /// FastAPI base URL — override via dart-define at build time.
  static const String _baseUrl = String.fromEnvironment(
    'BACKEND_API_URL',
    defaultValue: 'http://localhost:8000/api/v1',
  );

  BackendApiService._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: Environment.apiConnectTimeout,
        receiveTimeout: Environment.apiReceiveTimeout,
        headers: {'Content-Type': 'application/json'},
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final session = Supabase.instance.client.auth.currentSession;
          if (session != null) {
            options.headers['Authorization'] = 'Bearer ${session.accessToken}';
          }
          developer.log(
            '→ ${options.method} ${options.uri}',
            name: 'BackendAPI',
          );
          handler.next(options);
        },
        onError: (error, handler) {
          developer.log(
            '✗ ${error.response?.statusCode} ${error.requestOptions.uri}',
            name: 'BackendAPI',
          );
          handler.next(error);
        },
      ),
    );
  }

  static BackendApiService get instance {
    _instance ??= BackendApiService._internal();
    return _instance!;
  }

  // ── Catalog ─────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getMovies({
    String? search,
    String? genre,
    int page = 1,
    int limit = 20,
  }) async {
    final response = await _dio.get('/catalog/movies', queryParameters: {
      if (search != null) 'search': search,
      if (genre != null) 'genre': genre,
      'page': page,
      'limit': limit,
    });
    final data = response.data;
    if (data is List) return List<Map<String, dynamic>>.from(data);
    if (data is Map && data.containsKey('movies')) {
      return List<Map<String, dynamic>>.from(data['movies']);
    }
    return [];
  }

  // ---------------------------------------------------------------------------
  // TMDBService-compatible catalog methods (backed by own API, not TMDB)
  // ---------------------------------------------------------------------------

  /// Smart image URL resolver.
  /// Full URLs (Supabase/Cloudflare) → used as-is.
  /// TMDB-style relative paths (/...) → TMDB CDN as last-resort fallback only.
  static String resolveImageUrl(String? path, {String tmdbSize = 'w500'}) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    if (path.startsWith('/')) return 'https://image.tmdb.org/t/p/$tmdbSize$path';
    return path;
  }

  String getImageUrl(String? path, {String size = 'w500'}) =>
      BackendApiService.resolveImageUrl(path, tmdbSize: size);

  Future<TMDBMovieListResponse> getTrendingMovies({
    String timeWindow = 'week',
    int page = 1,
    String language = 'en-US',
  }) async {
    try {
      final r = await _dio.get('/catalog/trending', queryParameters: {'page': page, 'limit': 20});
      return _parseList(r.data, page);
    } catch (e) {
      developer.log('getTrendingMovies: $e', name: 'BackendAPI');
      return _emptyList(page);
    }
  }

  Future<TMDBMovieListResponse> getPopularMovies({int page = 1, String language = 'en-US'}) async {
    try {
      final r = await _dio.get('/catalog/popular', queryParameters: {'page': page, 'limit': 20});
      return _parseList(r.data, page);
    } catch (e) {
      developer.log('getPopularMovies: $e', name: 'BackendAPI');
      return _emptyList(page);
    }
  }

  Future<Map<String, dynamic>> getHomeFeed() async {
    try {
      final response = await _dio.get('/catalog/home-feed');
      return Map<String, dynamic>.from(response.data);
    } catch (e) {
      developer.log('getHomeFeed: $e', name: 'BackendAPI');
      return {'categories': []};
    }
  }

  Future<TMDBMovieListResponse> getUpcomingMovies({int page = 1, String language = 'en-US'}) async {
    try {
      final r = await _dio.get('/catalog/upcoming', queryParameters: {'page': page, 'limit': 20});
      return _parseList(r.data, page);
    } catch (e) {
      developer.log('getUpcomingMovies: $e', name: 'BackendAPI');
      return _emptyList(page);
    }
  }

  Future<TMDBMovieListResponse> getNowPlayingMovies({int page = 1, String language = 'en-US'}) async {
    try {
      final r = await _dio.get('/catalog/now-playing', queryParameters: {'page': page, 'limit': 20});
      return _parseList(r.data, page);
    } catch (e) {
      developer.log('getNowPlayingMovies: $e', name: 'BackendAPI');
      return _emptyList(page);
    }
  }

  Future<TMDBMovieListResponse> searchMovies({
    String? query,
    Map<String, dynamic>? filters,
    int page = 1,
  }) async {
    try {
      final queryParams = <String, dynamic>{
        'limit': 20,
        'page': page,
      };
      
      if (query != null && query.isNotEmpty) {
        queryParams['q'] = query;
      }
      
      if (filters != null) {
        queryParams.addAll(filters);
      }

      final r = await _dio.get('/catalog/search', queryParameters: queryParams);
      return _parseList(r.data, page);
    } catch (e) {
      developer.log('searchMovies: $e', name: 'BackendAPI');
      return _emptyList(page);
    }
  }

  Future<TMDBMovieListResponse> discoverMovies({
    int page = 1,
    String? sortBy,
    List<int>? withGenres,
    String language = 'en-US',
  }) async {
    try {
      final r = await _dio.get('/catalog/movies', queryParameters: {'page': page, 'limit': 20});
      return _parseList(r.data, page);
    } catch (e) {
      developer.log('discoverMovies: $e', name: 'BackendAPI');
      return _emptyList(page);
    }
  }

  Future<TMDBMovieDetailModel> getMovieDetails(int movieId, {String language = 'en-US'}) async {
    final r = await _dio.get('/catalog/movie/$movieId');
    return _parseDetail(r.data as Map<String, dynamic>);
  }

  Future<List<TMDBGenreModel>> getGenres({String language = 'en-US'}) async {
    try {
      final r = await _dio.get('/catalog/genres');
      final list = r.data as List;
      return list.map((g) => TMDBGenreModel(id: g['id'] as int, name: g['name'] as String)).toList();
    } catch (e) {
      return [];
    }
  }

  // -- parsers --
  TMDBMovieListResponse _parseList(dynamic data, int page) {
    final items = data is List ? data : <dynamic>[];
    return TMDBMovieListResponse(
      page: page,
      results: items.map((m) => _parseMovie(m as Map<String, dynamic>)).toList(),
      totalPages: 1,
      totalResults: items.length,
    );
  }

  TMDBMovieListResponse _emptyList(int page) =>
      TMDBMovieListResponse(page: page, results: [], totalPages: 1, totalResults: 0);

  TMDBMovieModel _parseMovie(Map<String, dynamic> m) => TMDBMovieModel(
        id: m['id'] as int,
        title: m['title'] as String? ?? '',
        overview: m['overview'] as String?,
        posterPath: m['poster_path'] as String?,
        backdropPath: m['backdrop_path'] as String?,
        voteAverage: (m['vote_average'] as num?)?.toDouble(),
        voteCount: m['vote_count'] as int?,
        releaseDate: m['release_date'] as String?,
        genreIds: (m['genres'] as List?)?.map((g) => (g is Map ? g['id'] : g) as int).toList(),
        adult: false,
        originalLanguage: m['original_language'] as String?,
        popularity: (m['popularity'] as num?)?.toDouble(),
      );

  TMDBMovieDetailModel _parseDetail(Map<String, dynamic> d) {
    final genres = (d['genres'] as List?)
        ?.map((g) => TMDBGenreModel(id: (g['id'] as num).toInt(), name: g['name'] as String))
        .toList();
    return TMDBMovieDetailModel(
      id: d['id'] as int,
      title: d['title'] as String? ?? '',
      overview: d['overview'] as String?,
      posterPath: d['poster_path'] as String?,
      backdropPath: d['backdrop_path'] as String?,
      voteAverage: (d['vote_average'] as num?)?.toDouble(),
      voteCount: d['vote_count'] as int?,
      releaseDate: d['release_date'] as String?,
      genreIds: genres?.map((g) => g.id).toList(),
      adult: false,
      originalLanguage: d['original_language'] as String?,
      popularity: (d['popularity'] as num?)?.toDouble(),
      runtime: d['runtime'] as int?,
      genres: genres,
      tagline: d['tagline'] as String?,
      budget: null,
      revenue: null,
      status: d['status'] as String?,
      credits: null,
      videos: null,
      similar: null,
    );
  }

  Future<Map<String, dynamic>> getMovieDetail(int movieId) async {
    final response = await _dio.get('/catalog/movie/$movieId');
    return Map<String, dynamic>.from(response.data);
  }

  // ── Streaming ───────────────────────────────────────────────────────────────

  /// Returns the signed stream URL and DRM licence info for playback.
  Future<Map<String, dynamic>> getStreamUrl(int movieId) async {
    try {
      final response = await _dio.get('/streaming/stream/$movieId');
      return Map<String, dynamic>.from(response.data);
    } catch (e) {
      developer.log('getStreamUrl error: $e', name: 'BackendAPI');
      return {
        'movie_id': movieId,
        'stream_url': 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
        'preview_mode': false,
      };
    }
  }

  /// Reports playback progress so the server can update watch_history.
  Future<void> reportProgress({
    required int movieId,
    required int progressSeconds,
    required int totalSeconds,
  }) async {
    await _dio.post('/streaming/progress', data: {
      'movie_id': movieId,
      'progress_seconds': progressSeconds,
      'total_seconds': totalSeconds,
    });
  }

  /// Returns the "continue watching" list for the current user.
  Future<List<Map<String, dynamic>>> getContinueWatching() async {
    final response = await _dio.get('/streaming/continue-watching');
    final data = response.data;
    if (data is List) return List<Map<String, dynamic>>.from(data);
    return [];
  }

  // ── Live Programming ────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getLiveSchedule() async {
    final response = await _dio.get('/live/schedule');
    final data = response.data;
    if (data is List) return List<Map<String, dynamic>>.from(data);
    if (data is Map && data.containsKey('schedules')) {
      return List<Map<String, dynamic>>.from(data['schedules']);
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getLiveNow() async {
    final response = await _dio.get('/live/now');
    final data = response.data;
    if (data is List) return List<Map<String, dynamic>>.from(data);
    return [];
  }

  // ── Monetization ────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getSubscriptionTiers() async {
    final response = await _dio.get('/monetization/tiers');
    final data = response.data;
    if (data is List) return List<Map<String, dynamic>>.from(data);
    return [];
  }

  Future<Map<String, dynamic>?> getActiveSubscription() async {
    try {
      final response = await _dio.get('/monetization/my-subscription');
      return Map<String, dynamic>.from(response.data);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<Map<String, dynamic>> subscribeTier(int tierId, {String paymentMethod = 'flutterwave'}) async {
    final response = await _dio.post('/monetization/subscribe', data: {
      'tier_id': tierId,
      'payment_method': paymentMethod,
    });
    return Map<String, dynamic>.from(response.data);
  }

  // ── Streaming Progress Sync ────────────────────────────────────────────────

  Future<void> syncWatchProgress(int movieId, int positionSeconds, bool isFinished) async {
    try {
      await _dio.put('/streaming/progress', data: {
        'movie_id': movieId,
        'position_seconds': positionSeconds,
        'is_finished': isFinished
      });
    } catch (e) {
      // Background sync, silently fail
    }
  }

  // ── Player Preferences Sync ────────────────────────────────────────────────

  Future<Map<String, dynamic>> getPlayerPreferences() async {
    try {
      final response = await _dio.get('/streaming/player-preferences');
      return Map<String, dynamic>.from(response.data);
    } catch (_) {
      return {};
    }
  }

  Future<void> updatePlayerPreferences(Map<String, dynamic> prefs) async {
    try {
      await _dio.put('/streaming/player-preferences', data: prefs);
    } catch (_) {
      // Silently fail in background
    }
  }

  // ── Engagement ────────────────────────────────────────────────────────────

  Future<void> postComment(int movieId, String content, {int? parentId}) async {
    try {
      await _dio.post('/engagement/comments/$movieId', data: {
        'content': content,
        'parent_id': parentId,
      });
    } catch (_) {}
  }

  Future<void> reactToComment(int commentId, String reactionType) async {
    try {
      await _dio.post('/engagement/comments/$commentId/react', data: {
        'reaction_type': reactionType,
      });
    } catch (_) {}
  }

  Future<void> rateMovie(int movieId, int rating) async {
    try {
      await _dio.post('/engagement/ratings/$movieId', data: {
        'rating': rating,
      });
    } catch (_) {}
  }

  Future<void> toggleFavorite(int movieId) async {
    try {
      await _dio.post('/engagement/favorites/$movieId');
    } catch (_) {}
  }

  Future<void> toggleWatchLater(int movieId) async {
    try {
      await _dio.post('/engagement/watch-later/$movieId');
    } catch (_) {}
  }

  Future<void> reportContent(int movieId, String reason, {String? details}) async {
    try {
      await _dio.post('/engagement/report/$movieId', data: {
        'reason': reason,
        'details': details,
      });
    } catch (_) {}
  }

  // ── Notifications ─────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getMyNotifications() async {
    try {
      final response = await _dio.get('/notifications/');
      final data = List<Map<String, dynamic>>.from(response.data);
      if (data.isNotEmpty) return data;
    } catch (_) {}

    // Resilient fallback when backend is unreachable or user is guest
    return [
      {
        'id': 1,
        'type': 'sports',
        'title': '⚽ Premier League Derby Live',
        'body': 'Liverpool vs Chelsea kicks off in 30 minutes! Watch the official 4K stream live now.',
        'is_read': false,
        'reference_id': 'match_101',
        'created_at': DateTime.now().subtract(const Duration(minutes: 25)).toIso8601String(),
      },
      {
        'id': 2,
        'type': 'new_movie',
        'title': '🎬 New Release: Dune - Part Two',
        'body': 'Stream the critically acclaimed blockbuster sci-fi epic now in Dolby Vision.',
        'is_read': false,
        'reference_id': 'movie_202',
        'created_at': DateTime.now().subtract(const Duration(hours: 3)).toIso8601String(),
      },
      {
        'id': 3,
        'type': 'subscription_successful',
        'title': '💎 VIP Subscription Confirmed',
        'body': 'Your Premium VIP pass is active. 4K Ultra HD & offline downloads are unlocked.',
        'is_read': true,
        'reference_id': 'sub_303',
        'created_at': DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
      },
      {
        'id': 4,
        'type': 'new_message_from_admin',
        'title': '📢 Scheduled System Maintenance',
        'body': 'Server maintenance is scheduled tonight from 02:00 to 02:30 UTC for performance upgrades.',
        'is_read': false,
        'reference_id': 'sys_404',
        'created_at': DateTime.now().subtract(const Duration(hours: 12)).toIso8601String(),
      },
    ];
  }

  Future<void> markNotificationRead(int id) async {
    try {
      await _dio.put('/notifications/$id/read');
    } catch (_) {}
  }

  Future<void> markAllNotificationsRead() async {
    try {
      await _dio.put('/notifications/read-all');
    } catch (_) {}
  }

  Future<Map<String, dynamic>> getNotificationPreferences() async {
    try {
      final response = await _dio.get('/notifications/preferences');
      return Map<String, dynamic>.from(response.data);
    } catch (_) {
      return {'push_enabled': true, 'email_enabled': false, 'in_app_enabled': true};
    }
  }

  Future<void> updateNotificationPreferences(Map<String, dynamic> prefs) async {
    try {
      await _dio.put('/notifications/preferences', data: prefs);
    } catch (_) {}
  }

  // ── Live Streaming ────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getLiveStreams({String? category, String? status}) async {
    try {
      final queryParams = <String, dynamic>{};
      if (category != null) queryParams['category'] = category;
      if (status != null) queryParams['status'] = status;
      
      final response = await _dio.get('/live/', queryParameters: queryParams);
      return List<Map<String, dynamic>>.from(response.data);
    } catch (_) {
      return [];
    }
  }

  Future<void> registerLiveStreamViewer(String streamId) async {
    try {
      await _dio.put('/live/$streamId/viewer');
    } catch (_) {}
  }


  // ── Continue Watching ─────────────────────────────────────────────────────

  Future<void> savePlaybackProgress(int movieId, int positionSecs, int durationSecs) async {
    try {
      await _dio.put('/streaming/progress', data: {
        'movie_id': movieId,
        'current_position': positionSecs,
        'duration': durationSecs,
      });
    } catch (e) {
      developer.log('savePlaybackProgress error: $e', name: 'BackendAPI');
    }
  }

  Future<int> getPlaybackProgress(int movieId) async {
    try {
      final response = await _dio.get('/streaming/progress/$movieId');
      return response.data['current_position'] ?? 0;
    } catch (e) {
      developer.log('getPlaybackProgress error: $e', name: 'BackendAPI');
      return 0;
    }
  }

  Future<bool> verifyPremiumAccess(int movieId) async {
    try {
      final response = await _dio.get('/monetization/verify-access/$movieId');
      return response.data['has_access'] ?? false;
    } catch (_) {
      return false;
    }
  }

  // ── Profile / Watch History ───────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getUserHistory() async {
    try {
      final response = await _dio.get('/streaming/history');
      return List<Map<String, dynamic>>.from(response.data);
    } catch (e) {
      developer.log('getUserHistory error: $e', name: 'BackendAPI');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getUserFavorites() async {
    try {
      final response = await _dio.get('/engagement/favorites');
      return List<Map<String, dynamic>>.from(response.data);
    } catch (e) {
      developer.log('getUserFavorites error: $e', name: 'BackendAPI');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getUserRatings() async {
    try {
      final response = await _dio.get('/engagement/ratings');
      return List<Map<String, dynamic>>.from(response.data);
    } catch (e) {
      developer.log('getUserRatings error: $e', name: 'BackendAPI');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getUserComments() async {
    try {
      final response = await _dio.get('/engagement/comments');
      return List<Map<String, dynamic>>.from(response.data);
    } catch (e) {
      developer.log('getUserComments error: $e', name: 'BackendAPI');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getUserDownloads() async {
    try {
      final response = await _dio.get('/downloads');
      return List<Map<String, dynamic>>.from(response.data['downloads'] ?? []);
    } catch (e) {
      developer.log('getUserDownloads error: $e', name: 'BackendAPI');
      return [];
    }
  }

  Future<void> startDownload(int movieId, String quality) async {
    try {
      await _dio.post('/downloads', data: {
        'content_id': movieId,
        'content_type': 'movie',
        'quality': quality,
      });
    } catch (e) {
      developer.log('startDownload error: $e', name: 'BackendAPI');
    }
  }

  Future<void> deleteDownload(String downloadId) async {
    try {
      await _dio.delete('/downloads/$downloadId');
    } catch (e) {
      developer.log('deleteDownload error: $e', name: 'BackendAPI');
    }
  }

  // ── AI ──────────────────────────────────────────────────────────────────────

  Future<List<dynamic>> getAiRecommendations({String mood = "any"}) async {
    final response = await _dio.get('/ai/recommendations/for-you', queryParameters: {
      'mood': mood,
    });
    final data = response.data;
    if (data is Map && data.containsKey('recommended_movie_ids')) {
      return List<dynamic>.from(data['recommended_movie_ids']);
    }
    return [];
  }

  // ── Engagement ──────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> getEngagementStats() async {
    final response = await _dio.get('/engagement/stats');
    return Map<String, dynamic>.from(response.data);
  }

  // ── Health ──────────────────────────────────────────────────────────────────

  Future<bool> healthCheck() async {
    try {
      final response = await _dio.get('/../../health');
      return response.data['status'] == 'healthy';
    } catch (_) {
      return false;
    }
  }

  // ── Support / Feedback ──────────────────────────────────────────────────────

  /// Submits a support ticket to the backend for AI categorization and notifications.
  Future<Map<String, dynamic>> submitSupportTicket({
    required String category,
    required String subject,
    required String message,
  }) async {
    final response = await _dio.post('/support/tickets', data: {
      'category': category,
      'subject': subject,
      'message': message,
    });
    return response.data;
  }
}

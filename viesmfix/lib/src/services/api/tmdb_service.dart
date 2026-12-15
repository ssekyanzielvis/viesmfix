import 'package:dio/dio.dart';
import '../../core/constants/environment.dart';
import '../../data/models/remote/tmdb_movie_model.dart';

class TMDBService {
  static const String _baseUrl = Environment.tmdbBaseUrl;
  static const String _imageBaseUrl = Environment.tmdbImageBaseUrl;

  static final Map<String, TMDBMovieListResponse> _discoverCache = {};

  late final Dio _dio;
  late final bool _useV4Token;

  TMDBService() {
    final rawKey = Environment.tmdbApiKey.trim();
    // Heuristic: v4 token is a JWT (starts with 'eyJ' and contains '.')
    _useV4Token =
        rawKey.isNotEmpty && (rawKey.startsWith('eyJ') || rawKey.contains('.'));

    // CORRECTION: Create the Dio instance with BaseOptions
    _dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        headers: const {'Content-Type': 'application/json;charset=utf-8'},
      ),
    );

    // Attach auth automatically for all requests (without heavy per-request console logging)
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final key = Environment.tmdbApiKey.trim();
          if (key.isNotEmpty) {
            if (_useV4Token) {
              options.headers['Authorization'] = 'Bearer $key';
            } else {
              final qp = Map<String, dynamic>.from(options.queryParameters);
              qp.putIfAbsent('api_key', () => key);
              options.queryParameters = qp;
            }
          }
          handler.next(options);
        },
      ),
    );
  }

  // Get image URL helper
  String getImageUrl(String? path, {String size = 'w500'}) {
    if (path == null || path.isEmpty) {
      return '';
    }
    return '$_imageBaseUrl/$size$path';
  }

  // Get trending movies
  Future<TMDBMovieListResponse> getTrendingMovies({
    String timeWindow = 'week',
    int page = 1,
    String language = 'en-US',
  }) async {
    try {
      final response = await _dio.get(
        '/trending/movie/$timeWindow',
        queryParameters: {'page': page, 'language': language},
      );
      return TMDBMovieListResponse.fromJson(response.data);
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      final statusMessage = e.response?.statusMessage;
      final errorData = e.response?.data;
      throw Exception(
        'Failed to fetch trending movies: DioException: statusCode=$statusCode, statusMessage=$statusMessage, errorData=$errorData, error=$e',
      );
    } catch (e) {
      throw Exception('Failed to fetch trending movies: $e');
    }
  }

  // Get popular movies
  Future<TMDBMovieListResponse> getPopularMovies({
    int page = 1,
    String language = 'en-US',
  }) async {
    try {
      final response = await _dio.get(
        '/movie/popular',
        queryParameters: {'page': page, 'language': language},
      );
      return TMDBMovieListResponse.fromJson(response.data);
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      final statusMessage = e.response?.statusMessage;
      final errorData = e.response?.data;
      throw Exception(
        'Failed to fetch popular movies: DioException: statusCode=$statusCode, statusMessage=$statusMessage, errorData=$errorData, error=$e',
      );
    } catch (e) {
      throw Exception('Failed to fetch popular movies: $e');
    }
  }

  // Get upcoming movies
  Future<TMDBMovieListResponse> getUpcomingMovies({
    int page = 1,
    String language = 'en-US',
  }) async {
    try {
      final response = await _dio.get(
        '/movie/upcoming',
        queryParameters: {'page': page, 'language': language},
      );
      return TMDBMovieListResponse.fromJson(response.data);
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      final statusMessage = e.response?.statusMessage;
      final errorData = e.response?.data;
      throw Exception(
        'Failed to fetch upcoming movies: DioException: statusCode=$statusCode, statusMessage=$statusMessage, errorData=$errorData, error=$e',
      );
    } catch (e) {
      throw Exception('Failed to fetch upcoming movies: $e');
    }
  }

  // Get now playing movies
  Future<TMDBMovieListResponse> getNowPlayingMovies({
    int page = 1,
    String language = 'en-US',
  }) async {
    try {
      final response = await _dio.get(
        '/movie/now_playing',
        queryParameters: {'page': page, 'language': language},
      );
      return TMDBMovieListResponse.fromJson(response.data);
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      final statusMessage = e.response?.statusMessage;
      final errorData = e.response?.data;
      throw Exception(
        'Failed to fetch now playing movies: DioException: statusCode=$statusCode, statusMessage=$statusMessage, errorData=$errorData, error=$e',
      );
    } catch (e) {
      throw Exception('Failed to fetch now playing movies: $e');
    }
  }

  // Get movie or TV series details (automatically falls back to /tv/$movieId if needed)
  Future<TMDBMovieDetailModel> getMovieDetails(
    int movieId, {
    String language = 'en-US',
  }) async {
    try {
      final response = await _dio.get(
        '/movie/$movieId',
        queryParameters: {
          'language': language,
          'append_to_response': 'credits,videos,similar',
        },
      );
      return TMDBMovieDetailModel.fromJson(response.data);
    } on DioException catch (e) {
      // Try /tv/$movieId in case the selected item is a TV Series
      try {
        final tvResponse = await _dio.get(
          '/tv/$movieId',
          queryParameters: {
            'language': language,
            'append_to_response': 'credits,videos,similar',
          },
        );
        final data = Map<String, dynamic>.from(tvResponse.data as Map);
        data['media_type'] = 'tv';
        return TMDBMovieDetailModel.fromJson(data);
      } catch (_) {}

      final statusCode = e.response?.statusCode;
      final statusMessage = e.response?.statusMessage;
      final errorData = e.response?.data;
      throw Exception(
        'Failed to fetch movie details: DioException: statusCode=$statusCode, statusMessage=$statusMessage, errorData=$errorData, error=$e',
      );
    } catch (e) {
      throw Exception('Failed to fetch movie details: $e');
    }
  }

  // Get movie recommendations (/movie/{id}/recommendations)
  Future<TMDBMovieListResponse> getMovieRecommendations(
    int movieId, {
    int page = 1,
    String language = 'en-US',
  }) async {
    try {
      final response = await _dio.get(
        '/movie/$movieId/recommendations',
        queryParameters: {'page': page, 'language': language},
      );
      return TMDBMovieListResponse.fromJson(response.data);
    } catch (_) {
      return TMDBMovieListResponse(page: 1, results: [], totalPages: 1, totalResults: 0);
    }
  }

  // Resolve actor or director name to TMDB person ID
  Future<int?> searchPersonId(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return null;
    try {
      final resp = await _dio.get(
        '/search/person',
        queryParameters: {'query': clean, 'page': 1},
      );
      final results = resp.data is Map ? (resp.data['results'] as List? ?? []) : [];
      if (results.isNotEmpty && results.first is Map) {
        return (results.first['id'] as num?)?.toInt();
      }
    } catch (_) {}
    return null;
  }

  // Multi-filter Explore discovery directly against TMDB (fallback when backend unreachable)
  Future<TMDBMovieListResponse> exploreWithFilters({
    List<int> genreIds = const [],
    int? yearFrom,
    int? yearTo,
    String? countryCode,
    String? languageCode,
    double? minRating,
    String sortBy = 'popularity.desc',
    int? minDuration,
    int? maxDuration,
    String contentType = 'all',
    String? actor,
    String? director,
    String? query,
    int page = 1,
  }) async {
    final ct = contentType.toLowerCase();
    final isTv = ct == 'tv' || ct == 'tv_series';
    final effectiveGenres = <int>[...genreIds];
    if (ct == 'documentary' && !effectiveGenres.contains(99)) effectiveGenres.add(99);
    if (ct == 'animation' && !effectiveGenres.contains(16)) effectiveGenres.add(16);

    final personIds = await Future.wait([
      actor != null && actor.trim().isNotEmpty ? searchPersonId(actor) : Future.value(null),
      director != null && director.trim().isNotEmpty ? searchPersonId(director) : Future.value(null),
    ]);
    final actorId = personIds[0];
    final directorId = personIds[1];

    final params = <String, dynamic>{
      'page': page,
      'include_adult': false,
      'sort_by': sortBy == 'release_date.desc'
          ? (isTv ? 'first_air_date.desc' : 'primary_release_date.desc')
          : sortBy,
    };
    if (sortBy == 'vote_average.desc') params['vote_count.gte'] = 50;
    if (effectiveGenres.isNotEmpty) params['with_genres'] = effectiveGenres.join(',');
    if (yearFrom != null) {
      params[isTv ? 'first_air_date.gte' : 'primary_release_date.gte'] = '$yearFrom-01-01';
    }
    if (yearTo != null) {
      params[isTv ? 'first_air_date.lte' : 'primary_release_date.lte'] = '$yearTo-12-31';
    }
    if (countryCode != null && countryCode.isNotEmpty && countryCode != 'ALL') {
      params['with_origin_country'] = countryCode.toUpperCase();
    }
    if (languageCode != null && languageCode.isNotEmpty && languageCode != 'ALL') {
      params['with_original_language'] = languageCode.toLowerCase();
    }
    if (minRating != null && minRating > 0) {
      params['vote_average.gte'] = minRating;
      params.putIfAbsent('vote_count.gte', () => 20);
    }
    if (minDuration != null && minDuration > 0) params['with_runtime.gte'] = minDuration;
    if (maxDuration != null && maxDuration > 0) params['with_runtime.lte'] = maxDuration;
    if (!isTv && actorId != null) params['with_cast'] = actorId.toString();
    if (!isTv && directorId != null) params['with_crew'] = directorId.toString();

    try {
      final resp = await _dio.get(
        isTv ? '/discover/tv' : '/discover/movie',
        queryParameters: params,
      );
      final parsed = TMDBMovieListResponse.fromJson(resp.data);
      final enriched = parsed.results
          .map((m) => _enrichModel(m, mediaType: isTv ? 'tv' : 'movie', countryCode: countryCode))
          .where((m) =>
              query == null ||
              query.trim().isEmpty ||
              m.title.toLowerCase().contains(query.trim().toLowerCase()))
          .toList();
      return TMDBMovieListResponse(
        page: parsed.page,
        results: enriched,
        totalPages: parsed.totalPages,
        totalResults: enriched.length,
      );
    } catch (_) {
      return TMDBMovieListResponse(page: page, results: [], totalPages: 1, totalResults: 0);
    }
  }

  // Search movies
  Future<TMDBMovieListResponse> searchMovies({
    required String query,
    int page = 1,
    bool includeAdult = false,
    String language = 'en-US',
  }) async {
    try {
      final response = await _dio.get(
        '/search/movie',
        queryParameters: {
          'query': query,
          'page': page,
          'include_adult': includeAdult,
          'language': language,
        },
      );

      return TMDBMovieListResponse.fromJson(response.data);
    } catch (e) {
      throw Exception('Failed to search movies: $e');
    }
  }

  // Discover movies with filters
  Future<TMDBMovieListResponse> discoverMovies({
    int page = 1,
    String? sortBy,
    List<int>? withGenres,
    String language = 'en-US',
  }) async {
    try {
      final params = <String, dynamic>{'page': page, 'language': language};

      if (sortBy != null) params['sort_by'] = sortBy;
      if (withGenres != null && withGenres.isNotEmpty) {
        params['with_genres'] = withGenres.join(',');
      }

      final response = await _dio.get(
        '/discover/movie',
        queryParameters: params,
      );

      return TMDBMovieListResponse.fromJson(response.data);
    } catch (e) {
      throw Exception('Failed to discover movies: $e');
    }
  }

  /// Comprehensive catalog discovery across Movies & TV Series, Genres, Themes,
  /// Regional Cinema (Hollywood, Bollywood, Nollywood, Afro, Local/Uganda),
  /// Age Ratings (Family/G, PG, 16+, 18+), and Country Sorting/Filtering.
  Future<TMDBMovieListResponse> discoverCatalogContent({
    int page = 1,
    String mediaType = 'all', // 'all', 'movie', 'tv'
    String categoryId = 'trending',
    String countryCode = 'ALL',
    String ageRating = 'all', // 'all', 'family', 'pg', '16+', '18+'
    String sortBy = 'popularity.desc',
    String? searchQuery,
    String language = 'en-US',
  }) async {
    final cacheKey =
        '$page|$mediaType|$categoryId|$countryCode|$ageRating|$sortBy|${searchQuery ?? ''}|$language';
    final cached = _discoverCache[cacheKey];
    if (cached != null && cached.results.isNotEmpty) {
      return cached;
    }

    final bool isAdultMode = ageRating == '18+';
    final effectiveMediaType = categoryId == 'series' ? 'tv' : mediaType;

    // 1. If the user entered an explicit search query, search across movie/tv
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final q = searchQuery.trim();
      final results = <TMDBMovieModel>[];
      final endpoint = effectiveMediaType == 'tv' ? '/search/tv' : '/search/movie';
      final targetType = effectiveMediaType == 'tv' ? 'tv' : 'movie';
      try {
        final r = await _dio.get(
          endpoint,
          queryParameters: {
            'query': q,
            'page': page,
            'include_adult': isAdultMode,
            'language': language,
          },
        );
        final list = TMDBMovieListResponse.fromJson(r.data).results;
        results.addAll(
          list.map(
            (m) => _enrichModel(
              m,
              mediaType: targetType,
              ageRating: ageRating,
              countryCode: countryCode,
            ),
          ),
        );
      } catch (_) {}

      final resp = TMDBMovieListResponse(
        page: page,
        results: _applyPostFiltersAndSort(
          results,
          ageRating: ageRating,
          countryCode: countryCode,
          sortBy: sortBy,
        ),
        totalPages: 10,
        totalResults: results.length,
      );
      if (resp.results.isNotEmpty) _discoverCache[cacheKey] = resp;
      return resp;
    }

    // 2. Build TMDB discover / search parameters for the selected category
    final spec = _buildCategorySpec(categoryId);
    final String? effectiveCountry = countryCode != 'ALL'
        ? countryCode
        : spec.originCountry;

    // Determine single target type per request to avoid doubling HTTP + JSON work
    final String targetType = effectiveMediaType == 'tv' ? 'tv' : 'movie';
    final bool isTv = targetType == 'tv';

    List<TMDBMovieModel> items = [];

    // Fast path for unfiltered trending/popular
    if (countryCode == 'ALL' && ageRating == 'all' && sortBy == 'popularity.desc') {
      if (categoryId == 'trending') {
        try {
          final endpoint = effectiveMediaType == 'all'
              ? '/trending/all/week'
              : (isTv ? '/trending/tv/week' : '/trending/movie/week');
          final r = await _dio.get(
            endpoint,
            queryParameters: {'page': page, 'language': language},
          );
          items = TMDBMovieListResponse.fromJson(r.data).results;
        } catch (_) {}
      } else if (categoryId == 'popular' || categoryId == 'series') {
        try {
          final r = await _dio.get(
            isTv ? '/tv/popular' : '/movie/popular',
            queryParameters: {'page': page, 'language': language},
          );
          items = TMDBMovieListResponse.fromJson(r.data).results;
        } catch (_) {}
      } else if (categoryId == 'most_watched') {
        try {
          final r = await _dio.get(
            isTv ? '/discover/tv' : '/discover/movie',
            queryParameters: {
              'page': page,
              'language': language,
              'sort_by': 'vote_count.desc',
              'vote_average.gte': 6.5,
            },
          );
          items = TMDBMovieListResponse.fromJson(r.data).results;
        } catch (_) {}
      } else if (categoryId == 'recently_added') {
        try {
          final r = await _dio.get(
            isTv ? '/tv/on_the_air' : '/movie/now_playing',
            queryParameters: {'page': page, 'language': language},
          );
          items = TMDBMovieListResponse.fromJson(r.data).results;
        } catch (_) {}
      } else if (categoryId == 'upcoming') {
        try {
          final r = await _dio.get(
            isTv ? '/tv/on_the_air' : '/movie/upcoming',
            queryParameters: {'page': page, 'language': language},
          );
          items = TMDBMovieListResponse.fromJson(r.data).results;
        } catch (_) {}
      }
    }

    final genres = isTv ? spec.tvGenres : spec.movieGenres;
    final bool hasDiscoverFilters =
        (genres != null && genres.isNotEmpty) ||
        (spec.withKeywords != null && spec.withKeywords!.isNotEmpty) ||
        (effectiveCountry != null && effectiveCountry.isNotEmpty) ||
        (spec.originalLanguage != null && countryCode == 'ALL') ||
        ageRating != 'all' ||
        categoryId == 'trending' ||
        categoryId == 'popular' ||
        categoryId == 'series';

    // Only call /discover if not already populated and we have discover filters
    if (items.isEmpty && hasDiscoverFilters) {
      final params = <String, dynamic>{
        'page': page,
        'language': language,
        'include_adult': isAdultMode,
        'sort_by': _mapTmdbSort(sortBy, isTv: isTv),
      };

      if (genres != null && genres.isNotEmpty) {
        params['with_genres'] = genres.join(',');
      }
      if (spec.withKeywords != null && spec.withKeywords!.isNotEmpty) {
        params['with_keywords'] = spec.withKeywords;
      }
      if (effectiveCountry != null && effectiveCountry.isNotEmpty) {
        params['with_origin_country'] = effectiveCountry;
      }
      if (spec.originalLanguage != null && countryCode == 'ALL') {
        params['with_original_language'] = spec.originalLanguage;
      }

      if (!isTv && ageRating != 'all') {
        params['certification_country'] = 'US';
        switch (ageRating) {
          case 'family':
            params['certification.lte'] = 'G';
            params['without_genres'] = '27,53,80,10752';
            break;
          case 'pg':
            params['certification.lte'] = 'PG-13';
            params['without_genres'] = '27';
            break;
          case '16+':
            params['certification.gte'] = 'PG-13';
            break;
          case '18+':
            params['certification.gte'] = 'R';
            break;
        }
      } else if (isTv && ageRating != 'all') {
        if (ageRating == 'family') {
          params['without_genres'] = '80,9648,10768';
        } else if (ageRating == '18+') {
          params['include_adult'] = true;
        }
      }

      try {
        final r = await _dio.get(
          isTv ? '/discover/tv' : '/discover/movie',
          queryParameters: params,
        );
        items = TMDBMovieListResponse.fromJson(r.data).results;
      } catch (_) {}
    }

    // Fallback search query (split multi-keyword queries into individual terms so TMDB returns rich matches)
    if (items.length < 4 && spec.fallbackQuery != null) {
      final rawQuery = spec.fallbackQuery!.trim();
      final terms = rawQuery.contains('|')
          ? rawQuery
              .split('|')
              .map((t) => t.trim())
              .where((t) => t.isNotEmpty)
              .toList()
          : rawQuery
              .split(RegExp(r'\s+'))
              .map((t) => t.trim())
              .where((t) => t.length >= 3)
              .take(3)
              .toList();

      final existingIds = items.map((e) => e.id).toSet();
      for (final term in terms) {
        if (items.length >= 12) break;
        try {
          final sr = await _dio.get(
            isTv ? '/search/tv' : '/search/movie',
            queryParameters: {
              'query': term,
              'page': page,
              'include_adult': isAdultMode,
              'language': language,
            },
          );
          final searched = TMDBMovieListResponse.fromJson(sr.data).results;
          for (final s in searched) {
            if (!existingIds.contains(s.id)) {
              existingIds.add(s.id);
              items.add(s);
            }
          }
        } catch (_) {}
      }
    }

    // Broad genre fallback if thematic keywords/country filter returned nothing
    if (items.isEmpty && countryCode == 'ALL') {
      try {
        final fallbackGenres = (genres != null && genres.isNotEmpty)
            ? genres.join(',')
            : '36,18';
        final dr = await _dio.get(
          isTv ? '/discover/tv' : '/discover/movie',
          queryParameters: {
            'page': page,
            'language': language,
            'include_adult': isAdultMode,
            'with_genres': fallbackGenres,
            'sort_by': 'popularity.desc',
          },
        );
        items = TMDBMovieListResponse.fromJson(dr.data).results;
      } catch (_) {}
    }

    // Country search fallback if strict origin country returned empty
    if (items.isEmpty && countryCode != 'ALL') {
      final countryName = _countryCodeToSearchTerm(countryCode);
      try {
        final sr = await _dio.get(
          isTv ? '/search/tv' : '/search/movie',
          queryParameters: {
            'query': countryName,
            'page': page,
            'include_adult': isAdultMode,
            'language': language,
          },
        );
        items = TMDBMovieListResponse.fromJson(sr.data).results;
      } catch (_) {}
    }

    final enriched = items
        .take(15)
        .map(
          (m) => _enrichModel(
            m,
            mediaType: m.mediaType ?? targetType,
            ageRating: ageRating != 'all'
                ? _normalizeAgeBadge(ageRating)
                : spec.defaultAgeBadge,
            countryCode: countryCode != 'ALL'
                ? countryCode
                : spec.defaultCountryBadge,
          ),
        )
        .toList();

    final sorted = _applyPostFiltersAndSort(
      enriched,
      ageRating: ageRating,
      countryCode: countryCode,
      sortBy: sortBy,
    );

    final response = TMDBMovieListResponse(
      page: page,
      results: sorted,
      totalPages: 10,
      totalResults: sorted.length,
    );
    if (sorted.isNotEmpty) {
      _discoverCache[cacheKey] = response;
    }
    return response;
  }

  TMDBMovieModel _enrichModel(
    TMDBMovieModel m, {
    required String mediaType,
    String? ageRating,
    String? countryCode,
  }) {
    String? badge = m.ageRating;
    if (badge == null || badge.isEmpty) {
      if (ageRating != null && ageRating != 'all') {
        badge = _normalizeAgeBadge(ageRating);
      } else if (m.adult == true) {
        badge = '18+';
      }
    }
    String? country = m.originCountry;
    if ((country == null || country.isEmpty) &&
        countryCode != null &&
        countryCode != 'ALL' &&
        !countryCode.contains('|')) {
      country = countryCode;
    }
    return TMDBMovieModel(
      id: m.id,
      title: m.title,
      overview: m.overview,
      posterPath: m.posterPath,
      backdropPath: m.backdropPath,
      voteAverage: m.voteAverage,
      voteCount: m.voteCount,
      releaseDate: m.releaseDate,
      genreIds: m.genreIds,
      adult: m.adult ?? (badge == '18+'),
      originalLanguage: m.originalLanguage,
      popularity: m.popularity,
      mediaType: m.mediaType ?? mediaType,
      ageRating: badge,
      originCountry: country,
    );
  }

  String _normalizeAgeBadge(String ageRating) {
    switch (ageRating) {
      case 'family':
        return 'G';
      case 'pg':
        return 'PG-13';
      case '16+':
        return '16+';
      case '18+':
        return '18+';
      default:
        return 'PG';
    }
  }

  String _mapTmdbSort(String sortBy, {required bool isTv}) {
    switch (sortBy) {
      case 'vote_average.desc':
        return 'vote_average.desc';
      case 'primary_release_date.desc':
        return isTv ? 'first_air_date.desc' : 'primary_release_date.desc';
      case 'title_asc':
        return isTv ? 'name.asc' : 'original_title.asc';
      case 'country_asc':
      case 'popularity.desc':
      default:
        return 'popularity.desc';
    }
  }

  List<TMDBMovieModel> _applyPostFiltersAndSort(
    List<TMDBMovieModel> items, {
    required String ageRating,
    required String countryCode,
    required String sortBy,
  }) {
    final list = List<TMDBMovieModel>.from(items);
    if (sortBy == 'vote_average.desc') {
      list.sort((a, b) => (b.voteAverage ?? 0).compareTo(a.voteAverage ?? 0));
    } else if (sortBy == 'primary_release_date.desc') {
      list.sort((a, b) => (b.releaseDate ?? '').compareTo(a.releaseDate ?? ''));
    } else if (sortBy == 'title_asc') {
      list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    } else if (sortBy == 'country_asc') {
      list.sort((a, b) {
        final ca = (a.originCountry ?? a.originalLanguage ?? 'US').toUpperCase();
        final cb = (b.originCountry ?? b.originalLanguage ?? 'US').toUpperCase();
        final cmp = ca.compareTo(cb);
        if (cmp != 0) return cmp;
        return (b.popularity ?? 0).compareTo(a.popularity ?? 0);
      });
    }
    return list;
  }

  String _countryCodeToSearchTerm(String code) {
    switch (code.toUpperCase()) {
      case 'UG':
        return 'Uganda';
      case 'NG':
        return 'Nigeria Nollywood';
      case 'ZA':
        return 'South Africa';
      case 'KE':
        return 'Kenya Nairobi';
      case 'GH':
        return 'Ghana';
      case 'IN':
        return 'India Bollywood';
      case 'CN':
        return 'China Hong Kong Martial Arts';
      case 'KR':
        return 'Korea';
      case 'JP':
        return 'Japan';
      case 'EG':
        return 'Egypt';
      default:
        return code;
    }
  }

  _CategorySpec _buildCategorySpec(String categoryId) {
    switch (categoryId) {
      case 'series':
        return const _CategorySpec(mediaType: 'tv');
      case 'hollywood':
        return const _CategorySpec(originCountry: 'US', defaultCountryBadge: 'US');
      case 'bollywood':
        return const _CategorySpec(
          originCountry: 'IN',
          originalLanguage: 'hi',
          fallbackQuery: 'Bollywood',
          defaultCountryBadge: 'IN',
        );
      case 'nollywood':
        return const _CategorySpec(
          originCountry: 'NG',
          fallbackQuery: 'Nollywood Nigeria',
          defaultCountryBadge: 'NG',
        );
      case 'afro':
        return const _CategorySpec(
          originCountry: 'NG|ZA|GH|KE|SN|EG',
          fallbackQuery: 'Africa African',
          defaultCountryBadge: 'ZA',
        );
      case 'local':
        return const _CategorySpec(
          originCountry: 'UG|KE|TZ|RW',
          fallbackQuery: 'Uganda Kampala East Africa',
          defaultCountryBadge: 'UG',
        );
      case 'action_paced':
        return const _CategorySpec(
          movieGenres: [28],
          tvGenres: [10759],
        );
      case 'kung_fu':
        return const _CategorySpec(
          movieGenres: [28],
          tvGenres: [10759],
          withKeywords: '779|9748',
          fallbackQuery: 'Kung Fu Martial Arts Shaolin',
          defaultCountryBadge: 'CN',
        );
      case 'sci_fi':
        return const _CategorySpec(
          movieGenres: [878],
          tvGenres: [10765],
        );
      case 'high_school':
        return const _CategorySpec(
          withKeywords: '6270|10683',
          fallbackQuery: 'High School Teen',
          defaultAgeBadge: 'PG-13',
        );
      case 'drama':
        return const _CategorySpec(
          movieGenres: [18],
          tvGenres: [18],
        );
      case 'thriller':
        return const _CategorySpec(
          movieGenres: [53],
          tvGenres: [9648],
          defaultAgeBadge: '16+',
        );
      case 'suspense':
        return const _CategorySpec(
          movieGenres: [9648, 53],
          tvGenres: [9648],
          fallbackQuery: 'Suspense Mystery',
          defaultAgeBadge: '16+',
        );
      case 'horror':
        return const _CategorySpec(
          movieGenres: [27],
          tvGenres: [9648],
          fallbackQuery: 'Horror',
          defaultAgeBadge: '18+',
        );
      case 'witches':
        return const _CategorySpec(
          movieGenres: [14, 27],
          tvGenres: [10765],
          withKeywords: '616',
          fallbackQuery: 'Witch Witches Coven Magic',
          defaultAgeBadge: 'PG-13',
        );
      case 'halloween':
        return const _CategorySpec(
          movieGenres: [27],
          withKeywords: '3335',
          fallbackQuery: 'Halloween',
          defaultAgeBadge: '16+',
        );
      case 'romance':
        return const _CategorySpec(
          movieGenres: [10749],
          tvGenres: [18],
          fallbackQuery: 'Romance',
        );
      case 'love_story':
        return const _CategorySpec(
          movieGenres: [10749, 18],
          tvGenres: [18],
          fallbackQuery: 'Love Story Romantic',
        );
      case 'fantasy':
        return const _CategorySpec(
          movieGenres: [14],
          tvGenres: [10765],
        );
      case 'myths':
        return const _CategorySpec(
          movieGenres: [14, 12],
          tvGenres: [10765],
          withKeywords: '2035|10349',
          fallbackQuery: 'Mythology Gods Legend Myth',
        );
      case 'crime':
        return const _CategorySpec(
          movieGenres: [80],
          tvGenres: [80],
          defaultAgeBadge: '16+',
        );
      case 'adventure':
        return const _CategorySpec(
          movieGenres: [12],
          tvGenres: [10759],
        );
      case 'business':
        return const _CategorySpec(
          movieGenres: [18],
          withKeywords: '10594|4379',
          fallbackQuery: 'Business Billionaire Corporate Startup Founder',
        );
      case 'economic':
        return const _CategorySpec(
          movieGenres: [18, 99],
          fallbackQuery: 'Wall Street Economy Finance Money Crisis',
        );
      case 'political':
        return const _CategorySpec(
          movieGenres: [18, 36],
          tvGenres: [10768],
          withKeywords: '6078|818',
          fallbackQuery: 'Political President Election Government',
        );
      case 'history':
        return const _CategorySpec(
          movieGenres: [36],
          tvGenres: [18, 99],
          fallbackQuery: 'History Historical',
        );
      case 'biblical':
        return const _CategorySpec(
          movieGenres: [36, 18],
          tvGenres: [18, 99],
          withKeywords: '6150|186716|9714',
          fallbackQuery: 'Moses|Jesus|Bible|Exodus',
          defaultAgeBadge: 'PG',
        );
      case 'quranic':
        return const _CategorySpec(
          movieGenres: [36, 18],
          tvGenres: [18, 99],
          originCountry: 'EG|TR|MA|IR|JO',
          fallbackQuery: 'Muhammad|Islam|Quran|Omar',
          defaultAgeBadge: 'PG',
        );
      case 'animation':
        return const _CategorySpec(
          movieGenres: [16],
          tvGenres: [16],
          defaultAgeBadge: 'PG',
        );
      case 'education':
        return const _CategorySpec(
          movieGenres: [99],
          tvGenres: [99],
          fallbackQuery: 'Education Science Nature Cosmos Planet Learning',
          defaultAgeBadge: 'G',
        );
      case 'games':
        return const _CategorySpec(
          movieGenres: [28, 878, 12],
          withKeywords: '282|10614',
          fallbackQuery: 'Video Game Gaming Arcade Mortal Kombat Sonic Mario',
          defaultAgeBadge: 'PG-13',
        );
      case 'family':
        return const _CategorySpec(
          movieGenres: [10751],
          tvGenres: [10751],
          defaultAgeBadge: 'G',
        );
      case 'musical':
        return const _CategorySpec(
          movieGenres: [10402],
          fallbackQuery: 'Musical Concert Music Dance',
          defaultAgeBadge: 'PG',
        );
      case 'war':
        return const _CategorySpec(
          movieGenres: [10752],
          tvGenres: [10768],
          defaultAgeBadge: '16+',
        );
      case 'most_watched':
      case 'recently_added':
      case 'upcoming':
        return const _CategorySpec();
      case 'catastrophe':
        return const _CategorySpec(
          movieGenres: [28, 53],
          withKeywords: '10617|4565',
          fallbackQuery: 'Disaster Earthquake Tsunami Volcano Survival Apocalyptic',
          defaultAgeBadge: 'PG-13',
        );
      case 'documentary':
        return const _CategorySpec(
          movieGenres: [99],
          tvGenres: [99],
          defaultAgeBadge: 'PG',
        );
      case 'lgbtq':
        return const _CategorySpec(
          withKeywords: '158718|10183',
          fallbackQuery: 'LGBTQ Queer Pride',
          defaultAgeBadge: '16+',
        );
      default:
        return const _CategorySpec();
    }
  }

  // Get genre list
  Future<List<TMDBGenreModel>> getGenres({String language = 'en-US'}) async {
    try {
      final response = await _dio.get(
        '/genre/movie/list',
        queryParameters: {'language': language},
      );

      final genres = (response.data['genres'] as List)
          .map((json) => TMDBGenreModel.fromJson(json))
          .toList();
      return genres;
    } catch (e) {
      throw Exception('Failed to fetch genres: $e');
    }
  }

  // Get watch providers (availability by region)
  Future<Map<String, dynamic>> getWatchProviders(int movieId) async {
    try {
      final response = await _dio.get('/movie/$movieId/watch/providers');
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return data;
      }
      return <String, dynamic>{};
    } catch (e) {
      throw Exception('Failed to fetch watch providers: $e');
    }
  }

  /// Direct TMDB TV discovery fallback when FastAPI backend is unreachable (e.g. physical device on 10.0.2.2).
  Future<List<Map<String, dynamic>>> discoverTvRaw({
    String category = 'popular',
    int page = 1,
  }) async {
    String endpoint = '/tv/popular';
    final Map<String, dynamic> qp = {'page': page, 'language': 'en-US'};
    switch (category) {
      case 'trending':
        endpoint = '/trending/tv/week';
        break;
      case 'top_rated':
        endpoint = '/tv/top_rated';
        break;
      case 'latest':
        endpoint = '/discover/tv';
        qp['sort_by'] = 'first_air_date.desc';
        qp['vote_count.gte'] = 10;
        break;
      case 'korean':
        endpoint = '/discover/tv';
        qp['with_origin_country'] = 'KR';
        break;
      case 'indian':
        endpoint = '/discover/tv';
        qp['with_origin_country'] = 'IN';
        break;
      case 'turkish':
        endpoint = '/discover/tv';
        qp['with_origin_country'] = 'TR';
        break;
      case 'american':
        endpoint = '/discover/tv';
        qp['with_origin_country'] = 'US';
        break;
      case 'african':
        endpoint = '/discover/tv';
        qp['with_origin_country'] = 'NG|ZA|KE|GH|EG';
        break;
      case 'animation':
        endpoint = '/discover/tv';
        qp['with_genres'] = '16';
        break;
      case 'drama':
        endpoint = '/discover/tv';
        qp['with_genres'] = '18';
        break;
      case 'crime':
        endpoint = '/discover/tv';
        qp['with_genres'] = '80';
        break;
      case 'sci_fi':
        endpoint = '/discover/tv';
        qp['with_genres'] = '10765';
        break;
    }
    final resp = await _dio.get(endpoint, queryParameters: qp);
    final results = (resp.data?['results'] as List?) ?? [];
    return results.map<Map<String, dynamic>>((raw) {
      final m = Map<String, dynamic>.from(raw as Map);
      final firstAir = (m['first_air_date'] ?? '').toString();
      return {
        'tmdb_id': m['id'],
        'media_type': 'tv',
        'title': m['name'] ?? m['original_name'] ?? 'Untitled Series',
        'description': m['overview'] ?? '',
        'poster_url': getImageUrl(m['poster_path']?.toString()),
        'background_url': getImageUrl(m['backdrop_path']?.toString(), size: 'w1280'),
        'release_year': firstAir.length >= 4 ? int.tryParse(firstAir.substring(0, 4)) : null,
        'vote_average': m['vote_average'] ?? 0.0,
        'availability_status': 'tmdb_only',
        'availability_state': 'metadata_only',
        'is_playable': false,
      };
    }).toList();
  }

  Future<List<Map<String, dynamic>>> searchMultiRaw({
    required String query,
    String mediaType = 'all',
    int page = 1,
  }) async {
    final ep = mediaType == 'tv'
        ? '/search/tv'
        : (mediaType == 'movie' ? '/search/movie' : '/search/multi');
    final resp = await _dio.get(ep, queryParameters: {'query': query, 'page': page});
    final results = (resp.data?['results'] as List?) ?? [];
    return results
        .where((r) => mediaType != 'all' || r['media_type'] == 'movie' || r['media_type'] == 'tv')
        .map<Map<String, dynamic>>((raw) {
      final m = Map<String, dynamic>.from(raw as Map);
      final mt = mediaType != 'all' ? mediaType : (m['media_type']?.toString() ?? 'movie');
      final dt = (mt == 'tv' ? m['first_air_date'] : m['release_date'])?.toString() ?? '';
      return {
        'tmdb_id': m['id'],
        'media_type': mt,
        'title': (mt == 'tv' ? m['name'] : m['title']) ?? m['original_name'] ?? m['original_title'] ?? 'Untitled',
        'description': m['overview'] ?? '',
        'poster_url': getImageUrl(m['poster_path']?.toString()),
        'background_url': getImageUrl(m['backdrop_path']?.toString(), size: 'w1280'),
        'release_year': dt.length >= 4 ? int.tryParse(dt.substring(0, 4)) : null,
        'vote_average': m['vote_average'] ?? 0.0,
        'availability_status': 'tmdb_only',
        'availability_state': 'metadata_only',
        'is_playable': false,
      };
    }).toList();
  }

  Future<Map<String, dynamic>> getTvDetailsRaw(int tmdbId) async {
    final resp = await _dio.get(
      '/tv/$tmdbId',
      queryParameters: {'append_to_response': 'credits,videos,content_ratings'},
    );
    final d = Map<String, dynamic>.from(resp.data as Map);
    final firstAir = (d['first_air_date'] ?? '').toString();
    final cast = ((d['credits']?['cast'] as List?) ?? []).take(12).map((c) {
      return {
        'name': c['name'],
        'role': c['character'] ?? 'Cast',
        'profile_url': getImageUrl(c['profile_path']?.toString(), size: 'w185'),
      };
    }).toList();
    final seasons = ((d['seasons'] as List?) ?? [])
        .where((s) => ((s['season_number'] as num?) ?? -1) >= 0)
        .map((s) => {
              'season_number': s['season_number'],
              'title': s['name'] ?? 'Season ${s['season_number']}',
              'description': s['overview'] ?? '',
              'episode_count': s['episode_count'] ?? 0,
              'air_date': s['air_date'],
              'poster_url': getImageUrl(s['poster_path']?.toString()),
              'episodes': <Map<String, dynamic>>[],
            })
        .toList();
    return {
      'tmdb_id': d['id'],
      'title': d['name'] ?? d['original_name'] ?? 'Untitled Series',
      'description': d['overview'] ?? '',
      'poster_url': getImageUrl(d['poster_path']?.toString()),
      'background_url': getImageUrl(d['backdrop_path']?.toString(), size: 'w1280'),
      'genres': ((d['genres'] as List?) ?? []).map((g) => g['name']?.toString() ?? '').where((s) => s.isNotEmpty).toList(),
      'release_year': firstAir.length >= 4 ? int.tryParse(firstAir.substring(0, 4)) : null,
      'vote_average': d['vote_average'] ?? 0.0,
      'content_rating': 'TV-14',
      'cast_crew': cast,
      'seasons': seasons,
      'availability_state': 'metadata_only',
      'availability_label': 'Metadata Only — Coming Soon',
      'is_playable': false,
    };
  }

  Future<List<Map<String, dynamic>>> getTvSeasonRaw(int tmdbId, int seasonNumber) async {
    final resp = await _dio.get('/tv/$tmdbId/season/$seasonNumber');
    final eps = (resp.data?['episodes'] as List?) ?? [];
    return eps.map<Map<String, dynamic>>((raw) {
      final ep = Map<String, dynamic>.from(raw as Map);
      return {
        'id': ep['id'],
        'episode_number': ep['episode_number'],
        'title': ep['name'] ?? 'Episode ${ep['episode_number']}',
        'description': ep['overview'] ?? '',
        'air_date': ep['air_date'],
        'duration': ep['runtime'] != null ? ((ep['runtime'] as num).toInt() * 60) : null,
        'thumbnail_url': getImageUrl(ep['still_path']?.toString()),
        'is_playable': false,
        'video_url': '',
      };
    }).toList();
  }
}

class _CategorySpec {
  final String? mediaType;
  final List<int>? movieGenres;
  final List<int>? tvGenres;
  final String? withKeywords;
  final String? originCountry;
  final String? originalLanguage;
  final String? fallbackQuery;
  final String? defaultAgeBadge;
  final String? defaultCountryBadge;

  const _CategorySpec({
    this.mediaType,
    this.movieGenres,
    this.tvGenres,
    this.withKeywords,
    this.originCountry,
    this.originalLanguage,
    this.fallbackQuery,
    this.defaultAgeBadge,
    this.defaultCountryBadge,
  });
}

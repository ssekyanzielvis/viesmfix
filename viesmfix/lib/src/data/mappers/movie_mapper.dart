import '../../domain/entities/movie_entity.dart';
import '../models/remote/tmdb_movie_model.dart';

class MovieMapper {
  static const Set<String> _validContentTypes = {
    'movie',
    'tv_series',
    'miniseries',
    'animated_movie',
    'animated_series',
    'anime_series',
    'documentary_movie',
    'documentary_series',
    'multipart_content',
    'tv_special',
  };

  /// Resolves the canonical content type. An explicit backend/admin
  /// `content_type` always wins. Otherwise the verified TMDB `media_type`
  /// decides movie vs. episodic, and genres only refine the sub-type
  /// (never flip a movie into a series).
  static String resolveContentType({
    String? explicitContentType,
    required String mediaType,
    List<int> genreIds = const [],
    String? originalLanguage,
    String? originCountry,
  }) {
    final explicit = explicitContentType?.trim().toLowerCase();
    if (explicit != null && _validContentTypes.contains(explicit)) {
      return explicit;
    }
    final isTv = mediaType.toLowerCase() == 'tv';
    final isAnimation = genreIds.contains(16);
    final isDocumentary = genreIds.contains(99);
    final isJapanese = (originalLanguage ?? '').toLowerCase() == 'ja' ||
        (originCountry ?? '').toUpperCase() == 'JP';
    if (isTv) {
      if (isAnimation && isJapanese) return 'anime_series';
      if (isAnimation) return 'animated_series';
      if (isDocumentary) return 'documentary_series';
      return 'tv_series';
    }
    if (isAnimation) return 'animated_movie';
    if (isDocumentary) return 'documentary_movie';
    return 'movie';
  }

  static MovieEntity fromTMDBModel(TMDBMovieModel model) {
    final mediaType = model.mediaType ?? 'movie';
    final genreIds = model.genreIds ?? <int>[];
    return MovieEntity(
      id: model.id,
      title: model.title,
      overview: model.overview,
      posterPath: model.posterPath,
      backdropPath: model.backdropPath,
      voteAverage: model.voteAverage,
      voteCount: model.voteCount,
      releaseDate: model.releaseDate,
      genreIds: genreIds,
      adult: model.adult,
      originalLanguage: model.originalLanguage,
      popularity: model.popularity,
      mediaType: mediaType,
      contentType: resolveContentType(
        explicitContentType: model.contentType,
        mediaType: mediaType,
        genreIds: genreIds,
        originalLanguage: model.originalLanguage,
        originCountry: model.originCountry,
      ),
      ageRating: model.ageRating,
      originCountry: model.originCountry,
    );
  }

  static MovieDetailEntity fromTMDBDetailModel(TMDBMovieDetailModel model) {
    final mediaType = model.mediaType ?? 'movie';
    final genreIds = (model.genreIds != null && model.genreIds!.isNotEmpty)
        ? model.genreIds!
        : (model.genres?.map((g) => g.id).toList() ?? <int>[]);
    return MovieDetailEntity(
      id: model.id,
      title: model.title,
      overview: model.overview,
      posterPath: model.posterPath,
      backdropPath: model.backdropPath,
      voteAverage: model.voteAverage,
      voteCount: model.voteCount,
      releaseDate: model.releaseDate,
      genreIds: model.genreIds ?? [],
      adult: model.adult,
      originalLanguage: model.originalLanguage,
      popularity: model.popularity,
      mediaType: mediaType,
      contentType: resolveContentType(
        explicitContentType: model.contentType,
        mediaType: mediaType,
        genreIds: genreIds,
        originalLanguage: model.originalLanguage,
        originCountry: model.originCountry,
      ),
      ageRating: model.ageRating,
      originCountry: model.originCountry,
      runtime: model.runtime,
      genres:
          model.genres?.map((g) => Genre(id: g.id, name: g.name)).toList() ??
          [],
      tagline: model.tagline,
      budget: model.budget,
      revenue: model.revenue,
      status: model.status,
      cast:
          model.credits?.cast
              ?.map(
                (c) => Cast(
                  id: c.id,
                  name: c.name,
                  character: c.character,
                  profilePath: c.profilePath,
                  order: c.order,
                ),
              )
              .toList() ??
          [],
      crew:
          model.credits?.crew
              ?.map(
                (c) => Crew(
                  id: c.id,
                  name: c.name,
                  job: c.job,
                  department: c.department,
                  profilePath: c.profilePath,
                ),
              )
              .toList() ??
          [],
      similar: model.similar?.results.map(fromTMDBModel).toList() ?? [],
      videos:
          model.videos?.results
              ?.map(
                (v) => Video(
                  id: v.id,
                  key: v.key,
                  name: v.name,
                  site: v.site,
                  type: v.type,
                  size: v.size,
                ),
              )
              .toList() ??
          [],
    );
  }

  static List<MovieEntity> fromTMDBModelList(List<TMDBMovieModel> models) {
    return models.map(fromTMDBModel).toList();
  }
}

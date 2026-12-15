import 'package:equatable/equatable.dart';

class MovieEntity extends Equatable {
  final int id;
  final String title;
  final String? overview;
  final String? posterPath;
  final String? backdropPath;
  final double? voteAverage;
  final int? voteCount;
  final String? releaseDate;
  final List<int> genreIds;
  final bool? adult;
  final String? originalLanguage;
  final double? popularity;
  final String mediaType; // 'movie' or 'tv'
  final String contentType; // 'movie', 'tv_series', 'miniseries', 'animated_movie', 'animated_series', 'anime_series', 'documentary_movie', 'documentary_series', 'multipart_content', 'tv_special'
  final String? ageRating; // 'G', 'PG', 'PG-13', '16+', '18+'
  final String? originCountry; // e.g. 'US', 'NG', 'IN', 'UG', 'ZA'

  const MovieEntity({
    required this.id,
    required this.title,
    this.overview,
    this.posterPath,
    this.backdropPath,
    this.voteAverage,
    this.voteCount,
    this.releaseDate,
    this.genreIds = const [],
    this.adult,
    this.originalLanguage,
    this.popularity,
    this.mediaType = 'movie',
    this.contentType = 'movie',
    this.ageRating,
    this.originCountry,
  });

  /// Canonical series classification without false-positive genre ID heuristics.
  bool get isSeries =>
      mediaType.toLowerCase() == 'tv' ||
      contentType == 'tv_series' ||
      contentType == 'miniseries' ||
      contentType == 'animated_series' ||
      contentType == 'anime_series' ||
      contentType == 'documentary_series' ||
      contentType == 'multipart_content';

  bool get isMultipart => contentType == 'multipart_content';
  bool get isSpecial => contentType == 'tv_special';

  String get computedAgeRating {
    if (ageRating != null && ageRating!.trim().isNotEmpty) {
      return ageRating!;
    }
    if (adult == true) return '18+';
    if (genreIds.contains(27) && (genreIds.contains(53) || genreIds.contains(80))) {
      return '18+';
    }
    if (genreIds.contains(27) || genreIds.contains(80) || genreIds.contains(10752)) {
      return '16+';
    }
    if (genreIds.contains(10751) || genreIds.contains(16)) {
      return 'PG';
    }
    if (genreIds.contains(53) || genreIds.contains(28) || genreIds.contains(18)) {
      return 'PG-13';
    }
    return 'PG';
  }

  bool get isAdult18Plus => computedAgeRating == '18+' || adult == true;

  bool get requiresParentalGuidance =>
      computedAgeRating == 'PG' ||
      computedAgeRating == 'PG-13' ||
      computedAgeRating == '16+';

  String get countryBadge {
    if (originCountry != null && originCountry!.trim().isNotEmpty) {
      return originCountry!.toUpperCase();
    }
    switch ((originalLanguage ?? 'en').toLowerCase()) {
      case 'hi':
      case 'ta':
      case 'te':
        return 'IN';
      case 'yo':
      case 'ig':
      case 'ha':
        return 'NG';
      case 'sw':
      case 'lg':
        return 'UG';
      case 'ko':
        return 'KR';
      case 'ja':
        return 'JP';
      case 'zh':
      case 'cn':
        return 'CN';
      case 'fr':
        return 'FR';
      case 'es':
        return 'ES';
      case 'pt':
        return 'BR';
      case 'ar':
        return 'EG';
      default:
        return 'US';
    }
  }

  MovieEntity copyWith({
    int? id,
    String? title,
    String? overview,
    String? posterPath,
    String? backdropPath,
    double? voteAverage,
    int? voteCount,
    String? releaseDate,
    List<int>? genreIds,
    bool? adult,
    String? originalLanguage,
    double? popularity,
    String? mediaType,
    String? contentType,
    String? ageRating,
    String? originCountry,
  }) {
    return MovieEntity(
      id: id ?? this.id,
      title: title ?? this.title,
      overview: overview ?? this.overview,
      posterPath: posterPath ?? this.posterPath,
      backdropPath: backdropPath ?? this.backdropPath,
      voteAverage: voteAverage ?? this.voteAverage,
      voteCount: voteCount ?? this.voteCount,
      releaseDate: releaseDate ?? this.releaseDate,
      genreIds: genreIds ?? this.genreIds,
      adult: adult ?? this.adult,
      originalLanguage: originalLanguage ?? this.originalLanguage,
      popularity: popularity ?? this.popularity,
      mediaType: mediaType ?? this.mediaType,
      contentType: contentType ?? this.contentType,
      ageRating: ageRating ?? this.ageRating,
      originCountry: originCountry ?? this.originCountry,
    );
  }

  @override
  List<Object?> get props => [
    id,
    title,
    overview,
    posterPath,
    backdropPath,
    voteAverage,
    voteCount,
    releaseDate,
    genreIds,
    adult,
    originalLanguage,
    popularity,
    mediaType,
    contentType,
    ageRating,
    originCountry,
  ];
}

class MovieDetailEntity extends MovieEntity {
  final int? runtime;
  final List<Genre> genres;
  final String? tagline;
  final int? budget;
  final int? revenue;
  final String? status;
  final List<Cast> cast;
  final List<Crew> crew;
  final List<MovieEntity> similar;
  final List<Video> videos;

  const MovieDetailEntity({
    required super.id,
    required super.title,
    super.overview,
    super.posterPath,
    super.backdropPath,
    super.voteAverage,
    super.voteCount,
    super.releaseDate,
    super.genreIds,
    super.adult,
    super.originalLanguage,
    super.popularity,
    super.mediaType = 'movie',
    super.contentType = 'movie',
    super.ageRating,
    super.originCountry,
    this.runtime,
    this.genres = const [],
    this.tagline,
    this.budget,
    this.revenue,
    this.status,
    this.cast = const [],
    this.crew = const [],
    this.similar = const [],
    this.videos = const [],
  });

  @override
  List<Object?> get props => [
    ...super.props,
    runtime,
    genres,
    tagline,
    budget,
    revenue,
    status,
    cast,
    crew,
    similar,
    videos,
  ];
}

class Genre extends Equatable {
  final int id;
  final String name;

  const Genre({required this.id, required this.name});

  @override
  List<Object> get props => [id, name];
}

class Cast extends Equatable {
  final int id;
  final String name;
  final String? character;
  final String? profilePath;
  final int? order;

  const Cast({
    required this.id,
    required this.name,
    this.character,
    this.profilePath,
    this.order,
  });

  @override
  List<Object?> get props => [id, name, character, profilePath, order];
}

class Crew extends Equatable {
  final int id;
  final String name;
  final String? job;
  final String? department;
  final String? profilePath;

  const Crew({
    required this.id,
    required this.name,
    this.job,
    this.department,
    this.profilePath,
  });

  @override
  List<Object?> get props => [id, name, job, department, profilePath];
}

class Video extends Equatable {
  final String id;
  final String key;
  final String name;
  final String site;
  final String type;
  final int size;

  const Video({
    required this.id,
    required this.key,
    required this.name,
    required this.site,
    required this.type,
    required this.size,
  });

  @override
  List<Object> get props => [id, key, name, site, type, size];
}

import 'package:flutter/material.dart';

import '../../domain/entities/movie_entity.dart';
import '../../presentation/features/movie/screens/movie_detail_screen.dart';
import '../../presentation/features/series/screens/series_detail_screen.dart';

/// Single source of truth for opening content details.
///
/// Episodic content (tv_series, miniseries, animated_series, anime_series,
/// documentary_series, multipart_content) always opens the TV series
/// experience. TMDB movie and TV identifiers can overlap numerically, so
/// series are always resolved through the TV namespace (`tmdbId` / local
/// `seriesId`) and never through `/movie/{id}`.
class ContentNavigator {
  ContentNavigator._();

  static bool isEpisodic({String? mediaType, String? contentType}) {
    final mt = (mediaType ?? '').toLowerCase();
    final ct = (contentType ?? '').toLowerCase();
    return mt == 'tv' ||
        ct == 'series' ||
        ct == 'tv_series' ||
        ct == 'miniseries' ||
        ct == 'animated_series' ||
        ct == 'anime_series' ||
        ct == 'documentary_series' ||
        ct == 'multipart_content';
  }

  static Widget buildDetailFor(MovieEntity movie) {
    if (movie.isSeries) {
      return SeriesDetailScreen(
        tmdbId: movie.id,
        initialTitle: movie.title,
      );
    }
    return MovieDetailScreen(movieId: movie.id);
  }

  static Future<void> openEntity(BuildContext context, MovieEntity movie) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => buildDetailFor(movie)),
    );
  }

  /// Opens content described by a raw backend/TMDB map.
  static Future<void> openMap(BuildContext context, Map<String, dynamic> item) {
    final mediaType = item['media_type']?.toString();
    final contentType = item['content_type']?.toString();
    final title = (item['title'] ?? item['name'])?.toString();

    if (isEpisodic(mediaType: mediaType, contentType: contentType)) {
      final localId = item['local_series_id'] ??
          (item['in_cms'] == true ? item['id'] : null);
      final tmdbId = (item['tmdb_id'] ?? (localId == null ? item['id'] : null)) as num?;
      return Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SeriesDetailScreen(
            seriesId: localId is num ? localId.toInt() : null,
            tmdbId: tmdbId?.toInt(),
            initialTitle: title,
          ),
        ),
      );
    }

    final movieId = (item['tmdb_id'] ?? item['id']) as num?;
    if (movieId == null) return Future.value();
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => MovieDetailScreen(movieId: movieId.toInt())),
    );
  }
}

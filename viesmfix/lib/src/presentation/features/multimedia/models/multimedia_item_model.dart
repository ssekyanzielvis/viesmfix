import 'package:flutter/material.dart';

/// Represents a single playable or readable file/track/chapter within a
/// [MultimediaItem] (e.g. an Audiobook chapter, Album track, TV episode, or
/// Digital Book text/PDF/EPUB edition).
class MultimediaTrackFile {
  final int index;
  final String title;
  final String fileFormat;
  final String playbackUrl;
  final int durationSeconds;

  const MultimediaTrackFile({
    required this.index,
    required this.title,
    required this.fileFormat,
    required this.playbackUrl,
    this.durationSeconds = 0,
  });

  factory MultimediaTrackFile.fromJson(Map<String, dynamic> json, {int fallbackIndex = 1}) {
    return MultimediaTrackFile(
      index: (json['index'] as num?)?.toInt() ??
          (json['track_number'] as num?)?.toInt() ??
          fallbackIndex,
      title: (json['title'] ?? json['filename'] ?? 'Track $fallbackIndex').toString(),
      fileFormat: (json['file_format'] ?? 'mp3').toString().toLowerCase(),
      playbackUrl: (json['playback_url'] ?? '').toString(),
      durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'index': index,
        'title': title,
        'file_format': fileFormat,
        'playback_url': playbackUrl,
        'duration_seconds': durationSeconds,
      };
}

/// Represents a unified digital content item across all 13 platform categories:
/// `movie`, `documentary`, `animation`, `classic_tv`, `music`, `audiobook`,
/// `podcast`, `radio`, `book`, `education`, `historical_news`,
/// `cultural_archive`, and `retro_game`.
class MultimediaItem {
  final String externalId;
  final String provider;
  final String contentType;
  final String title;
  final String? subtitle;
  final String description;
  final String? creator;
  final int? releaseYear;
  final String? originalRecordingDate;
  final String? country;
  final String? region;
  final String? historicalPeriod;
  final List<String> subjects;
  final List<String> categories;
  final String? learningPath;
  final String? seriesTitle;
  final int? seasonNumber;
  final int? episodeNumber;
  final String thumbnailUrl;
  final String? primaryStreamUrl;
  final String primaryFormat;
  final int durationSeconds;
  final List<MultimediaTrackFile> files;
  final String? readableText;
  final bool isChildSafe;
  final bool isArchivedBroadcast;
  final bool borrowingRestricted;
  final bool emulatorSupported;
  final String? emulatorUrl;
  final bool isFeatured;

  const MultimediaItem({
    required this.externalId,
    this.provider = 'internet_archive',
    required this.contentType,
    required this.title,
    this.subtitle,
    this.description = '',
    this.creator,
    this.releaseYear,
    this.originalRecordingDate,
    this.country,
    this.region,
    this.historicalPeriod,
    this.subjects = const [],
    this.categories = const [],
    this.learningPath,
    this.seriesTitle,
    this.seasonNumber,
    this.episodeNumber,
    required this.thumbnailUrl,
    this.primaryStreamUrl,
    this.primaryFormat = 'mp4',
    this.durationSeconds = 0,
    this.files = const [],
    this.readableText,
    this.isChildSafe = false,
    this.isArchivedBroadcast = false,
    this.borrowingRestricted = false,
    this.emulatorSupported = false,
    this.emulatorUrl,
    this.isFeatured = false,
  });

  bool get isVideo => const {
        'movie',
        'documentary',
        'animation',
        'classic_tv',
        'education',
        'historical_news',
        'cultural_archive',
      }.contains(contentType);

  bool get isAudio => const {
        'music',
        'audiobook',
        'podcast',
        'radio',
      }.contains(contentType);

  bool get isBook => contentType == 'book';

  bool get isRetroGame => contentType == 'retro_game';

  String get formattedDuration {
    if (durationSeconds <= 0) {
      if (isBook) return 'Digital Book';
      if (isRetroGame) return 'Interactive Archive';
      return 'Full Length';
    }
    final mins = (durationSeconds / 60).round();
    if (mins >= 60) {
      final h = mins ~/ 60;
      final m = mins % 60;
      return '${h}h ${m}m';
    }
    return '${mins}m';
  }

  String get typeBadgeLabel {
    switch (contentType) {
      case 'movie':
        return 'MOVIE';
      case 'documentary':
        return 'DOCUMENTARY';
      case 'animation':
        return 'ANIMATION';
      case 'classic_tv':
        return 'CLASSIC TV';
      case 'music':
        return 'MUSIC & CONCERT';
      case 'audiobook':
        return 'AUDIOBOOK';
      case 'podcast':
        return 'PODCAST';
      case 'radio':
        return 'ARCHIVED RADIO';
      case 'book':
        return 'DIGITAL BOOK';
      case 'education':
        return 'LEARNING HUB';
      case 'historical_news':
        return 'NEWSREEL';
      case 'cultural_archive':
        return 'CULTURAL ARCHIVE';
      case 'retro_game':
        return 'RETRO ARCADE';
      default:
        return contentType.toUpperCase();
    }
  }

  IconData get typeIcon {
    switch (contentType) {
      case 'movie':
        return Icons.movie_creation_outlined;
      case 'documentary':
        return Icons.public_rounded;
      case 'animation':
        return Icons.auto_awesome_rounded;
      case 'classic_tv':
        return Icons.live_tv_rounded;
      case 'music':
        return Icons.music_note_rounded;
      case 'audiobook':
        return Icons.headphones_rounded;
      case 'podcast':
        return Icons.podcasts_rounded;
      case 'radio':
        return Icons.radio_rounded;
      case 'book':
        return Icons.menu_book_rounded;
      case 'education':
        return Icons.school_rounded;
      case 'historical_news':
        return Icons.newspaper_rounded;
      case 'cultural_archive':
        return Icons.account_balance_rounded;
      case 'retro_game':
        return Icons.videogame_asset_rounded;
      default:
        return Icons.play_circle_outline_rounded;
    }
  }

  Color get accentColor {
    switch (contentType) {
      case 'documentary':
        return const Color(0xFF10B981);
      case 'animation':
        return const Color(0xFFF59E0B);
      case 'classic_tv':
        return const Color(0xFF3B82F6);
      case 'music':
        return const Color(0xFFEC4899);
      case 'audiobook':
        return const Color(0xFF8B5CF6);
      case 'podcast':
      case 'radio':
        return const Color(0xFF06B6D4);
      case 'book':
        return const Color(0xFFD97706);
      case 'education':
        return const Color(0xFF14B8A6);
      case 'historical_news':
      case 'cultural_archive':
        return const Color(0xFFEAB308);
      case 'retro_game':
        return const Color(0xFFA855F7);
      default:
        return const Color(0xFFE50914);
    }
  }

  factory MultimediaItem.fromJson(Map<String, dynamic> json) {
    final extId = (json['external_id'] ?? json['identifier'] ?? '').toString();
    final rawFiles = (json['files'] as List<dynamic>?) ?? const [];
    final parsedFiles = <MultimediaTrackFile>[];
    for (var i = 0; i < rawFiles.length; i++) {
      final raw = rawFiles[i];
      if (raw is Map<String, dynamic>) {
        parsedFiles.add(MultimediaTrackFile.fromJson(raw, fallbackIndex: i + 1));
      } else if (raw is Map) {
        parsedFiles.add(
          MultimediaTrackFile.fromJson(Map<String, dynamic>.from(raw), fallbackIndex: i + 1),
        );
      }
    }

    return MultimediaItem(
      externalId: extId,
      provider: (json['provider'] ?? 'internet_archive').toString(),
      contentType: (json['content_type'] ?? 'movie').toString(),
      title: (json['title'] ?? extId).toString(),
      subtitle: json['subtitle']?.toString(),
      description: (json['description'] ?? '').toString(),
      creator: json['creator']?.toString(),
      releaseYear: (json['release_year'] as num?)?.toInt(),
      originalRecordingDate: json['original_recording_date']?.toString(),
      country: json['country']?.toString(),
      region: json['region']?.toString(),
      historicalPeriod: json['historical_period']?.toString(),
      subjects: ((json['subjects'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      categories: ((json['categories'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      learningPath: json['learning_path']?.toString(),
      seriesTitle: json['series_title']?.toString(),
      seasonNumber: (json['season_number'] as num?)?.toInt(),
      episodeNumber: (json['episode_number'] as num?)?.toInt(),
      thumbnailUrl: (json['thumbnail_url'] ?? 'https://archive.org/services/img/$extId').toString(),
      primaryStreamUrl: json['primary_stream_url']?.toString(),
      primaryFormat: (json['primary_format'] ?? 'mp4').toString(),
      durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 0,
      files: parsedFiles,
      readableText: json['readable_text']?.toString(),
      isChildSafe: json['is_child_safe'] == true,
      isArchivedBroadcast: json['is_archived_broadcast'] == true,
      borrowingRestricted: json['borrowing_restricted'] == true,
      emulatorSupported: json['emulator_supported'] == true,
      emulatorUrl: json['emulator_url']?.toString(),
      isFeatured: json['is_featured'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'external_id': externalId,
        'provider': provider,
        'content_type': contentType,
        'title': title,
        'subtitle': subtitle,
        'description': description,
        'creator': creator,
        'release_year': releaseYear,
        'original_recording_date': originalRecordingDate,
        'country': country,
        'region': region,
        'historical_period': historicalPeriod,
        'subjects': subjects,
        'categories': categories,
        'learning_path': learningPath,
        'series_title': seriesTitle,
        'season_number': seasonNumber,
        'episode_number': episodeNumber,
        'thumbnail_url': thumbnailUrl,
        'primary_stream_url': primaryStreamUrl,
        'primary_format': primaryFormat,
        'duration_seconds': durationSeconds,
        'files': files.map((f) => f.toJson()).toList(),
        'readable_text': readableText,
        'is_child_safe': isChildSafe,
        'is_archived_broadcast': isArchivedBroadcast,
        'borrowing_restricted': borrowingRestricted,
        'emulator_supported': emulatorSupported,
        'emulator_url': emulatorUrl,
        'is_featured': isFeatured,
      };
}

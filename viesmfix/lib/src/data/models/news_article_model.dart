import '../../domain/entities/news_article_entity.dart';

/// News article model for JSON serialization
class NewsArticleModel {
  final SourceModel source;
  final String? author;
  final String title;
  final String? description;
  final String url;
  final String? urlToImage;
  final String publishedAt;
  final String? content;

  NewsArticleModel({
    required this.source,
    this.author,
    required this.title,
    this.description,
    required this.url,
    this.urlToImage,
    required this.publishedAt,
    this.content,
  });

  factory NewsArticleModel.fromJson(Map<String, dynamic> json) {
    final rawSource = json['source'];
    final sourceModel = rawSource is Map<String, dynamic>
        ? SourceModel.fromJson(rawSource)
        : rawSource is Map
            ? SourceModel.fromJson(Map<String, dynamic>.from(rawSource))
            : SourceModel(id: null, name: rawSource?.toString() ?? 'ViesMFlix News');
    return NewsArticleModel(
      source: sourceModel,
      author: json['author']?.toString(),
      title: (json['title'] ?? '').toString(),
      description: json['description']?.toString(),
      url: (json['url'] ?? '').toString(),
      urlToImage: json['urlToImage']?.toString(),
      publishedAt: (json['publishedAt'] ?? '').toString(),
      content: json['content']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'source': source.toJson(),
      'author': author,
      'title': title,
      'description': description,
      'url': url,
      'urlToImage': urlToImage,
      'publishedAt': publishedAt,
      'content': content,
    };
  }

  static DateTime _parseDate(String raw) {
    if (raw.trim().isEmpty) return DateTime.now();
    final iso = DateTime.tryParse(raw.trim());
    if (iso != null) return iso.toLocal();
    // Parse RFC 2822 RSS timestamps (e.g. "Mon, 14 Dec 2026 14:22:00 GMT")
    final rfcMatch = RegExp(
      r'^(?:[A-Za-z]{3},\s*)?(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+(\d{2}):(\d{2})(?::(\d{2}))?',
    ).firstMatch(raw.trim());
    if (rfcMatch != null) {
      const months = {
        'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
        'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
      };
      final day = int.tryParse(rfcMatch.group(1)!) ?? 1;
      final month = months[rfcMatch.group(2)!.toLowerCase()] ?? 1;
      final year = int.tryParse(rfcMatch.group(3)!) ?? DateTime.now().year;
      final hour = int.tryParse(rfcMatch.group(4)!) ?? 0;
      final minute = int.tryParse(rfcMatch.group(5)!) ?? 0;
      final second = int.tryParse(rfcMatch.group(6) ?? '0') ?? 0;
      return DateTime.utc(year, month, day, hour, minute, second).toLocal();
    }
    return DateTime.now();
  }

  NewsArticleEntity toEntity({
    NewsCategory? category,
    bool isBookmarked = false,
  }) {
    return NewsArticleEntity(
      id: url.isNotEmpty ? url.hashCode.toString() : title.hashCode.toString(),
      sourceId: source.id,
      sourceName: source.name,
      author: author,
      title: title,
      description: description,
      url: url,
      urlToImage: urlToImage,
      publishedAt: _parseDate(publishedAt),
      content: content,
      category: category,
      isBookmarked: isBookmarked,
    );
  }
}

class SourceModel {
  final String? id;
  final String name;

  SourceModel({this.id, required this.name});

  factory SourceModel.fromJson(Map<String, dynamic> json) {
    return SourceModel(
      id: json['id']?.toString(),
      name: (json['name'] ?? 'News Desk').toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {'id': id, 'name': name};
  }
}

class NewsSourceModel {
  final String id;
  final String name;
  final String? description;
  final String? url;
  final String? category;
  final String? language;
  final String? country;

  NewsSourceModel({
    required this.id,
    required this.name,
    this.description,
    this.url,
    this.category,
    this.language,
    this.country,
  });

  factory NewsSourceModel.fromJson(Map<String, dynamic> json) {
    return NewsSourceModel(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      description: json['description'],
      url: json['url'],
      category: json['category'],
      language: json['language'],
      country: json['country'],
    );
  }

  NewsSourceEntity toEntity() {
    return NewsSourceEntity(
      id: id,
      name: name,
      description: description,
      url: url,
      category: category != null ? NewsCategory.fromKey(category!) : null,
      language: language,
      country: country,
    );
  }
}

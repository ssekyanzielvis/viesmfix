import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/news_article_model.dart';
import '../../core/constants/environment.dart';

/// Resilient remote data source for ViesMFlix News.
///
/// Resolution order:
/// 1. FastAPI Backend (`/api/v1/news/...`) across `Environment.candidateBackendOrigins`
/// 2. Direct live NewsAPI.org (`Environment.newsApiKey`) + public RSS / ESPN feeds
///    when the local FastAPI backend is unreachable from a physical mobile device
/// 3. Offline curated fallback articles only when there is zero internet connectivity
class NewsRemoteDataSource {
  final Dio dio;
  final SupabaseClient? supabase;
  final List<String> functionNames;
  String? _resolvedBackendOrigin;

  NewsRemoteDataSource({
    required this.dio,
    this.supabase,
    String? edgeFunctionUrl,
  }) : functionNames = [
         Environment.newsFunctionName,
         'news',
         'news_api',
         'news-proxy',
         'newsproxy',
       ];

  Future<Map<String, dynamic>?> _invokeBackend(
    String subpath,
    Map<String, dynamic> queryParameters,
  ) async {
    final cleanedParams = Map<String, dynamic>.fromEntries(
      queryParameters.entries.where((e) => e.value != null),
    );
    final origins = <String>{
      if (_resolvedBackendOrigin != null) _resolvedBackendOrigin!,
      ...Environment.candidateBackendOrigins,
    }.toList();

    for (final origin in origins) {
      try {
        final response = await dio.get(
          '$origin/api/v1/news/$subpath',
          queryParameters: cleanedParams,
          options: Options(
            sendTimeout: const Duration(seconds: 3),
            receiveTimeout: const Duration(seconds: 8),
            headers: const {'Content-Type': 'application/json'},
          ),
        );
        if (response.statusCode == 200 && response.data != null) {
          _resolvedBackendOrigin = origin;
          return response.data is Map<String, dynamic>
              ? Map<String, dynamic>.from(response.data as Map)
              : Map<String, dynamic>.from(
                  jsonDecode(response.data.toString()) as Map,
                );
        }
      } catch (_) {
        // Try next candidate backend origin
      }
    }
    return null;
  }

  /// Direct live NewsAPI.org fallback when local FastAPI is unreachable on device
  Future<List<NewsArticleModel>> _fetchDirectNewsApi({
    String? category,
    String? query,
    String? country,
    String? from,
    String? to,
    String? sortBy,
    int page = 1,
    int pageSize = 20,
  }) async {
    final apiKey = Environment.newsApiKey.trim();
    if (apiKey.isEmpty || apiKey == 'mock') return [];

    try {
      final catNorm = (category ?? 'movies').toLowerCase().trim();
      final Response<dynamic> response;
      if (query != null && query.trim().isNotEmpty) {
        response = await dio.get(
          'https://newsapi.org/v2/everything',
          queryParameters: {
            'apiKey': apiKey,
            'q': query.trim(),
            'language': 'en',
            'sortBy': sortBy ?? 'publishedAt',
            if (from != null) 'from': from,
            if (to != null) 'to': to,
            'page': page,
            'pageSize': pageSize,
          },
          options: Options(receiveTimeout: const Duration(seconds: 8)),
        );
      } else if (catNorm == 'movies') {
        response = await dio.get(
          'https://newsapi.org/v2/everything',
          queryParameters: {
            'apiKey': apiKey,
            'q': 'movies OR cinema OR "box office" OR "TV series" OR Hollywood OR Netflix',
            'language': 'en',
            'sortBy': 'publishedAt',
            'page': page,
            'pageSize': pageSize,
          },
          options: Options(receiveTimeout: const Duration(seconds: 8)),
        );
      } else {
        response = await dio.get(
          'https://newsapi.org/v2/top-headlines',
          queryParameters: {
            'apiKey': apiKey,
            'country': country ?? 'us',
            if (catNorm.isNotEmpty && catNorm != 'all') 'category': catNorm,
            'page': page,
            'pageSize': pageSize,
          },
          options: Options(receiveTimeout: const Duration(seconds: 8)),
        );
      }

      if (response.statusCode == 200 && response.data is Map) {
        final rawList = (response.data['articles'] as List?) ?? const [];
        return rawList
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((a) {
              final title = (a['title'] ?? '').toString().trim();
              return title.isNotEmpty && title != '[Removed]';
            })
            .map((json) => NewsArticleModel.fromJson(json))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  /// Direct public RSS fallback (BBC / Variety / ESPN) when both local FastAPI and NewsAPI fail
  Future<List<NewsArticleModel>> _fetchDirectPublicFeed({
    String? category,
    String? query,
  }) async {
    final catNorm = (category ?? 'movies').toLowerCase().trim();
    if (catNorm == 'sports' && (query == null || query.isEmpty)) {
      try {
        final res = await dio.get(
          'https://site.api.espn.com/apis/site/v2/sports/soccer/eng.1/news',
          options: Options(receiveTimeout: const Duration(seconds: 8)),
        );
        if (res.statusCode == 200 && res.data is Map) {
          final items = (res.data['articles'] as List?) ?? const [];
          return items.whereType<Map>().take(20).map((item) {
            final images = (item['images'] as List?) ?? const [];
            final img = images.isNotEmpty && images.first is Map
                ? images.first['url']?.toString()
                : null;
            final webLink = ((item['links'] as Map?)?['web'] as Map?)?['href']?.toString() ?? '';
            return NewsArticleModel(
              source: SourceModel(id: 'espn', name: 'ESPN Football'),
              author: item['byline']?.toString() ?? 'ESPN Desk',
              title: item['headline']?.toString() ?? 'Sports Update',
              description: item['description']?.toString(),
              url: webLink,
              urlToImage: img ??
                  'https://images.unsplash.com/photo-1522778119026-d647f0596c20?w=800&q=80',
              publishedAt: item['published']?.toString() ?? DateTime.now().toIso8601String(),
              content: item['description']?.toString(),
            );
          }).toList();
        }
      } catch (_) {}
    }

    final rssUrls = <String, List<MapEntry<String, String>>>{
      'movies': [
        const MapEntry('Variety Film', 'https://variety.com/v/film/feed/'),
        const MapEntry('BBC Entertainment & Arts', 'https://feeds.bbci.co.uk/news/entertainment_and_arts/rss.xml'),
      ],
      'entertainment': [
        const MapEntry('Variety', 'https://variety.com/feed/'),
        const MapEntry('BBC Entertainment & Arts', 'https://feeds.bbci.co.uk/news/entertainment_and_arts/rss.xml'),
      ],
      'business': [
        const MapEntry('BBC Business', 'https://feeds.bbci.co.uk/news/business/rss.xml'),
      ],
      'technology': [
        const MapEntry('BBC Technology', 'https://feeds.bbci.co.uk/news/technology/rss.xml'),
      ],
      'science': [
        const MapEntry('BBC Science', 'https://feeds.bbci.co.uk/news/science_and_environment/rss.xml'),
      ],
      'health': [
        const MapEntry('BBC Health', 'https://feeds.bbci.co.uk/news/health/rss.xml'),
      ],
      'general': [
        const MapEntry('BBC World News', 'https://feeds.bbci.co.uk/news/world/rss.xml'),
        const MapEntry('BBC Africa', 'https://feeds.bbci.co.uk/news/world/africa/rss.xml'),
      ],
    };

    final feeds = rssUrls[catNorm] ?? rssUrls['general']!;
    final results = <NewsArticleModel>[];
    final qLower = query?.trim().toLowerCase() ?? '';

    for (final feed in feeds) {
      try {
        final res = await dio.get<String>(
          feed.value,
          options: Options(
            responseType: ResponseType.plain,
            receiveTimeout: const Duration(seconds: 8),
          ),
        );
        final xml = res.data ?? '';
        if (xml.isEmpty) continue;
        final itemMatches = RegExp(r'<item\b[^>]*>([\s\S]*?)</item>', caseSensitive: false)
            .allMatches(xml);
        for (final m in itemMatches.take(15)) {
          final block = m.group(1) ?? '';
          final title = _extractXmlTag(block, 'title');
          if (title.isEmpty) continue;
          final desc = _extractXmlTag(block, 'description');
          if (qLower.isNotEmpty &&
              !title.toLowerCase().contains(qLower) &&
              !desc.toLowerCase().contains(qLower)) {
            continue;
          }
          final link = _extractXmlTag(block, 'link');
          final pubDate = _extractXmlTag(block, 'pubDate');
          final imgMatch = RegExp(
            r'''(?:url|src)=["'](https?://[^"']+(?:\.jpg|\.jpeg|\.png|\.webp|image|ichef)[^"']*)["']''',
            caseSensitive: false,
          ).firstMatch(block);
          results.add(
            NewsArticleModel(
              source: SourceModel(
                id: feed.key.toLowerCase().replaceAll(' ', '_'),
                name: feed.key,
              ),
              author: feed.key,
              title: title,
              description: desc,
              url: link.isNotEmpty ? link : feed.value,
              urlToImage: imgMatch?.group(1) ??
                  (catNorm == 'movies'
                      ? 'https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=800&q=80'
                      : 'https://images.unsplash.com/photo-1495020689067-958852a7765e?w=800&q=80'),
              publishedAt: pubDate.isNotEmpty ? pubDate : DateTime.now().toIso8601String(),
              content: desc,
            ),
          );
        }
      } catch (_) {}
    }
    return results;
  }

  String _extractXmlTag(String block, String tag) {
    final m = RegExp(
      '<$tag[^>]*>(?:<!\\[CDATA\\[)?([\\s\\S]*?)(?:\\]\\]>)?<\\/$tag>',
      caseSensitive: false,
    ).firstMatch(block);
    if (m == null) return '';
    return (m.group(1) ?? '')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  List<NewsArticleModel> _parseBackendArticles(Map<String, dynamic> data) {
    final root = data['data'] is Map<String, dynamic> ? data['data'] as Map<String, dynamic> : data;
    final rawArticles = (root['articles'] ?? root['results']) as List?;
    if (rawArticles == null) return [];
    return rawArticles
        .whereType<Map>()
        .map((e) => NewsArticleModel.fromJson(Map<String, dynamic>.from(e)))
        .where((a) => a.title.trim().isNotEmpty)
        .toList();
  }

  /// Fetch top headlines
  Future<List<NewsArticleModel>> getTopHeadlines({
    String? category,
    String? country,
    int page = 1,
    int pageSize = 20,
  }) async {
    // 1. Try FastAPI backend
    final backendData = await _invokeBackend('top-headlines', {
      'category': category,
      'country': country ?? 'us',
      'page': page,
      'pageSize': pageSize,
    });
    if (backendData != null) {
      final parsed = _parseBackendArticles(backendData);
      if (parsed.isNotEmpty) return parsed;
    }

    // 2. Direct NewsAPI.org live fallback
    final directApi = await _fetchDirectNewsApi(
      category: category,
      country: country,
      page: page,
      pageSize: pageSize,
    );
    if (directApi.isNotEmpty) return directApi;

    // 3. Direct public RSS / ESPN feed fallback
    final directRss = await _fetchDirectPublicFeed(category: category);
    if (directRss.isNotEmpty) return directRss;

    // 4. Offline-only graceful fallback
    return page == 1 ? _getOfflineFallbackArticles(category) : [];
  }

  List<NewsArticleModel> _getOfflineFallbackArticles(String? category) {
    final now = DateTime.now();
    return [
      NewsArticleModel(
        source: SourceModel(id: 'viesmflix_cinema', name: 'ViesMFlix Cinema Desk'),
        author: 'Cinema Desk',
        title: 'Most Anticipated Movies & Series Releases This Season',
        description:
            'Explore major studio blockbusters, African cinema premieres, and returning hit TV series arriving on ViesMFlix.',
        url: 'https://viesmfix.com/news/anticipated-releases',
        urlToImage:
            'https://images.unsplash.com/photo-1536440136628-849c177e76a1?auto=format&fit=crop&q=80&w=800',
        publishedAt: now.subtract(const Duration(hours: 2)).toIso8601String(),
        content:
            'Connect to the internet and pull to refresh for real-time global, cinema, and sports headlines.',
      ),
      NewsArticleModel(
        source: SourceModel(id: 'variety', name: 'Entertainment & Film'),
        author: 'Film Editor',
        title: 'Behind the Scenes: How Next-Gen Visual Effects Are Transforming Sci-Fi Cinema',
        description:
            'Directors and visual effects supervisors share how virtual production stages are reshaping episodic television and feature films.',
        url: 'https://viesmfix.com/news/vfx-cinema',
        urlToImage:
            'https://images.unsplash.com/photo-1489599849927-2ee91cede3ba?auto=format&fit=crop&q=80&w=800',
        publishedAt: now.subtract(const Duration(hours: 5)).toIso8601String(),
        content:
            'Connect to the internet and pull to refresh for real-time global, cinema, and sports headlines.',
      ),
    ];
  }

  /// Search news articles
  Future<List<NewsArticleModel>> searchNews({
    required String query,
    String? from,
    String? to,
    String? sortBy,
    int page = 1,
    int pageSize = 20,
  }) async {
    // 1. Try FastAPI backend /news/search
    final backendData = await _invokeBackend('search', {
      'q': query,
      'from': from,
      'to': to,
      'sortBy': sortBy ?? 'publishedAt',
      'page': page,
      'pageSize': pageSize,
    });
    if (backendData != null) {
      final parsed = _parseBackendArticles(backendData);
      if (parsed.isNotEmpty) return parsed;
    }

    // 2. Direct NewsAPI.org search fallback
    final directApi = await _fetchDirectNewsApi(
      query: query,
      from: from,
      to: to,
      sortBy: sortBy,
      page: page,
      pageSize: pageSize,
    );
    if (directApi.isNotEmpty) return directApi;

    // 3. Direct public RSS search fallback
    final directRss = await _fetchDirectPublicFeed(category: 'movies', query: query);
    if (directRss.isNotEmpty) return directRss;

    return [];
  }

  /// Get news sources
  Future<List<NewsSourceModel>> getNewsSources({
    String? category,
    String? language,
    String? country,
  }) async {
    final data = await _invokeBackend('sources', {
      'category': category,
      'language': language,
      'country': country,
    });
    if (data != null) {
      final root = data['data'] is Map<String, dynamic> ? data['data'] as Map<String, dynamic> : data;
      final rawSources = (root['sources'] ?? root['results']) as List?;
      if (rawSources != null) {
        return rawSources
            .whereType<Map>()
            .map((json) => NewsSourceModel.fromJson(Map<String, dynamic>.from(json)))
            .toList();
      }
    }
    return [];
  }
}

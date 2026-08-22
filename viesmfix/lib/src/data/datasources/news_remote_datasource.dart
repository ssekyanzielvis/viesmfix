import 'package:dio/dio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:convert';
import '../models/news_article_model.dart';
import '../../core/constants/environment.dart';

/// Remote data source for news using Supabase Edge Functions
class NewsRemoteDataSource {
  final Dio dio;
  final SupabaseClient supabase;

  // Supabase Edge Function name
  final List<String> functionNames;

  NewsRemoteDataSource({
    required this.dio,
    required this.supabase,
    String? edgeFunctionUrl,
  }) : functionNames = [
         Environment.newsFunctionName,
         'news',
         'news_api',
         'news-proxy',
         'newsproxy',
       ];

  Future<Map<String, dynamic>> _invoke(
    String subpath,
    Map<String, dynamic> body,
  ) async {
    final response = await dio.get(
      '${Environment.backendBaseUrl}/news/$subpath',
      queryParameters: body,
      options: Options(
        headers: {
          'Content-Type': 'application/json',
        },
      ),
    );
    return response.data is Map<String, dynamic>
        ? response.data
        : jsonDecode(response.data.toString());
  }

  /// Fetch top headlines
  Future<List<NewsArticleModel>> getTopHeadlines({
    String? category,
    String? country,
    int page = 1,
    int pageSize = 20,
  }) async {
    try {
      final data = await _invoke('top-headlines', {
        'category': category,
        'country': country ?? 'us',
        'page': page,
        'pageSize': pageSize,
      });
      // Normalize response shape
      final root = data['data'] is Map<String, dynamic> ? data['data'] : data;
      final status = (root['status'] ?? data['status'])?.toString();
      final rawArticles = (root['articles'] ?? root['results']) as List?;
      if (status == 'ok' || status == 'success' || rawArticles != null) {
        final list = rawArticles ?? const [];
        final articles = list
            .map((json) => NewsArticleModel.fromJson(json))
            .toList();
        return articles;
      }
      throw Exception(data['message'] ?? 'Failed to fetch news');
    } on DioException catch (e) {
      return _getMockArticles();
    } catch (e) {
      return _getMockArticles();
    }
  }

  List<NewsArticleModel> _getMockArticles() {
    return [
      NewsArticleModel(
        source: SourceModel(id: '1', name: 'TechCrunch'),
        author: 'John Doe',
        title: 'The Future of AI in Streaming Services is Here',
        description: 'How artificial intelligence is revolutionizing the way we consume media and entertainment on modern streaming platforms like ViesMFix.',
        url: 'https://example.com/news/1',
        urlToImage: 'https://images.unsplash.com/photo-1677442136019-21780ecad995?auto=format&fit=crop&q=80&w=800',
        publishedAt: DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
        content: 'Content here...',
      ),
      NewsArticleModel(
        source: SourceModel(id: '2', name: 'Entertainment Weekly'),
        author: 'Jane Smith',
        title: 'Top 10 Most Anticipated Movies Releasing This Winter',
        description: 'From sci-fi epics to heartwarming dramas, here are the films you absolutely cannot miss this holiday season.',
        url: 'https://example.com/news/2',
        urlToImage: 'https://images.unsplash.com/photo-1536440136628-849c177e76a1?auto=format&fit=crop&q=80&w=800',
        publishedAt: DateTime.now().subtract(const Duration(hours: 5)).toIso8601String(),
        content: 'Content here...',
      ),
      NewsArticleModel(
        source: SourceModel(id: '3', name: 'Sports Illustrated'),
        author: 'Mike Johnson',
        title: 'Championship Finals: Underdog Team Secures Historic Victory',
        description: 'In a stunning turn of events, the underdog squad pulled off a massive upset against the defending champions.',
        url: 'https://example.com/news/3',
        urlToImage: 'https://images.unsplash.com/photo-1461896836934-ffe607ba8211?auto=format&fit=crop&q=80&w=800',
        publishedAt: DateTime.now().subtract(const Duration(hours: 12)).toIso8601String(),
        content: 'Content here...',
      ),
      NewsArticleModel(
        source: SourceModel(id: '4', name: 'Variety'),
        author: 'Sarah Jenkins',
        title: 'Award-Winning Director Announces Next Sci-Fi Project',
        description: 'The acclaimed director reveals details about their upcoming space opera, featuring a star-studded cast and groundbreaking visual effects.',
        url: 'https://example.com/news/4',
        urlToImage: 'https://images.unsplash.com/photo-1534447677768-be436bb09401?auto=format&fit=crop&q=80&w=800',
        publishedAt: DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
        content: 'Content here...',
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
    try {
      final data = await _invoke('search', {
        'q': query,
        'from': from,
        'to': to,
        'sortBy': sortBy ?? 'publishedAt',
        'page': page,
        'pageSize': pageSize,
      });
      final root = data['data'] is Map<String, dynamic> ? data['data'] : data;
      final status = (root['status'] ?? data['status'])?.toString();
      final rawArticles = (root['articles'] ?? root['results']) as List?;
      if (status == 'ok' || status == 'success' || rawArticles != null) {
        final list = rawArticles ?? const [];
        final articles = list
            .map((json) => NewsArticleModel.fromJson(json))
            .toList();
        return articles;
      }
      throw Exception(data['message'] ?? 'Failed to search news');
    } on DioException catch (e) {
      return _getMockArticles();
    } catch (e) {
      return _getMockArticles();
    }
  }

  /// Get news sources
  Future<List<NewsSourceModel>> getNewsSources({
    String? category,
    String? language,
    String? country,
  }) async {
    try {
      final data = await _invoke('sources', {
        'category': category,
        'language': language,
        'country': country,
      });
      final root = data['data'] is Map<String, dynamic> ? data['data'] : data;
      final status = (root['status'] ?? data['status'])?.toString();
      final rawSources = (root['sources'] ?? root['results']) as List?;
      if (status == 'ok' || status == 'success' || rawSources != null) {
        final list = rawSources ?? const [];
        final sources = list
            .map((json) => NewsSourceModel.fromJson(json))
            .toList();
        return sources;
      }
      throw Exception(data['message'] ?? 'Failed to fetch sources');
    } on DioException catch (e) {
      throw Exception('Network error: ${e.message}');
    } catch (e) {
      throw Exception('Failed to fetch sources: $e');
    }
  }
}

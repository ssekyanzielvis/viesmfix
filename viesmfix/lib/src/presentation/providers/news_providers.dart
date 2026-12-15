import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/entities/news_article_entity.dart';
import '../../domain/repositories/news_repository.dart';
import '../../domain/usecases/news_usecases.dart';
import '../../data/datasources/news_remote_datasource.dart';
import '../../data/datasources/news_local_datasource.dart';
import '../../data/repositories/news_repository_impl.dart';
import 'common_providers.dart';

// Data sources
final dioProvider = Provider<Dio>(
  (ref) => Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 4),
      receiveTimeout: const Duration(seconds: 12),
      sendTimeout: const Duration(seconds: 4),
    ),
  ),
);

final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  try {
    return Supabase.instance.client;
  } catch (_) {
    return null;
  }
});

/// News does not depend on Supabase Auth/DB to fetch headlines; never gate it off.
final newsRemoteDataSourceProvider = Provider<NewsRemoteDataSource>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return NewsRemoteDataSource(dio: ref.watch(dioProvider), supabase: client);
});

final newsLocalDataSourceProvider = Provider<NewsLocalDataSource>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return NewsLocalDataSource(prefs);
});

final newsRepositoryProvider = Provider<NewsRepository>((ref) {
  final remote = ref.watch(newsRemoteDataSourceProvider);
  final local = ref.watch(newsLocalDataSourceProvider);
  return NewsRepositoryImpl(remoteDataSource: remote, localDataSource: local);
});

// Use cases
final getTopHeadlinesUseCaseProvider = Provider<GetTopHeadlines>((ref) {
  return GetTopHeadlines(ref.watch(newsRepositoryProvider));
});

final searchNewsUseCaseProvider = Provider<SearchNews>((ref) {
  return SearchNews(ref.watch(newsRepositoryProvider));
});

final bookmarkArticleUseCaseProvider = Provider<BookmarkArticle>((ref) {
  return BookmarkArticle(ref.watch(newsRepositoryProvider));
});

final removeBookmarkUseCaseProvider = Provider<RemoveBookmark>((ref) {
  return RemoveBookmark(ref.watch(newsRepositoryProvider));
});

final getBookmarkedArticlesUseCaseProvider = Provider<GetBookmarkedArticles>((
  ref,
) {
  return GetBookmarkedArticles(ref.watch(newsRepositoryProvider));
});

// State providers
class NewsNotifier extends StateNotifier<AsyncValue<List<NewsArticleEntity>>> {
  final GetTopHeadlines getTopHeadlines;
  final SearchNews searchNews;
  int _requestId = 0;

  NewsNotifier({required this.getTopHeadlines, required this.searchNews})
    : super(const AsyncValue.loading());

  Future<void> fetchTopHeadlines({
    NewsCategory? category,
    String? country,
    int page = 1,
    bool forceRefresh = false,
    bool append = false,
  }) async {
    final reqId = ++_requestId;
    if (!append) {
      state = const AsyncValue.loading();
    }
    final result = await getTopHeadlines(
      category: category,
      country: country,
      page: page,
      forceRefresh: forceRefresh,
    );

    if (reqId != _requestId) return;

    result.fold(
      (failure) {
        if (!append) {
          state = AsyncValue.error(failure.message, StackTrace.current);
        }
      },
      (articles) {
        if (append) {
          final existing = state.valueOrNull ?? const <NewsArticleEntity>[];
          final existingIds = existing.map((e) => e.id).toSet();
          final merged = [
            ...existing,
            ...articles.where((a) => !existingIds.contains(a.id)),
          ];
          state = AsyncValue.data(merged);
        } else {
          state = AsyncValue.data(articles);
        }
      },
    );
  }

  Future<void> search({
    required String query,
    DateTime? from,
    DateTime? to,
    String? sortBy,
    int page = 1,
    bool append = false,
  }) async {
    if (query.trim().isEmpty) {
      state = const AsyncValue.data([]);
      return;
    }

    final reqId = ++_requestId;
    if (!append) {
      state = const AsyncValue.loading();
    }
    final result = await searchNews(
      query: query.trim(),
      from: from,
      to: to,
      sortBy: sortBy,
      page: page,
    );

    if (reqId != _requestId) return;

    result.fold(
      (failure) {
        if (!append) {
          state = AsyncValue.error(failure.message, StackTrace.current);
        }
      },
      (articles) {
        if (append) {
          final existing = state.valueOrNull ?? const <NewsArticleEntity>[];
          final existingIds = existing.map((e) => e.id).toSet();
          state = AsyncValue.data([
            ...existing,
            ...articles.where((a) => !existingIds.contains(a.id)),
          ]);
        } else {
          state = AsyncValue.data(articles);
        }
      },
    );
  }

  void toggleBookmarkLocal(String articleId) {
    state.whenData((articles) {
      state = AsyncValue.data(
        articles
            .map(
              (a) => a.id == articleId
                  ? a.copyWith(isBookmarked: !a.isBookmarked)
                  : a,
            )
            .toList(),
      );
    });
  }

  void appendArticles(List<NewsArticleEntity> newArticles) {
    state.whenData((articles) {
      state = AsyncValue.data([...articles, ...newArticles]);
    });
  }
}

final newsProvider =
    StateNotifierProvider<NewsNotifier, AsyncValue<List<NewsArticleEntity>>>((
      ref,
    ) {
      return NewsNotifier(
        getTopHeadlines: ref.watch(getTopHeadlinesUseCaseProvider),
        searchNews: ref.watch(searchNewsUseCaseProvider),
      );
    });

final bookmarkedArticlesProvider =
    FutureProvider<List<BookmarkedArticleEntity>>((ref) async {
      final useCase = ref.watch(getBookmarkedArticlesUseCaseProvider);
      final result = await useCase();

      return result.fold(
        (failure) => throw Exception(failure.message),
        (articles) => articles,
      );
    });

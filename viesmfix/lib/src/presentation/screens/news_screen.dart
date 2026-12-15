import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/router/app_router.dart';
import '../../domain/entities/news_article_entity.dart';
import '../providers/news_providers.dart';
import '../widgets/enhanced_news_card.dart';
import '../widgets/news_responsive_widgets.dart';

class NewsScreen extends ConsumerStatefulWidget {
  const NewsScreen({super.key});

  @override
  ConsumerState<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends ConsumerState<NewsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  NewsCategory _selectedCategory = NewsCategory.movies;
  final ScrollController _scrollController = ScrollController();
  int _currentPage = 1;
  bool _isLoadingMore = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: NewsCategory.values.length,
      vsync: this,
    );

    _tabController.addListener(() {
      if (_tabController.indexIsChanging) return;
      final nextCat = NewsCategory.values[_tabController.index];
      if (nextCat != _selectedCategory) {
        setState(() {
          _selectedCategory = nextCat;
          _currentPage = 1;
          _isLoadingMore = false;
        });
        _loadNews();
      }
    });

    _scrollController.addListener(_onScroll);
    // Schedule initial fetch after the first frame so Riverpod provider state
    // is never mutated synchronously during widget tree build/init.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadNews();
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent * 0.9 &&
        !_isLoadingMore) {
      _loadMore();
    }
  }

  Future<void> _loadNews({bool forceRefresh = false}) async {
    await ref.read(newsProvider.notifier).fetchTopHeadlines(
      category: _selectedCategory,
      page: _currentPage,
      forceRefresh: forceRefresh,
      append: false,
    );
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore) return;
    setState(() {
      _isLoadingMore = true;
      _currentPage++;
    });
    try {
      await ref.read(newsProvider.notifier).fetchTopHeadlines(
        category: _selectedCategory,
        page: _currentPage,
        append: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isLoadingMore = false);
      }
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final newsState = ref.watch(newsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.newspaper, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            const Text('News'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Search News',
            icon: const Icon(Icons.search),
            onPressed: () {
              context.push(AppRoutes.newsSearch);
            },
          ),
          IconButton(
            tooltip: 'Bookmarks',
            icon: const Icon(Icons.bookmarks),
            onPressed: () {
              context.push(AppRoutes.newsBookmarks);
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          onTap: (index) {
            final nextCat = NewsCategory.values[index];
            if (nextCat != _selectedCategory) {
              setState(() {
                _selectedCategory = nextCat;
                _currentPage = 1;
                _isLoadingMore = false;
              });
              _loadNews();
            }
          },
          tabs: NewsCategory.values.map((category) {
            return Tab(text: category.displayName);
          }).toList(),
        ),
      ),
      body: newsState.when(
        data: (articles) {
          if (articles.isEmpty) {
            return NewsEmptyState(
              icon: Icons.newspaper,
              title: 'No News Available',
              message: 'Pull to refresh or try a different category',
              onRetry: () {
                setState(() => _currentPage = 1);
                _loadNews(forceRefresh: true);
              },
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              setState(() {
                _currentPage = 1;
                _isLoadingMore = false;
              });
              await _loadNews(forceRefresh: true);
            },
            child: ResponsiveNewsBuilder(
              controller: _scrollController,
              children: [
                ...articles.map(
                  (article) => EnhancedNewsArticleCard(
                    article: article,
                    onTap: () => _openArticle(article),
                    onBookmark: () => _toggleBookmark(article),
                  ),
                ),
                if (_isLoadingMore) const NewsPaginationLoader(),
              ],
            ),
          );
        },
        loading: () => const NewsGridShimmer(),
        error: (error, stack) => NewsErrorState(
          error: error.toString(),
          onRetry: () {
            setState(() => _currentPage = 1);
            _loadNews(forceRefresh: true);
          },
        ),
      ),
    );
  }

  void _openArticle(NewsArticleEntity article) {
    context.push(AppRoutes.newsArticle, extra: article);
  }

  Future<void> _toggleBookmark(NewsArticleEntity article) async {
    ref.read(newsProvider.notifier).toggleBookmarkLocal(article.id);
    if (article.isBookmarked) {
      await ref.read(removeBookmarkUseCaseProvider).call(article.id);
    } else {
      await ref.read(bookmarkArticleUseCaseProvider).call(article);
    }
    ref.invalidate(bookmarkedArticlesProvider);
  }
}

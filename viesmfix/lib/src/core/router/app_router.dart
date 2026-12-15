import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../presentation/features/movie/screens/movie_detail_screen.dart';
import '../../presentation/features/movie/screens/where_to_watch_screen.dart';
import '../../presentation/features/series/screens/series_detail_screen.dart';
import '../../presentation/features/search/screens/search_screen.dart';
import '../../presentation/screens/news_screen.dart';
import '../../presentation/screens/news_search_screen.dart';
import '../../presentation/screens/news_bookmarks_screen.dart';
import '../../presentation/screens/news_article_detail_screen.dart';
import '../../domain/entities/news_article_entity.dart';
import '../../presentation/screens/sports_screens.dart';
import '../../presentation/screens/sports_search_screen.dart';
import '../../presentation/screens/sports_bookmarks_screen.dart';
import '../../presentation/screens/sports_settings_screen.dart';
import '../../domain/entities/sport_event_entity.dart';
import '../../presentation/features/auth/screens/login_screen.dart';
import '../../presentation/features/auth/screens/signup_screen.dart';

import '../../presentation/screens/main_screen.dart';
import '../../presentation/features/profile/screens/contact_support_screen.dart';
import '../../presentation/features/profile/screens/subscription_screen.dart';
import '../../presentation/features/explore/screens/explore_screen.dart';
import '../../presentation/features/splash/screens/vmf_splash_screen.dart';

// Route names
class AppRoutes {
  static const splash = '/splash';
  static const home = '/';
  static const movieDetail = '/movie/:id';
  static const search = '/search';
  static const explore = '/explore';
  static const watchlist = '/watchlist';
  static const profile = '/profile';
  static const subscription = '/subscription';
  static const settings = '/settings';
  static const login = '/login';
  static const signup = '/signup';

  // News routes
  static const news = '/news';
  static const newsSearch = '/news/search';
  static const newsBookmarks = '/news/bookmarks';
  static const newsArticle = '/news/article';

  // Sports routes
  static const sports = '/sports';
  static const sportsMatchDetail = '/sports/match';
  static const sportsSearch = '/sports/search';
  static const sportsBookmarks = '/sports/bookmarks';
  static const sportsSettings = '/sports/settings';
  static const mySports = '/my-sports';
}

// Router provider
final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.splash,
    debugLogDiagnostics: false,
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        name: 'splash',
        builder: (context, state) => const VmfSplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.home,
        name: 'home',
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 300),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeOut,
              ),
              child: child,
            );
          },
          child: const MainScreen(),
        ),
      ),
      GoRoute(
        path: '/movie/:id',
        name: 'movie-detail',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return MovieDetailScreen(movieId: id);
        },
      ),
      GoRoute(
        path: '/series/:id',
        name: 'series-detail',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          final byTmdb = state.uri.queryParameters['source'] != 'local';
          return SeriesDetailScreen(
            seriesId: byTmdb ? null : id,
            tmdbId: byTmdb ? id : null,
          );
        },
      ),
      GoRoute(
        path: '/movie/:id/watch',
        name: 'where-to-watch',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          final country = state.uri.queryParameters['country'] ?? 'US';
          return WhereToWatchScreen(movieId: id, countryCode: country);
        },
      ),
      GoRoute(
        path: AppRoutes.search,
        name: 'search',
        builder: (context, state) => const SearchScreen(),
      ),
      // News routes
      GoRoute(
        path: AppRoutes.news,
        name: 'news',
        builder: (context, state) => const NewsScreen(),
      ),
      GoRoute(
        path: AppRoutes.newsSearch,
        name: 'news-search',
        builder: (context, state) => const NewsSearchScreen(),
      ),
      GoRoute(
        path: AppRoutes.newsBookmarks,
        name: 'news-bookmarks',
        builder: (context, state) => const NewsBookmarksScreen(),
      ),
      GoRoute(
        path: AppRoutes.newsArticle,
        name: 'news-article',
        builder: (context, state) {
          final article = state.extra as NewsArticleEntity;
          return NewsArticleDetailScreen(article: article);
        },
      ),
      // Sports routes
      GoRoute(
        path: AppRoutes.sports,
        name: 'sports',
        builder: (context, state) => const SportsScreen(),
      ),
      GoRoute(
        path: AppRoutes.sportsMatchDetail,
        name: 'sports-match-detail',
        builder: (context, state) {
          final match = state.extra as SportEventEntity;
          return MatchDetailScreen(match: match);
        },
      ),
      GoRoute(
        path: AppRoutes.sportsSearch,
        name: 'sports-search',
        builder: (context, state) => const SportsSearchScreen(),
      ),
      GoRoute(
        path: AppRoutes.sportsBookmarks,
        name: 'sports-bookmarks',
        builder: (context, state) => const SportsBookmarksScreen(),
      ),
      GoRoute(
        path: AppRoutes.sportsSettings,
        name: 'sports-settings',
        builder: (context, state) => const SportsSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.signup,
        name: 'signup',
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: AppRoutes.explore,
        name: 'explore',
        builder: (context, state) => const ExploreScreen(),
      ),
      GoRoute(
        path: AppRoutes.subscription,
        name: 'subscription',
        builder: (context, state) => const SubscriptionScreen(),
      ),
      GoRoute(
        path: '/contact-support',
        name: 'contact-support',
        builder: (context, state) => const ContactSupportScreen(),
      ),
      // TODO: Add watchlist route
      // TODO: Add profile route
      // TODO: Add settings route
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Error')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              'Page not found',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(state.uri.toString()),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => context.go(AppRoutes.home),
              child: const Text('Go to Home'),
            ),
          ],
        ),
      ),
    ),
  );
});

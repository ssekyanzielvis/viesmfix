abstract class Environment {
  // Optional: third Supabase project for video URLs
  static const String supabaseVideoUrl = String.fromEnvironment(
    'SUPABASE_VIDEO_URL',
    defaultValue: '',
  );
  static const String supabaseVideoAnonKey = String.fromEnvironment(
    'SUPABASE_VIDEO_ANON_KEY',
    defaultValue: '',
  );

  // ---------- Own Backend (PRIMARY data source for the app) ----------
  static const String backendBaseUrl = String.fromEnvironment(
    'BACKEND_API_URL',
    defaultValue: 'http://localhost:8000/api/v1',
  );
  static const String backendWsUrl = String.fromEnvironment(
    'BACKEND_WS_URL',
    defaultValue: 'ws://localhost:8000/api/v1',
  );

  // ---------- TMDB (last-resort fallback for image CDN only) ----------
  // The app does NOT call TMDB APIs at runtime.
  // TMDB is only used via the admin CMS Import Metadata tool.
  // tmdbApiKey is intentionally left empty here — it lives in the backend .env.
  static const String tmdbApiKey = String.fromEnvironment(
    'TMDB_API_KEY',
    defaultValue: 'eyJhbGciOiJIUzI1NiJ9.eyJhdWQiOiJhZDk5NjY3Y2FiN2E4NmM5MmE5YjhkYTM2YTJjMzZjMSIsIm5iZiI6MTc2Nzc4NTc4MC4wNjksInN1YiI6IjY5NWU0NTM0MmNmM2U2N2YxOWNmZDNmZCIsInNjb3BlcyI6WyJhcGlfcmVhZCJdLCJ2ZXJzaW9uIjoxfQ.2hQ-kczGS2c8Eit-NmCZfOW_wfigr-3_izUoZJhll4Y',
  );
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://fruetivdirwjotdnhlny.supabase.co',
  );
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZydWV0aXZkaXJ3am90ZG5obG55Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODM5NzAxODgsImV4cCI6MjA5OTU0NjE4OH0.TMhLEhH4G-zzGjW8FwDFy9GOZs4RqT4ia89CTuvwO38',
  );
  static const bool isProduction = bool.fromEnvironment('dart.vm.product');
  static const bool isDebug = !isProduction;

  // TMDB Configuration
  static const String tmdbBaseUrl = 'https://api.themoviedb.org/3';
  static const String tmdbImageBaseUrl = 'https://image.tmdb.org/t/p';

  // App Configuration
  static const String appName = 'ViesMFix';
  static const String appVersion = '1.0.0';
  static const int appBuildNumber = 1;

  // Feature Flags
  static const bool enableSocialFeatures = true;
  static const bool enableOfflineMode = true;
  static const bool enableAnalytics = false;
  static const bool enableNews = true;
  static const bool enableSports = true;
  static const bool enableGamification = true;
  static const bool enableWatchParties = true;

  // API Timeouts
  static const Duration apiTimeout = Duration(seconds: 30);
  static const Duration apiConnectTimeout = Duration(seconds: 10);
  static const Duration apiReceiveTimeout = Duration(seconds: 30);

  // Cache Configuration
  static const Duration cacheDuration = Duration(hours: 6);
  static const int maxCacheSize = 100 * 1024 * 1024; // 100MB

  // Pagination
  static const int defaultPageSize = 20;
  static const int trendingPageSize = 10;
  static const int searchPageSize = 20;

  // Validation
  static const int minPasswordLength = 8;
  static const int maxUsernameLength = 30;
  static const int minUsernameLength = 3;

  // Images
  static const Map<String, String> imageSizes = {
    'poster': 'w342',
    'backdrop': 'w780',
    'profile': 'w185',
    'logo': 'w300',
    'original': 'original',
  };

  // Localization
  static const String defaultLanguage = 'en-US';

  // Performance
  static const double scrollThreshold = 0.8;
  static const int preloadItems = 3;
  static const Duration animationDuration = Duration(milliseconds: 300);

  // UI Constants
  static const double cardAspectRatio = 0.67; // 2:3
  static const double desktopBreakpoint = 1024;
  static const double tabletBreakpoint = 768;
  static const double mobileBreakpoint = 480;

  // Default values
  static const String defaultAvatarUrl =
      'https://ui-avatars.com/api/?name=User&background=0F0F0F&color=fff';

  // Edge Function names (override via --dart-define if your deployment differs)
  static const String newsFunctionName = String.fromEnvironment(
    'NEWS_FUNCTION_NAME',
    defaultValue: 'news-proxy',
  );
  static const String sportsFunctionName = String.fromEnvironment(
    'SPORTS_FUNCTION_NAME',
    defaultValue: 'sports-api',
  );
}

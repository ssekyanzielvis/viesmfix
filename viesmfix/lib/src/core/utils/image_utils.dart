import '../../services/api/backend_api_service.dart';

/// Central image URL resolver for the app.
///
/// Priority:
/// 1. Full URL (starts with http/https) → used as-is (Supabase Storage, Cloudflare Images, etc.)
/// 2. TMDB-style relative path (starts with /) → prefixed with TMDB CDN as LAST RESORT fallback.
/// 3. Empty/null → returns empty string (caller should show placeholder).
///
/// This means as content migrates from TMDB-imported metadata to locally stored assets,
/// image loading automatically upgrades without any code change needed.
class ImageUtils {
  /// Resolves any image path to a full URL.
  static String getImageUrl(
    String? path, {
    String size = 'w500',
    bool isOriginal = false,
  }) {
    final tmdbSize = isOriginal ? 'original' : size;
    return BackendApiService.resolveImageUrl(path, tmdbSize: tmdbSize);
  }

  /// Get poster URL (vertical card image)
  static String getPosterUrl(String? posterPath, {bool highQuality = false}) {
    return getImageUrl(posterPath, size: highQuality ? 'original' : 'w342');
  }

  /// Get backdrop URL (wide banner image)
  static String getBackdropUrl(String? backdropPath, {bool highQuality = false}) {
    return getImageUrl(backdropPath, size: highQuality ? 'original' : 'w780', isOriginal: highQuality);
  }

  /// Get profile/cast image URL
  static String getProfileUrl(String? profilePath) {
    return getImageUrl(profilePath, size: 'w185');
  }

  /// Get logo URL
  static String getLogoUrl(String? logoPath) {
    return getImageUrl(logoPath, size: 'w300');
  }

  /// Generate placeholder avatar URL from a display name
  static String getAvatarPlaceholder(String name) {
    final encodedName = Uri.encodeComponent(name);
    return 'https://ui-avatars.com/api/?name=$encodedName&background=0F0F0F&color=fff&size=200';
  }

  /// Check if a URL is valid and loadable
  static bool isValidImageUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    return url.startsWith('http://') || url.startsWith('https://');
  }
}

import 'dart:async';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';
import 'api/backend_api_service.dart';

/// Manages subscription state client-side.
///
/// Responsibilities:
///  - Fetches available tiers from the backend
///  - Checks & caches the user's active subscription
///  - Verifies premium access before playback
///  - Triggers subscribe / cancel flows
class SubscriptionService extends ChangeNotifier {
  static SubscriptionService? _instance;

  final BackendApiService _api = BackendApiService.instance;

  // ── State ──────────────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _tiers = [];
  Map<String, dynamic>? _activeSubscription;
  bool _loading = false;
  String? _error;

  // ── Getters ────────────────────────────────────────────────────────────────
  List<Map<String, dynamic>> get tiers => _tiers;
  Map<String, dynamic>? get activeSubscription => _activeSubscription;
  bool get loading => _loading;
  String? get error => _error;

  bool get hasActiveSubscription =>
      _activeSubscription != null &&
      _activeSubscription!['status'] == 'active';

  String get currentTierName =>
      _activeSubscription?['tier_name'] ?? 'Free';

  String get maxQuality =>
      _activeSubscription?['max_quality'] ?? '480p';

  int get maxScreens =>
      _activeSubscription?['max_screens'] ?? 1;

  bool get isPremium {
    final tier = currentTierName.toLowerCase();
    return tier == 'premium' || tier == 'standard';
  }

  SubscriptionService._internal();

  static SubscriptionService get instance {
    _instance ??= SubscriptionService._internal();
    return _instance!;
  }

  // ── Initialisation ─────────────────────────────────────────────────────────

  /// Call once after login to hydrate tiers and the user's subscription.
  Future<void> initialise() async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      await Future.wait([
        _loadTiers(),
        _loadActiveSubscription(),
      ]);
    } catch (e) {
      _error = 'Failed to load subscription data: $e';
      developer.log(_error!, name: 'Subscription', level: 1000);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> _loadTiers() async {
    _tiers = await _api.getSubscriptionTiers();
    // Sort by sort_order or price
    _tiers.sort((a, b) =>
        (a['sort_order'] ?? a['price'] ?? 0)
            .compareTo(b['sort_order'] ?? b['price'] ?? 0));
  }

  Future<void> _loadActiveSubscription() async {
    _activeSubscription = await _api.getActiveSubscription();
  }

  // ── Access Verification ────────────────────────────────────────────────────

  /// Returns true if the current user may watch [movieId].
  /// The backend checks premium status and geo-restrictions.
  Future<bool> canWatch(int movieId) async {
    return _api.verifyPremiumAccess(movieId);
  }

  /// Quick client-side premium check (no network call).
  bool canWatchLocally({required bool isPremiumContent}) {
    if (!isPremiumContent) return true;
    return hasActiveSubscription && isPremium;
  }

  // ── Subscribe / Cancel ─────────────────────────────────────────────────────

  /// Initiates a subscription to [tierId]. Returns the backend response
  /// which may contain a Flutterwave checkout URL or a confirmation.
  Future<Map<String, dynamic>> subscribe(int tierId, {String paymentMethod = 'flutterwave'}) async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _api.subscribeTier(tierId, paymentMethod: paymentMethod);
      // Refresh the cached subscription
      await _loadActiveSubscription();
      developer.log('Subscribed to tier $tierId', name: 'Subscription');
      return result;
    } catch (e) {
      _error = 'Subscription failed: $e';
      developer.log(_error!, name: 'Subscription', level: 1000);
      rethrow;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Refreshes subscription state (e.g. after a successful payment webhook).
  Future<void> refresh() async {
    await _loadActiveSubscription();
    notifyListeners();
  }

  // ── Tier Helpers ───────────────────────────────────────────────────────────

  Map<String, dynamic>? getTierByName(String name) {
    try {
      return _tiers.firstWhere(
        (t) => (t['name'] as String).toLowerCase() == name.toLowerCase(),
      );
    } catch (_) {
      return null;
    }
  }

  List<String> getTierFeatures(Map<String, dynamic> tier) {
    final features = tier['features'];
    if (features is List) return List<String>.from(features);
    return [];
  }
}

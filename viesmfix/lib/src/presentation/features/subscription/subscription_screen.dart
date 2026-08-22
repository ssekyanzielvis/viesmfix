import 'package:flutter/material.dart';
import '../../../services/subscription_service.dart';

/// Premium subscription paywall screen.
///
/// Displays available tiers in a visually appealing card layout,
/// highlights the user's current plan, and allows upgrading.
class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final SubscriptionService _sub = SubscriptionService.instance;
  bool _loading = true;
  int? _selectedTierId;
  String? _successMessage;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await _sub.initialise();
    setState(() => _loading = false);
  }

  Future<void> _subscribe(int tierId) async {
    setState(() {
      _selectedTierId = tierId;
      _errorMessage = null;
      _successMessage = null;
    });
    try {
      await _sub.subscribe(tierId);
      setState(() => _successMessage = 'Subscription activated!');
    } catch (e) {
      setState(() => _errorMessage = 'Could not complete subscription.');
    } finally {
      setState(() => _selectedTierId = null);
    }
  }

  // ── Tier color theming ────────────────────────────────────────────────────
  static const _tierGradients = {
    'free':     [Color(0xFF374151), Color(0xFF1F2937)],
    'basic':    [Color(0xFF0891B2), Color(0xFF0E7490)],
    'standard': [Color(0xFF7C3AED), Color(0xFF6D28D9)],
    'premium':  [Color(0xFFF43F5E), Color(0xFFBE123C)],
  };

  List<Color> _gradientFor(String tierName) {
    return _tierGradients[tierName.toLowerCase()] ?? _tierGradients['free']!;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF020617),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Choose Your Plan'),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFF43F5E)))
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Current plan banner
                  if (_sub.hasActiveSubscription)
                    Container(
                      padding: const EdgeInsets.all(16),
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: LinearGradient(
                          colors: _gradientFor(_sub.currentTierName),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle, color: Colors.white, size: 28),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Current Plan: ${_sub.currentTierName}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'Max Quality: ${_sub.maxQuality}  •  ${_sub.maxScreens} screen(s)',
                                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Success / error messages
                  if (_successMessage != null)
                    _buildAlert(_successMessage!, const Color(0xFF10B981)),
                  if (_errorMessage != null)
                    _buildAlert(_errorMessage!, const Color(0xFFEF4444)),

                  // Tier cards
                  ..._sub.tiers.map((tier) => _buildTierCard(tier)),

                  const SizedBox(height: 32),
                  Text(
                    'Prices shown in ${_sub.tiers.isNotEmpty ? _sub.tiers.first['currency'] ?? 'USD' : 'USD'}. '
                    'Subscriptions auto-renew unless cancelled.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 11),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildAlert(String text, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: color.withValues(alpha: 0.15),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(text, style: TextStyle(color: color, fontSize: 13)),
    );
  }

  Widget _buildTierCard(Map<String, dynamic> tier) {
    final name = tier['name'] ?? '';
    final price = (tier['price'] ?? 0).toDouble();
    final days = tier['duration_days'] ?? 30;
    final discount = (tier['discount_percent'] ?? 0).toDouble();
    final features = SubscriptionService.instance.getTierFeatures(tier);
    final isCurrentTier = _sub.currentTierName.toLowerCase() == name.toString().toLowerCase();
    final isBusy = _selectedTierId == tier['id'];
    final gradient = _gradientFor(name);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: isCurrentTier
            ? LinearGradient(colors: gradient)
            : null,
        color: isCurrentTier ? null : const Color(0xFF0F172A),
        border: isCurrentTier
            ? null
            : Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (discount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      '-${discount.toInt()}%',
                      style: const TextStyle(
                        color: Color(0xFFFBBF24),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 8),

            // Price
            RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: price == 0 ? 'Free' : '\$${price.toStringAsFixed(0)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (price > 0)
                    TextSpan(
                      text: ' / $days days',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Features
            ...features.map((f) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 16,
                        color: isCurrentTier ? Colors.white.withValues(alpha: 0.9) : const Color(0xFF10B981),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        f,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                )),

            const SizedBox(height: 16),

            // Action button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: isCurrentTier || isBusy || price == 0
                    ? null
                    : () => _subscribe(tier['id']),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isCurrentTier
                      ? Colors.white.withValues(alpha: 0.2)
                      : gradient.first,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.white.withValues(alpha: 0.1),
                  disabledForegroundColor: Colors.white.withValues(alpha: 0.5),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: isBusy
                    ? const SizedBox(
                        width: 18, height: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Text(
                        isCurrentTier ? 'Current Plan' : price == 0 ? 'Free Tier' : 'Subscribe',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

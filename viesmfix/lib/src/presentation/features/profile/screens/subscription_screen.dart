import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../services/api/backend_api_service.dart';

String _formatUgxAmount(num value) {
  final rounded = value.round().toString();
  final buf = StringBuffer();
  for (int i = 0; i < rounded.length; i++) {
    final posFromRight = rounded.length - i;
    buf.write(rounded[i]);
    if (posFromRight > 1 && posFromRight % 3 == 1) {
      buf.write(',');
    }
  }
  return 'UGX ${buf.toString()}';
}

String _extractFriendlyApiError(Object e) {
  if (e is DioException) {
    final data = e.response?.data;
    if (data is Map) {
      final msg = (data['error'] ?? data['detail'] ?? data['message'])?.toString();
      if (msg != null && msg.trim().isNotEmpty) return msg.trim();
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError) {
      return 'Connection timed out. Please check your internet and try again.';
    }
  }
  return e.toString().replaceFirst('Exception: ', '');
}

class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen> {
  static const String _kPrefCurrencyKey = 'vmf_preferred_display_currency';

  bool _isLoading = true;
  String? _errorMessage;

  String _selectedCurrency = 'UGX';
  String _selectedPeriod = 'monthly';

  List<Map<String, dynamic>> _plans = [];
  List<Map<String, dynamic>> _paymentMethods = [];
  Map<String, dynamic>? _mySubscription;

  @override
  void initState() {
    super.initState();
    _initAndLoad();
  }

  Future<void> _initAndLoad() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedCur = prefs.getString(_kPrefCurrencyKey);
      if (savedCur != null && (savedCur == 'UGX' || savedCur == 'USD')) {
        _selectedCurrency = savedCur;
      }
    } catch (_) {}
    await _loadData();
  }

  Future<void> _setCurrency(String currency) async {
    final cur = currency.toUpperCase();
    setState(() {
      _selectedCurrency = cur;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kPrefCurrencyKey, cur);
    } catch (_) {}
    await _loadData();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final api = BackendApiService.instance;
      final results = await Future.wait<dynamic>([
        api.getSubscriptionPlansCatalog(currency: _selectedCurrency),
        api.getActiveSubscription(currency: _selectedCurrency),
      ]);

      if (!mounted) return;
      final catalogData = results[0] as Map<String, dynamic>;
      final subData = results[1] as Map<String, dynamic>?;

      final rawPlans = (catalogData['plans'] as List?) ?? [];
      final parsedPlans = rawPlans
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      final rawMethods = (catalogData['payment_methods'] as List?) ?? [];
      final parsedMethods = rawMethods
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      setState(() {
        _plans = parsedPlans;
        _paymentMethods = parsedMethods;
        _mySubscription = subData;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  Map<String, dynamic>? _getPeriodQuote(
    Map<String, dynamic> plan,
    String period,
    String currency,
  ) {
    final byCur = plan['pricing_by_currency'];
    if (byCur is Map && byCur[currency] is Map) {
      final pMap = byCur[currency] as Map;
      if (pMap[period] is Map) {
        return Map<String, dynamic>.from(pMap[period] as Map);
      }
    }
    final pricing = plan['pricing'];
    if (pricing is Map && pricing[period] is Map) {
      return Map<String, dynamic>.from(pricing[period] as Map);
    }
    return null;
  }

  String _formatDate(String? iso) {
    if (iso == null || iso.isEmpty) return 'No expiration';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  Color _tierAccentColor(String code) {
    switch (code.toUpperCase()) {
      case 'FAMILY':
        return const Color(0xFF10B981); // Emerald / Household
      case 'DIAMOND':
        return const Color(0xFFEC4899); // Pink/Magenta
      case 'GOLD':
        return const Color(0xFFF59E0B); // Amber/Gold
      case 'SILVER':
        return const Color(0xFF8B5CF6); // Purple
      case 'FREE':
        return const Color(0xFF64748B); // Slate
      default:
        return const Color(0xFF6B7280);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0A10),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0A10),
        elevation: 0,
        title: const Text(
          'Subscription & Billing',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
        ),
        actions: [
          // Currency Toggle Pill in AppBar
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: ['UGX', 'USD'].map((cur) {
                  final selected = _selectedCurrency == cur;
                  return GestureDetector(
                    onTap: () => _setCurrency(cur),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        gradient: selected
                            ? const LinearGradient(
                                colors: [Color(0xFF7C3AED), Color(0xFFEC4899)],
                              )
                            : null,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        cur,
                        style: TextStyle(
                          color: selected ? Colors.white : Colors.white70,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          IconButton(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh, size: 20),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_errorMessage != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.redAccent),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                      ),

                    // 1. Global Free Access / Complimentary Access Banner
                    _buildAccessBanner(),

                    // 2. Current Plan & Entitlements Hero Card
                    _buildCurrentPlanHeroCard(),

                    const SizedBox(height: 20),

                    // 3. Quick Manage Billing & Cancel/Reactivate Buttons
                    _buildQuickBillingActions(),

                    const SizedBox(height: 28),

                    // 4. Billing Period Selector (Daily / Weekly -5% / Monthly -7% / Yearly -10%)
                    const Text(
                      'Choose Billing Period',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Save up to 10% with longer billing periods. All prices calculated from the daily base rate.',
                      style: TextStyle(color: Colors.white60, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    _buildBillingPeriodSelector(),

                    const SizedBox(height: 24),

                    // 5. Subscription Packages (SILVER, GOLD, DIAMOND)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Subscription Packages',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Display: $_selectedCurrency',
                          style: const TextStyle(
                            color: Color(0xFFA78BFA),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ..._plans.map(_buildPackageCard),

                    const SizedBox(height: 24),

                    // 6. Active Package Feature Entitlements Matrix
                    _buildActiveEntitlementsSection(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildAccessBanner() {
    final globalFree = _mySubscription?['global_free_access'];
    final sources = (_mySubscription?['access_sources'] as List?) ?? [];
    final isGlobalFree = globalFree is Map && globalFree['enabled'] == true;

    Map<String, dynamic>? specialSource;
    for (final s in sources) {
      if (s is Map &&
          const {
            'complimentary_grant',
            'access_group',
            'global_free_access',
          }.contains(s['source_type'])) {
        specialSource = Map<String, dynamic>.from(s);
        break;
      }
    }

    if (!isGlobalFree && specialSource == null) {
      return const SizedBox.shrink();
    }

    final title = isGlobalFree
        ? (globalFree['banner_message']?.toString() ??
              'Platform Free-Access Mode Active')
        : (specialSource?['label']?.toString() ??
              'Complimentary Access Active');
    final tier =
        (specialSource?['tier_code'] ??
                (globalFree is Map
                    ? globalFree['effective_tier_code']
                    : 'GOLD'))
            .toString()
            .toUpperCase();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF10B981).withValues(alpha: 0.22),
            const Color(0xFF7C3AED).withValues(alpha: 0.22),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF10B981).withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified, color: Color(0xFF10B981), size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Granted $tier tier streaming privileges. Your paid subscription benefits are never downgraded.',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentPlanHeroCard() {
    final sub = _mySubscription;
    final bool isActive =
        sub?['is_active'] == true || sub?['has_active_access'] == true;
    final String effectiveTier =
        (sub?['effective_tier'] ?? sub?['plan_code'] ?? 'FREE')
            .toString()
            .toUpperCase();
    final String planName =
        sub?['plan_name']?.toString() ??
        (isActive ? 'ViesMFlix ${effectiveTier.toUpperCase()}' : 'Free Tier');
    final String statusRaw = (sub?['status'] ?? 'inactive')
        .toString()
        .toUpperCase();
    final String? period = sub?['billing_period']?.toString();
    final String subCur = (sub?['currency'] ?? _selectedCurrency)
        .toString()
        .toUpperCase();
    final String amountStr = (sub?['final_amount'] ?? sub?['amount'] ?? '0')
        .toString();
    final double amountVal = double.tryParse(amountStr) ?? 0;
    final String endsAtStr = _formatDate(sub?['ends_at']?.toString());
    final bool autoRenew = sub?['auto_renew'] == true;
    final bool cancelAtEnd = sub?['cancel_at_period_end'] == true;
    final Map<String, dynamic> usage = (sub?['usage'] is Map)
        ? Map<String, dynamic>.from(sub!['usage'] as Map)
        : <String, dynamic>{};
    final Map<String, dynamic> ent = (sub?['entitlements'] is Map)
        ? Map<String, dynamic>.from(sub!['entitlements'] as Map)
        : <String, dynamic>{};

    final String priceLabel = (!isActive || amountVal <= 0)
        ? (isActive ? 'Complimentary / Sponsored Access' : 'No active paid plan')
        : '${subCur == 'UGX' ? _formatUgxAmount(amountVal) : '\$${amountVal.toStringAsFixed(2)}'} / ${period ?? 'month'}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF5B21B6), Color(0xFF9D174D)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7C3AED).withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Current Plan',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isActive
                      ? const Color(0xFF10B981).withValues(alpha: 0.25)
                      : Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isActive
                        ? const Color(0xFF34D399)
                        : Colors.white38,
                  ),
                ),
                child: Text(
                  isActive ? statusRaw.replaceAll('_', ' ') : 'FREE TIER',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            planName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            priceLabel,
            style: const TextStyle(color: Colors.white70, fontSize: 15),
          ),
          const SizedBox(height: 16),
          const Divider(color: Colors.white24),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  isActive
                      ? (cancelAtEnd
                            ? 'Access ends on $endsAtStr'
                            : 'Renews on $endsAtStr')
                      : 'Select Silver, Gold, or Diamond below to start streaming',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
              if (isActive)
                Text(
                  autoRenew ? 'Auto-Renew ON' : 'Manual Renewal',
                  style: const TextStyle(
                    color: Color(0xFFFBCFE8),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          // Quick Entitlement Counters
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildHeroBadge(
                Icons.hd_outlined,
                'Up to ${ent['max_stream_quality'] ?? '720p'}',
              ),
              _buildHeroBadge(
                Icons.tv,
                '${usage['active_concurrent_streams'] ?? 0}/${ent['max_concurrent_streams'] ?? 1} Screens',
              ),
              _buildHeroBadge(
                Icons.devices,
                '${usage['registered_devices_count'] ?? 0}/${ent['max_registered_devices'] ?? 2} Devices',
              ),
              _buildHeroBadge(
                Icons.download_for_offline_outlined,
                '${usage['active_downloads_count'] ?? 0}/${ent['max_active_downloads'] ?? 0} Downloads',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeroBadge(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white70, size: 15),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickBillingActions() {
    final sub = _mySubscription;
    final status = (sub?['status'] ?? '').toString().toLowerCase();
    final bool hasPaidSub = sub != null &&
        sub['id'] != null &&
        (status == 'active' || status == 'trialing' || status == 'grace_period');
    final bool cancelAtEnd = sub?['cancel_at_period_end'] == true;

    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              onPressed: () => _openManageBillingSheet(),
              icon: const Icon(Icons.receipt_long, size: 18),
              label: const Text(
                'Manage Billing',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFA78BFA),
                side: const BorderSide(color: Color(0xFF7C3AED)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ),
        if (hasPaidSub) ...[
          const SizedBox(width: 12),
          Expanded(
            child: SizedBox(
              height: 48,
              child: cancelAtEnd
                  ? ElevatedButton.icon(
                      onPressed: _handleReactivateSubscription,
                      icon: const Icon(Icons.restore, size: 18),
                      label: const Text('Reactivate'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    )
                  : TextButton.icon(
                      onPressed: _promptCancelSubscription,
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: const Text('Cancel Plan'),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white60,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(color: Colors.white12),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBillingPeriodSelector() {
    final periods = [
      {'key': 'daily', 'label': 'Daily', 'badge': null},
      {'key': 'weekly', 'label': 'Weekly', 'badge': '-5%'},
      {'key': 'monthly', 'label': 'Monthly', 'badge': '-7%'},
      {'key': 'yearly', 'label': 'Yearly', 'badge': '-10%'},
    ];

    return Row(
      children: periods.map((p) {
        final key = p['key']!;
        final selected = _selectedPeriod == key;
        final badge = p['badge'];

        return Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _selectedPeriod = key),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
              decoration: BoxDecoration(
                gradient: selected
                    ? const LinearGradient(
                        colors: [Color(0xFF7C3AED), Color(0xFFEC4899)],
                      )
                    : null,
                color: selected ? null : const Color(0xFF171522),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected
                      ? const Color(0xFFF472B6)
                      : Colors.white.withValues(alpha: 0.1),
                ),
              ),
              child: Column(
                children: [
                  Text(
                    p['label']!,
                    style: TextStyle(
                      color: selected ? Colors.white : Colors.white70,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: badge != null
                          ? (selected
                                ? Colors.black26
                                : const Color(0xFF10B981).withValues(alpha: 0.2))
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badge ?? 'Base',
                      style: TextStyle(
                        color: badge != null
                            ? (selected
                                  ? Colors.white
                                  : const Color(0xFF34D399))
                            : Colors.white38,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildPackageCard(Map<String, dynamic> plan) {
    final String code = (plan['code'] ?? 'SILVER').toString().toUpperCase();
    final String name = (plan['name'] ?? code).toString();
    final String desc = (plan['description'] ?? '').toString();
    final Color accent = _tierAccentColor(code);
    final bool isCurrentPlan =
        (_mySubscription?['is_active'] == true) &&
        (_mySubscription?['plan_code']?.toString().toUpperCase() == code);

    final quote = _getPeriodQuote(plan, _selectedPeriod, _selectedCurrency);
    final String formattedPrice =
        quote?['formatted_amount']?.toString() ??
        '$_selectedCurrency ${plan['price']}';
    final String? formattedUndiscounted =
        quote?['formatted_undiscounted']?.toString();
    final String? formattedSavings = quote?['formatted_savings']?.toString();
    final double discPct =
        ((quote?['discount_percent'] as num?) ?? 0.0).toDouble();
    final dailyUgxNum = num.tryParse('${plan['daily_base_price_ugx'] ?? 0}') ?? 0;
    final String dailyBase = _selectedCurrency == 'UGX'
        ? '${_formatUgxAmount(dailyUgxNum)}/day'
        : '\$${plan['daily_base_price_usd']}/day';

    final Map<String, dynamic> ent = (plan['entitlements'] is Map)
        ? Map<String, dynamic>.from(plan['entitlements'] as Map)
        : <String, dynamic>{};
    final bool isFreePlan =
        code == 'FREE' ||
        (dailyUgxNum == 0 && (num.tryParse('${plan['daily_base_price_usd'] ?? 0}') ?? 0) == 0);
    final int maxProfilesCount = (ent['max_profiles'] as num?)?.toInt() ?? 1;
    final bool isFamilyOrMultiProfile =
        code == 'FAMILY' || ent['can_manage_household_profiles'] == true || maxProfilesCount >= 5;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF151320),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isCurrentPlan
              ? const Color(0xFF10B981)
              : (code == 'GOLD'
                    ? accent.withValues(alpha: 0.7)
                    : Colors.white.withValues(alpha: 0.12)),
          width: isCurrentPlan || code == 'GOLD' ? 1.8 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: accent),
                    ),
                    child: Text(
                      code,
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '$name Plan',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              if (isCurrentPlan)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'CURRENT',
                    style: TextStyle(
                      color: Color(0xFF34D399),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
              else if (isFamilyOrMultiProfile)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'HOUSEHOLD · $maxProfilesCount PROFILES',
                    style: const TextStyle(
                      color: Color(0xFF34D399),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
              else if (code == 'GOLD')
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'MOST POPULAR',
                    style: TextStyle(
                      color: Color(0xFFFBBF24),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            desc,
            style: const TextStyle(color: Colors.white60, fontSize: 13),
          ),
          const SizedBox(height: 16),

          // Price Display Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formattedPrice,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '/ $_selectedPeriod',
                  style: const TextStyle(color: Colors.white60, fontSize: 14),
                ),
              ),
              const Spacer(),
              Text(
                'Base: $dailyBase',
                style: const TextStyle(color: Colors.white38, fontSize: 11),
              ),
            ],
          ),

          if (discPct > 0 && formattedUndiscounted != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  formattedUndiscounted,
                  style: const TextStyle(
                    color: Colors.white38,
                    fontSize: 12,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Save $formattedSavings (${discPct.toStringAsFixed(0)}% off)',
                  style: const TextStyle(
                    color: Color(0xFF34D399),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 16),
          const Divider(color: Colors.white12),
          const SizedBox(height: 12),

          // Dynamic Package Entitlements from Backend
          _buildEntitlementRow(
            Icons.high_quality_outlined,
            'Max Stream Quality: ${ent['max_stream_quality'] ?? plan['max_quality'] ?? '720p'}',
            true,
          ),
          _buildEntitlementRow(
            Icons.tv_outlined,
            'Concurrent Streams: ${ent['max_concurrent_streams'] ?? plan['max_screens'] ?? 1} screen(s)',
            true,
          ),
          _buildEntitlementRow(
            Icons.devices_outlined,
            'Registered Devices: up to ${ent['max_registered_devices'] ?? 2} devices',
            true,
          ),
          _buildEntitlementRow(
            Icons.download_outlined,
            ent['can_download'] == true
                ? 'Offline Downloads: up to ${ent['max_active_downloads']} titles (${ent['max_download_quality']})'
                : 'Offline Downloads: Disabled',
            ent['can_download'] == true,
          ),
          _buildEntitlementRow(
            Icons.people_outline,
            'User Profiles: ${ent['max_profiles'] ?? 1} profile(s)',
            true,
          ),
          _buildEntitlementRow(
            Icons.movie_filter_outlined,
            ent['can_watch_premium_movies'] == true
                ? 'Standard & Premium Movies + Series'
                : (ent['can_watch_standard_movies'] == true
                    ? 'Standard Movies & TV Series'
                    : 'Limited Catalog Access'),
            true,
          ),
          _buildEntitlementRow(
            Icons.campaign_outlined,
            ent['ads_enabled'] == true
                ? 'Ad-Supported Viewing'
                : 'Ad-Free Uninterrupted Streaming',
            ent['ads_enabled'] != true,
          ),
          _buildEntitlementRow(
            Icons.sports_soccer_outlined,
            ent['can_watch_premium_sports'] == true
                ? 'Full Premium Live Sports'
                : 'Selected Live Sports',
            true,
          ),
          _buildEntitlementRow(
            Icons.psychology_outlined,
            ent['can_use_movie_dna'] == true
                ? 'Advanced AI & Movie DNA Recommendations'
                : 'Basic Content Recommendations',
            ent['can_use_movie_dna'] == true,
          ),

          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: isFreePlan ? null : () => _openCheckoutSheet(plan),
              style: ElevatedButton.styleFrom(
                backgroundColor: isFreePlan
                    ? const Color(0xFF1F2937)
                    : (isCurrentPlan ? const Color(0xFF374151) : accent),
                disabledBackgroundColor: const Color(0xFF1F2937),
                foregroundColor: Colors.white,
                disabledForegroundColor: Colors.white60,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                isFreePlan
                    ? 'Included Free Plan (No Payment Required)'
                    : (isCurrentPlan
                        ? 'Renew or Switch Billing Period ($name)'
                        : 'Choose $name ($formattedPrice)'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEntitlementRow(IconData icon, String label, bool enabled) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(
            enabled ? Icons.check_circle : Icons.remove_circle_outline,
            color: enabled ? const Color(0xFF10B981) : Colors.white24,
            size: 17,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: enabled ? Colors.white : Colors.white38,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveEntitlementsSection() {
    final ent = (_mySubscription?['entitlements'] is Map)
        ? Map<String, dynamic>.from(_mySubscription!['entitlements'] as Map)
        : <String, dynamic>{};
    if (ent.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF151320),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your Active Account Entitlements',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          _buildFeatureItem(
            Icons.high_quality,
            'Maximum Stream Resolution: ${ent['max_stream_quality'] ?? '720p'}',
          ),
          _buildFeatureItem(
            Icons.download_done,
            ent['can_download'] == true
                ? 'Up to ${ent['max_active_downloads']} Offline Downloads (${ent['max_download_quality']})'
                : 'Offline Downloads not enabled on current tier',
          ),
          _buildFeatureItem(
            Icons.devices,
            'Watch on ${ent['max_concurrent_streams'] ?? 1} screen(s) at once across ${ent['max_registered_devices'] ?? 2} registered devices',
          ),
          _buildFeatureItem(
            Icons.support_agent,
            'Customer Support Priority: ${(ent['support_priority'] ?? 'standard').toString().toUpperCase()}',
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureItem(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF7C3AED).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: const Color(0xFFA78BFA), size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  // ── 10-Step Subscription Checkout Sheet ──────────────────────────────────

  void _openCheckoutSheet(Map<String, dynamic> plan) {
    final sub = _mySubscription;
    final st = (sub?['status'] ?? '').toString().toLowerCase();
    final hasActivePaidSub = sub != null &&
        sub['id'] != null &&
        (st == 'active' || st == 'trialing' || st == 'grace_period');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF12101B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _SubscriptionCheckoutSheet(
        plan: plan,
        initialPeriod: _selectedPeriod,
        initialCurrency: _selectedCurrency,
        paymentMethods: _paymentMethods,
        hasActivePaidSubscription: hasActivePaidSub,
        onCompleted: () {
          Navigator.of(ctx).pop();
          _loadData();
        },
      ),
    );
  }

  // ── Manage Billing Dashboard Sheet ───────────────────────────────────────

  void _openManageBillingSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF12101B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _ManageBillingSheet(
        subscription: _mySubscription,
        plans: _plans,
        currency: _selectedCurrency,
        onUpdated: _loadData,
      ),
    );
  }

  Future<void> _promptCancelSubscription() async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1726),
        title: const Text(
          'Cancel Auto-Renewal?',
          style: TextStyle(color: Colors.white),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your subscription benefits will remain active until the end of your current paid billing period. You will not be charged again unless you reactivate.',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Reason for cancelling (optional)',
                labelStyle: const TextStyle(color: Colors.white54),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.06),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep Plan'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Confirm Cancellation'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      final api = BackendApiService.instance;
      final res = await api.cancelSubscription(
        reason: reasonCtrl.text.trim().isEmpty
            ? 'User cancelled auto-renewal from app'
            : reasonCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['message']?.toString() ?? 'Auto-renewal cancelled.',
          ),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cancellation failed: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _handleReactivateSubscription() async {
    try {
      final api = BackendApiService.instance;
      final res = await api.reactivateSubscription();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['message']?.toString() ?? 'Subscription reactivated!',
          ),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Reactivation failed: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }
}

// ============================================================================
// 10-STEP SUBSCRIPTION CHECKOUT MODAL
// ============================================================================

class _SubscriptionCheckoutSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> plan;
  final String initialPeriod;
  final String initialCurrency;
  final List<Map<String, dynamic>> paymentMethods;
  final bool hasActivePaidSubscription;
  final VoidCallback onCompleted;

  const _SubscriptionCheckoutSheet({
    required this.plan,
    required this.initialPeriod,
    required this.initialCurrency,
    required this.paymentMethods,
    this.hasActivePaidSubscription = false,
    required this.onCompleted,
  });

  @override
  ConsumerState<_SubscriptionCheckoutSheet> createState() =>
      _SubscriptionCheckoutSheetState();
}

class _SubscriptionCheckoutSheetState
    extends ConsumerState<_SubscriptionCheckoutSheet>
    with WidgetsBindingObserver {
  late String _period;
  late String _currency;
  String _selectedMethod = 'mtn_momo';
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _promoCtrl = TextEditingController();

  bool _isQuoting = false;
  bool _isSubmitting = false;
  bool _isVerifying = false;
  String? _errorMsg;
  Map<String, dynamic>? _serverQuote;
  Map<String, dynamic>? _pendingTransaction;
  Timer? _autoPollTimer;
  int _autoPollAttempts = 0;
  late String _idempotencyKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _period = widget.initialPeriod;
    _currency = widget.initialCurrency;
    _idempotencyKey =
        'vmf_${widget.plan['code'] ?? 'plan'}_${DateTime.now().millisecondsSinceEpoch}';
    if (_currency == 'USD') {
      _selectedMethod = 'visa';
    }
    _refreshQuote();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _pendingTransaction != null &&
        !_isVerifying) {
      _verifyPendingTransaction(silent: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoPollTimer?.cancel();
    _phoneCtrl.dispose();
    _promoCtrl.dispose();
    super.dispose();
  }

  String? _validateUgandaMobileMoney(String rawPhone, String method) {
    final digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    String local;
    if (digits.startsWith('256') && digits.length == 12) {
      local = '0${digits.substring(3)}';
    } else if (digits.startsWith('0') && digits.length == 10) {
      local = digits;
    } else if (digits.length == 9 && digits.startsWith('7')) {
      local = '0$digits';
    } else {
      return 'Enter a valid 10-digit Uganda phone number (e.g. 0772123456 or +256772123456).';
    }
    final prefix3 = local.substring(0, 3);
    const mtnPrefixes = {'077', '078', '076', '039'};
    const airtelPrefixes = {'070', '075', '074', '020'};
    if (method == 'mtn_momo' && airtelPrefixes.contains(prefix3)) {
      return 'That looks like an Airtel number ($prefix3...). Switch payment method to Airtel Money or enter an MTN number.';
    }
    if (method == 'airtel_money' && mtnPrefixes.contains(prefix3)) {
      return 'That looks like an MTN number ($prefix3...). Switch payment method to MTN Mobile Money or enter an Airtel number.';
    }
    return null;
  }

  void _startAutoPolling() {
    _autoPollTimer?.cancel();
    _autoPollAttempts = 0;
    _autoPollTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (!mounted || _pendingTransaction == null || _autoPollAttempts >= 15) {
        timer.cancel();
        return;
      }
      _autoPollAttempts++;
      if (!_isVerifying) {
        _verifyPendingTransaction(silent: true);
      }
    });
  }

  Future<void> _refreshQuote() async {
    setState(() {
      _isQuoting = true;
      _errorMsg = null;
    });
    try {
      final api = BackendApiService.instance;
      final quote = await api.calculateCheckoutQuote(
        planCode: (widget.plan['code'] ?? 'SILVER').toString(),
        billingPeriod: _period,
        currency: _currency,
        promoCode: _promoCtrl.text.trim().isEmpty
            ? null
            : _promoCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _serverQuote = quote;
        _isQuoting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isQuoting = false;
        _errorMsg = _extractFriendlyApiError(e);
      });
    }
  }

  Future<void> _submitCheckout() async {
    final requiresPhone =
        _selectedMethod == 'mtn_momo' || _selectedMethod == 'airtel_money';
    if (requiresPhone) {
      final phoneErr = _validateUgandaMobileMoney(
        _phoneCtrl.text.trim(),
        _selectedMethod,
      );
      if (phoneErr != null) {
        setState(() => _errorMsg = phoneErr);
        return;
      }
    }

    setState(() {
      _isSubmitting = true;
      _errorMsg = null;
    });

    try {
      final api = BackendApiService.instance;
      final planCode = (widget.plan['code'] ?? 'SILVER').toString();
      final Map<String, dynamic> res = widget.hasActivePaidSubscription
          ? await api.changeSubscriptionPlan(
              targetPlanCode: planCode,
              targetBillingPeriod: _period,
              currency: _currency,
              paymentMethod: _selectedMethod,
              phoneNumber: requiresPhone ? _phoneCtrl.text.trim() : null,
            )
          : await api.initiateSubscriptionCheckout(
              planCode: planCode,
              billingPeriod: _period,
              currency: _currency,
              paymentMethod: _selectedMethod,
              phoneNumber: requiresPhone ? _phoneCtrl.text.trim() : null,
              promoCode: _promoCtrl.text.trim().isEmpty
                  ? null
                  : _promoCtrl.text.trim(),
              idempotencyKey: _idempotencyKey,
            );

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _pendingTransaction = res;
      });

      if (res['status'] == 'completed' || res['status'] == 'scheduled') {
        _autoPollTimer?.cancel();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res['customer_message']?.toString() ??
                  res['message']?.toString() ??
                  'Subscription updated!',
            ),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
        widget.onCompleted();
        return;
      }

      if (res['tx_ref'] != null && res['provider_configured'] != false) {
        _startAutoPolling();
      }

      final checkoutUrl = res['checkout_url']?.toString();
      if (checkoutUrl != null && checkoutUrl.startsWith('http')) {
        final uri = Uri.tryParse(checkoutUrl);
        if (uri != null) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMsg = _extractFriendlyApiError(e);
      });
    }
  }

  Future<void> _verifyPendingTransaction({bool silent = false}) async {
    final txRef = _pendingTransaction?['tx_ref']?.toString();
    if (txRef == null || txRef.isEmpty) return;

    if (!silent) {
      setState(() {
        _isVerifying = true;
        _errorMsg = null;
      });
    } else {
      _isVerifying = true;
    }

    try {
      final api = BackendApiService.instance;
      final res = await api.verifyPaymentStatus(txRef);
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
      });

      if (res['status'] == 'completed' || res['verified'] == true) {
        _autoPollTimer?.cancel();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payment verified! Your subscription is now active.'),
            backgroundColor: Color(0xFF10B981),
          ),
        );
        widget.onCompleted();
      } else if (!silent) {
        setState(() {
          _errorMsg =
              'Payment $txRef is still ${res['status'] ?? 'pending'}. Complete authorization on your phone or payment page, then tap Verify again.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
        if (!silent) {
          _errorMsg = _extractFriendlyApiError(e);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final planName = widget.plan['name'] ?? widget.plan['code'] ?? 'Package';
    final quote = _serverQuote;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Checkout • $planName Plan',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white54),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Currency & Billing Period Selectors inside Checkout
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _period,
                    dropdownColor: const Color(0xFF1E1B2E),
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Billing Period',
                      labelStyle: const TextStyle(color: Colors.white60),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.06),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'daily', child: Text('Daily')),
                      DropdownMenuItem(
                        value: 'weekly',
                        child: Text('Weekly (-5%)'),
                      ),
                      DropdownMenuItem(
                        value: 'monthly',
                        child: Text('Monthly (-7%)'),
                      ),
                      DropdownMenuItem(
                        value: 'yearly',
                        child: Text('Yearly (-10%)'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _period = v);
                      _refreshQuote();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _currency,
                    dropdownColor: const Color(0xFF1E1B2E),
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Currency',
                      labelStyle: const TextStyle(color: Colors.white60),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.06),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'UGX',
                        child: Text('UGX (Shilling)'),
                      ),
                      DropdownMenuItem(
                        value: 'USD',
                        child: Text('USD (US Dollar)'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() {
                        _currency = v;
                        if (_currency == 'USD' &&
                            (_selectedMethod == 'mtn_momo' ||
                                _selectedMethod == 'airtel_money')) {
                          _selectedMethod = 'visa';
                        } else if (_currency == 'UGX' &&
                            (_selectedMethod == 'apple_pay' ||
                                _selectedMethod == 'google_pay' ||
                                _selectedMethod == 'international_card')) {
                          _selectedMethod = 'mtn_momo';
                        }
                      });
                      _refreshQuote();
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Promo Code Field
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _promoCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Promo / Coupon Code (e.g. WELCOME10)',
                      labelStyle: const TextStyle(
                        color: Colors.white54,
                        fontSize: 13,
                      ),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.06),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: _isQuoting ? null : _refreshQuote,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Apply'),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Payment Method Selection
            const Text(
              'Select Payment Method',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 8),
            ...[
              {
                'id': 'mtn_momo',
                'name': 'MTN Mobile Money · Uganda & East Africa',
                'currencies': ['UGX'],
                'icon': Icons.phone_android,
              },
              {
                'id': 'airtel_money',
                'name': 'Airtel Money · Uganda & East Africa',
                'currencies': ['UGX'],
                'icon': Icons.smartphone,
              },
              {
                'id': 'visa',
                'name': 'Visa Card · 3D Secure (Local & International)',
                'currencies': ['UGX', 'USD'],
                'icon': Icons.credit_card,
              },
              {
                'id': 'mastercard',
                'name': 'Mastercard · 3D Secure (Local & International)',
                'currencies': ['UGX', 'USD'],
                'icon': Icons.credit_card,
              },
              {
                'id': 'pesapal',
                'name': 'Pesapal API 3.0 · East Africa MoMo & Cards',
                'currencies': ['UGX', 'USD'],
                'icon': Icons.account_balance_wallet,
              },
              {
                'id': 'apple_pay',
                'name': 'Apple Pay · International (USD)',
                'currencies': ['USD'],
                'icon': Icons.phone_iphone,
              },
              {
                'id': 'google_pay',
                'name': 'Google Pay · International (USD)',
                'currencies': ['USD'],
                'icon': Icons.wallet,
              },
              {
                'id': 'international_card',
                'name': 'International Cards & Wallets (Amex / Global)',
                'currencies': ['USD'],
                'icon': Icons.public,
              },
            ].map((m) {
              final id = m['id'] as String;
              final supported = (m['currencies'] as List<String>).contains(
                _currency,
              );
              final isSelected = _selectedMethod == id;

              return GestureDetector(
                onTap: supported
                    ? () => setState(() => _selectedMethod = id)
                    : null,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF7C3AED).withValues(alpha: 0.2)
                        : Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? const Color(0xFFA78BFA)
                          : Colors.white12,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        m['icon'] as IconData,
                        color: supported ? Colors.white : Colors.white24,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          supported
                              ? (m['name'] as String)
                              : '${m['name']} (UGX only)',
                          style: TextStyle(
                            color: supported ? Colors.white : Colors.white38,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      if (isSelected)
                        const Icon(
                          Icons.radio_button_checked,
                          color: Color(0xFFEC4899),
                          size: 18,
                        )
                      else
                        const Icon(
                          Icons.radio_button_off,
                          color: Colors.white24,
                          size: 18,
                        ),
                    ],
                  ),
                ),
              );
            }),

            if (_selectedMethod == 'mtn_momo' ||
                _selectedMethod == 'airtel_money') ...[
              const SizedBox(height: 8),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Uganda Mobile Money Number (e.g. 0772123456)',
                  labelStyle: const TextStyle(color: Colors.white60),
                  prefixIcon: const Icon(Icons.phone, color: Colors.white54),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.06),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 16),

            // Price Breakdown Box
            if (quote != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  children: [
                    _buildSummaryRow(
                      'Plan & Billing Period',
                      '${quote['plan_name']} (${quote['billing_period'].toString().toUpperCase()})',
                    ),
                    _buildSummaryRow(
                      'Subtotal (${quote['period_days']} days)',
                      quote['formatted_subtotal']?.toString() ?? '',
                    ),
                    if (quote['promo_applied'] == true)
                      _buildSummaryRow(
                        'Promo Discount (${quote['promo_code']})',
                        '-${quote['formatted_promo_discount']}',
                        valueColor: const Color(0xFF34D399),
                      ),
                    const Divider(color: Colors.white12),
                    _buildSummaryRow(
                      'Total Settlement Due ($_currency)',
                      quote['formatted_total']?.toString() ?? '',
                      isBold: true,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Renewal Price Disclosure: Renews at ${quote['formatted_renewal_amount']} on ${_period.toLowerCase()} cycle unless cancelled.',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),

            if (_errorMsg != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorMsg!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13),
              ),
            ],

            if (_pendingTransaction != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFA78BFA)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Payment Initialized • Ref: ${_pendingTransaction!['tx_ref']}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _pendingTransaction!['customer_message']?.toString() ??
                          'Complete payment authorization, then verify status below.',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isVerifying
                            ? null
                            : _verifyPendingTransaction,
                        icon: const Icon(Icons.verified_outlined, size: 18),
                        label: Text(
                          _isVerifying
                              ? 'Verifying with Gateway...'
                              : 'Verify Payment Status',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _submitCheckout,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEC4899),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  _isSubmitting
                      ? 'Initializing Secure Payment...'
                      : 'Confirm & Pay ${quote?['formatted_total'] ?? ''}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow(
    String label,
    String value, {
    bool isBold = false,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: isBold ? Colors.white : Colors.white70,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              fontSize: isBold ? 14 : 13,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? Colors.white,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              fontSize: isBold ? 15 : 13,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// MANAGE BILLING DASHBOARD SHEET (HISTORY, INVOICES, REFUNDS, DEVICES)
// ============================================================================

class _ManageBillingSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic>? subscription;
  final List<Map<String, dynamic>> plans;
  final String currency;
  final VoidCallback onUpdated;

  const _ManageBillingSheet({
    required this.subscription,
    required this.plans,
    required this.currency,
    required this.onUpdated,
  });

  @override
  ConsumerState<_ManageBillingSheet> createState() =>
      _ManageBillingSheetState();
}

class _ManageBillingSheetState extends ConsumerState<_ManageBillingSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _loading = true;
  List<Map<String, dynamic>> _transactions = [];
  List<Map<String, dynamic>> _invoices = [];
  List<Map<String, dynamic>> _paymentMethods = [];
  List<Map<String, dynamic>> _refunds = [];
  Map<String, dynamic> _devicesData = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadBillingPortalData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadBillingPortalData() async {
    setState(() => _loading = true);
    try {
      final api = BackendApiService.instance;
      final results = await Future.wait<dynamic>([
        api.getBillingHistory(),
        api.getMyInvoices(),
        api.getSavedPaymentMethods(),
        api.getMyRefundRequests(),
        api.getMyRegisteredDevices(),
      ]);
      if (!mounted) return;
      setState(() {
        _transactions = results[0] as List<Map<String, dynamic>>;
        _invoices = results[1] as List<Map<String, dynamic>>;
        _paymentMethods = results[2] as List<Map<String, dynamic>>;
        _refunds = results[3] as List<Map<String, dynamic>>;
        _devicesData = results[4] as Map<String, dynamic>;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _promptRefundRequest(Map<String, dynamic> tx) async {
    final reasonCtrl = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1726),
        title: const Text(
          'Request Payment Refund',
          style: TextStyle(color: Colors.white),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Transaction: ${tx['tx_ref']} (${tx['formatted_amount'] ?? '${tx['currency']} ${tx['amount']}'} )',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Explain why you are requesting a refund',
                labelStyle: const TextStyle(color: Colors.white54),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.06),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF7C3AED),
            ),
            child: const Text('Submit Request'),
          ),
        ],
      ),
    );

    if (submitted != true || reasonCtrl.text.trim().length < 5) return;
    try {
      final api = BackendApiService.instance;
      await api.requestPaymentRefund(
        paymentTransactionId: (tx['id'] as num).toInt(),
        reason: reasonCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Refund request submitted for admin review.'),
          backgroundColor: Color(0xFF10B981),
        ),
      );
      await _loadBillingPortalData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Refund request failed: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.82,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Manage Billing & Entitlements',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white54),
                ),
              ],
            ),
          ),
          TabBar(
            controller: _tabController,
            isScrollable: true,
            indicatorColor: const Color(0xFFEC4899),
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white54,
            tabs: const [
              Tab(text: 'Billing History'),
              Tab(text: 'Invoices & Receipts'),
              Tab(text: 'Methods & Refunds'),
              Tab(text: 'Registered Devices'),
            ],
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildTransactionsTab(),
                      _buildInvoicesTab(),
                      _buildMethodsAndRefundsTab(),
                      _buildDevicesTab(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionsTab() {
    if (_transactions.isEmpty) {
      return const Center(
        child: Text(
          'No payment transactions recorded yet.',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _transactions.length,
      itemBuilder: (ctx, i) {
        final tx = _transactions[i];
        final status = (tx['status'] ?? 'pending').toString();
        final isCompleted = status == 'completed';
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${tx['plan_code'] ?? 'SILVER'} (${tx['billing_period'] ?? 'monthly'})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    tx['formatted_amount']?.toString() ??
                        '${tx['currency']} ${tx['amount']}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Ref: ${tx['tx_ref'] ?? tx['id']} • Method: ${tx['payment_method_type'] ?? tx['provider']}',
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isCompleted
                          ? const Color(0xFF10B981).withValues(alpha: 0.2)
                          : Colors.amber.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      status.toUpperCase(),
                      style: TextStyle(
                        color: isCompleted
                            ? const Color(0xFF34D399)
                            : Colors.amber,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (isCompleted && tx['id'] != null)
                    TextButton(
                      onPressed: () => _promptRefundRequest(tx),
                      child: const Text(
                        'Request Refund',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInvoicesTab() {
    if (_invoices.isEmpty) {
      return const Center(
        child: Text(
          'No paid invoices or receipts yet.',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _invoices.length,
      itemBuilder: (ctx, i) {
        final inv = _invoices[i];
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(
              Icons.receipt_long,
              color: Color(0xFFA78BFA),
              size: 28,
            ),
            title: Text(
              '${inv['invoice_number']} • ${inv['plan_name'] ?? inv['plan_code']}',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            subtitle: Text(
              'Status: ${(inv['status'] ?? 'paid').toString().toUpperCase()} • Ref: ${inv['tx_ref'] ?? ''}',
              style: const TextStyle(color: Colors.white60, fontSize: 12),
            ),
            trailing: Text(
              inv['formatted_total']?.toString() ??
                  '${inv['currency']} ${inv['total_amount']}',
              style: const TextStyle(
                color: Color(0xFF34D399),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMethodsAndRefundsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Saved Payment Methods',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 8),
        if (_paymentMethods.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No saved payment methods yet. Methods used during checkout appear here.',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
          )
        else
          ..._paymentMethods.map(
            (m) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    m['label']?.toString() ?? m['masked_identifier'].toString(),
                    style: const TextStyle(color: Colors.white),
                  ),
                  IconButton(
                    onPressed: () async {
                      final api = BackendApiService.instance;
                      await api.removeSavedPaymentMethod((m['id'] as num).toInt());
                      await _loadBillingPortalData();
                    },
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Colors.redAccent,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 20),
        const Text(
          'Refund Requests',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 8),
        if (_refunds.isEmpty)
          const Text(
            'No refund requests submitted.',
            style: TextStyle(color: Colors.white54, fontSize: 13),
          )
        else
          ..._refunds.map(
            (r) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${r['formatted_amount'] ?? r['amount']} • Status: ${(r['status'] ?? 'requested').toString().toUpperCase()}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Reason: ${r['reason']}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDevicesTab() {
    final devices = (_devicesData['devices'] as List?) ?? [];
    final maxDevices = _devicesData['max_registered_devices'] ?? 2;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Active Registered Devices (${devices.length} / $maxDevices)',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Remove old devices to free up slots on your current subscription tier.',
          style: TextStyle(color: Colors.white54, fontSize: 12),
        ),
        const SizedBox(height: 12),
        if (devices.isEmpty)
          const Text(
            'No registered playback devices recorded yet.',
            style: TextStyle(color: Colors.white54),
          )
        else
          ...devices.map((raw) {
            final d = Map<String, dynamic>.from(raw as Map);
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.phone_android, color: Color(0xFFA78BFA)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d['device_name']?.toString() ?? 'Device',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${d['platform']} • IP: ${d['last_ip'] ?? 'N/A'}',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () async {
                      final api = BackendApiService.instance;
                      await api.removeRegisteredDevice(d['id'].toString());
                      await _loadBillingPortalData();
                      widget.onUpdated();
                    },
                    icon: const Icon(
                      Icons.logout,
                      color: Colors.redAccent,
                      size: 20,
                    ),
                    tooltip: 'Remove Device',
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}

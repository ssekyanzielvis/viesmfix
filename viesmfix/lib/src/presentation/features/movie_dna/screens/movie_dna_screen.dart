import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/navigation/content_navigator.dart';
import '../../../../domain/entities/movie_dna_entity.dart';
import '../../../../services/api/backend_api_service.dart';
import '../widgets/contextual_vies_ai_sheet.dart';

/// ViesMFlix AI Hub — Intelligent Entertainment, Discovery & Content Knowledge Ecosystem
class MovieDNAScreen extends ConsumerStatefulWidget {
  final int initialTab;
  final String? initialDiscoverTool;
  final String? initialQuery;

  const MovieDNAScreen({
    super.key,
    this.initialTab = 0,
    this.initialDiscoverTool,
    this.initialQuery,
  });

  @override
  ConsumerState<MovieDNAScreen> createState() => _MovieDNAScreenState();
}

class _MovieDNAScreenState extends ConsumerState<MovieDNAScreen>
    with SingleTickerProviderStateMixin {
  final BackendApiService _api = BackendApiService.instance;
  late TabController _tabController;

  // Core data state
  bool _loading = true;
  Map<String, dynamic> _dnaProfile = {};
  List<Map<String, dynamic>> _recommendations = [];
  List<Map<String, dynamic>> _tasteHistory = [];
  List<Map<String, dynamic>> _friends = [];
  List<Map<String, dynamic>> _collaborativeWatchlists = [];

  // Ask Vies AI Conversational state
  final TextEditingController _chatController = TextEditingController();
  final List<Map<String, dynamic>> _chatMessages = [];
  String? _conversationId;
  String _spoilerMode = 'spoiler_free';
  String _language = 'en';
  bool _sendingChat = false;

  // Discover tools state
  String _activeDiscoverTool = 'smart_search'; // 'smart_search', 'movie_finder', 'mood_time', 'watch_planner', 'deep_dive', 'resources', 'learning', 'trivia'
  final TextEditingController _smartSearchController = TextEditingController();
  final TextEditingController _movieFinderController = TextEditingController();
  final TextEditingController _resourceTopicController =
      TextEditingController(text: 'Oppenheimer');
  final TextEditingController _inviteController = TextEditingController();
  String _selectedMood = 'Mind-Bending';
  int _selectedTimeBudget = 120;
  bool _discoverLoading = false;
  List<Map<String, dynamic>> _smartSearchResults = [];
  List<Map<String, dynamic>> _moodDiscoveryResults = [];
  Map<String, dynamic>? _movieFinderResult;
  Map<String, dynamic>? _watchPlanResult;
  Map<String, dynamic>? _resourcesResult;
  Map<String, dynamic>? _learningGuideResult;
  Map<String, dynamic>? _triviaResult;
  final Map<int, int> _triviaSelectedAnswers = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 5,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 4),
    );
    if (widget.initialDiscoverTool != null) {
      _activeDiscoverTool = widget.initialDiscoverTool!;
    }
    if (widget.initialQuery != null && widget.initialQuery!.trim().isNotEmpty) {
      _smartSearchController.text = widget.initialQuery!.trim();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _runSmartSearch(widget.initialQuery!.trim());
      });
    }
    _loadEcosystemData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _chatController.dispose();
    _smartSearchController.dispose();
    _movieFinderController.dispose();
    _resourceTopicController.dispose();
    _inviteController.dispose();
    super.dispose();
  }

  Future<void> _runSmartSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    if (!mounted) return;
    setState(() => _discoverLoading = true);
    try {
      final res = await _api.runViesAiSmartSearch(trimmed);
      if (mounted) {
        setState(() {
          _smartSearchResults = ((res['results'] as List?) ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        });
      }
    } finally {
      if (mounted) setState(() => _discoverLoading = false);
    }
  }

  Future<void> _runMoodDiscovery() async {
    if (!mounted) return;
    setState(() => _discoverLoading = true);
    try {
      final res = await _api.discoverByMoodAndTime(
        mood: _selectedMood,
        maxDurationMinutes: _selectedTimeBudget,
      );
      if (mounted) {
        final list = ((res['results'] ?? res['recommendations']) as List?) ?? [];
        setState(() {
          _moodDiscoveryResults = list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        });
      }
    } finally {
      if (mounted) setState(() => _discoverLoading = false);
    }
  }

  Future<void> _loadEcosystemData({bool forceRecalculate = false}) async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _api.getViesAiMovieDna(forceRecalculate: forceRecalculate),
        _api.getViesAiFriendCompatibility(),
      ]);
      final dnaBundle = results[0];
      final friendsBundle = results[1];

      if (!mounted) return;
      setState(() {
        _dnaProfile = Map<String, dynamic>.from(
          (dnaBundle['profile'] as Map?) ?? {},
        );
        _recommendations = ((dnaBundle['recommendations'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _tasteHistory = ((dnaBundle['taste_history'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _friends = ((friendsBundle['friends'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _collaborativeWatchlists =
            ((friendsBundle['collaborative_watchlists'] as List?) ?? [])
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
        _smartSearchResults = List<Map<String, dynamic>>.from(_recommendations);
        if (_chatMessages.isEmpty) {
          final pType = _dnaProfile['personality_type'] ?? 'The Explorer';
          _chatMessages.add({
            'role': 'assistant',
            'content':
                'Welcome to **Vies AI Hub**! Your Movie DNA is currently calibrated as **$pType** (${_dnaProfile['confidence_percentage'] ?? 76}% confidence). Ask me to find any movie, explain historical or scientific accuracy, analyze live sports, or build a personalized Watch Plan.',
            'cards': _recommendations
                .take(3)
                .map((it) => {'card_type': 'catalog_item', 'data': it})
                .toList(),
          });
        }
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendChat([String? presetMessage]) async {
    final text = (presetMessage ?? _chatController.text).trim();
    if (text.isEmpty || _sendingChat) return;
    if (presetMessage == null) _chatController.clear();

    setState(() {
      _sendingChat = true;
      _chatMessages.add({'role': 'user', 'content': text, 'cards': const []});
    });

    try {
      final res = await _api.sendViesAiChatMessage(
        message: text,
        conversationId: _conversationId,
        spoilerMode: _spoilerMode,
        language: _language,
      );
      if (!mounted) return;
      setState(() {
        _conversationId = res['conversation_id']?.toString();
        _chatMessages.add({
          'role': 'assistant',
          'content': res['reply']?.toString() ?? '',
          'cards': (res['cards'] as List?) ?? const [],
          'spoiler_mode': _spoilerMode,
        });
      });
    } finally {
      if (mounted) setState(() => _sendingChat = false);
    }
  }

  void _showShareDnaModal() {
    final pType = _dnaProfile['personality_type']?.toString() ?? 'The Explorer';
    final secondary =
        _dnaProfile['secondary_archetype']?.toString() ?? 'The Thinker';
    final conf = _dnaProfile['confidence_percentage'] ?? 76;
    final domGenres = ((_dnaProfile['dominant_genres'] as List?) ??
            ['Science Fiction', 'Action', 'Adventure'])
        .join(', ');
    final shareSummary =
        '🎬 My ViesMFlix Movie DNA: $pType (with $secondary traits • $conf% confidence)!\nTop Genres: $domGenres.\nCompare your Movie DNA with mine on ViesMFlix!';

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF121521),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.share, color: Color(0xFF818CF8)),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Share Your Movie DNA Profile',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white54),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF312E81), Color(0xFF1E1B4B)],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF6366F1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pType,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Secondary Archetype: $secondary • $conf% Confidence',
                    style: const TextStyle(color: Color(0xFFA5B4FC), fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Top Genres: $domGenres',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6366F1),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('Copy Movie DNA Card Summary'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: shareSummary));
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Movie DNA summary copied to clipboard!'),
                      ),
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCustomizeTasteModal() {
    final currentFavs = Set<String>.from(
      ((_dnaProfile['dominant_genres'] as List?) ??
              ['Science Fiction', 'Action', 'Adventure', 'Drama'])
          .map((e) => e.toString()),
    );
    bool shareCompat =
        (_dnaProfile['share_compatibility_enabled'] as bool?) ?? true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF121521),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.tune, color: Color(0xFF818CF8)),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Calibrate Movie DNA & Privacy',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white54),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const Text(
                'Select your favorite genres to calibrate your 14-dimension Movie DNA vector and 12-archetype classification.',
                style: TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final genre in BackendApiService.kCanonicalGenres)
                    FilterChip(
                      label: Text(
                        genre,
                        style: TextStyle(
                          fontSize: 12,
                          color: currentFavs.contains(genre)
                              ? Colors.white
                              : Colors.white70,
                        ),
                      ),
                      selected: currentFavs.contains(genre),
                      selectedColor: const Color(0xFF6366F1),
                      backgroundColor: const Color(0xFF1C2030),
                      checkmarkColor: Colors.white,
                      onSelected: (sel) {
                        setModalState(() {
                          if (sel) {
                            currentFavs.add(genre);
                          } else if (currentFavs.length > 1) {
                            currentFavs.remove(genre);
                          }
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: const Color(0xFF34D399),
                title: const Text(
                  'Allow Friend Compatibility Comparison',
                  style: TextStyle(color: Colors.white, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Let connected friends compare genre alignment with you.',
                  style: TextStyle(color: Colors.white54, fontSize: 11.5),
                ),
                value: shareCompat,
                onChanged: (v) => setModalState(() => shareCompat = v),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  TextButton.icon(
                    icon: const Icon(
                      Icons.restart_alt,
                      color: Colors.redAccent,
                      size: 18,
                    ),
                    label: const Text(
                      'Reset DNA',
                      style: TextStyle(color: Colors.redAccent, fontSize: 12.5),
                    ),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await _api.resetViesAiMovieDna(
                        optOutPersonalization: false,
                      );
                      await _loadEcosystemData(forceRecalculate: true);
                    },
                  ),
                  const Spacer(),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                    ),
                    icon: const Icon(Icons.auto_awesome, size: 16),
                    label: const Text('Save & Recalculate DNA'),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await _api.saveViesAiTastePreferences(
                        favoriteGenres: currentFavs.toList(),
                        shareCompatibilityEnabled: shareCompat,
                      );
                      await _loadEcosystemData(forceRecalculate: true);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openVerifiedExternalUrl(String? rawUrl) async {
    if (rawUrl == null || rawUrl.isEmpty) return;
    final uri = Uri.tryParse(rawUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0D14),
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E111A),
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6366F1), Color(0xFFA855F7)],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.auto_awesome, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'Vies AI Hub',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 19,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Calibrate Movie DNA & Privacy',
            icon: const Icon(Icons.tune, color: Colors.white70),
            onPressed: _showCustomizeTasteModal,
          ),
          IconButton(
            tooltip: 'Share Movie DNA',
            icon: const Icon(Icons.share, color: Colors.white70),
            onPressed: _showShareDnaModal,
          ),
          IconButton(
            tooltip: 'Recalculate Profile',
            icon: const Icon(Icons.refresh, color: Colors.white70),
            onPressed: () => _loadEcosystemData(forceRecalculate: true),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: const Color(0xFF818CF8),
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white54,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: const [
            Tab(icon: Icon(Icons.home_outlined, size: 18), text: 'AI Home'),
            Tab(icon: Icon(Icons.chat_bubble_outline, size: 18), text: 'Ask Vies AI'),
            Tab(icon: Icon(Icons.explore_outlined, size: 18), text: 'Discover & Tools'),
            Tab(icon: Icon(Icons.fingerprint, size: 18), text: 'Movie DNA'),
            Tab(icon: Icon(Icons.people_outline, size: 18), text: 'Friends & Group'),
          ],
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF6366F1)),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                _buildAiHomeTab(),
                _buildAskViesAiTab(),
                _buildDiscoverToolsTab(),
                _buildMovieDnaTab(),
                _buildFriendsCompatibilityTab(),
              ],
            ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TAB 1: AI HOME (EXECUTIVE OVERVIEW & QUICK LAUNCHERS)
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildAiHomeTab() {
    final pType = _dnaProfile['personality_type']?.toString() ?? 'The Explorer';
    final secondary =
        _dnaProfile['secondary_archetype']?.toString() ?? 'The Thinker';
    final tagline = _dnaProfile['personality_tagline']?.toString() ??
        'Drawn to diverse genres, cerebral sci-fi, and uncharted worlds.';
    final confPct = _dnaProfile['confidence_percentage'] ?? 76;
    final domGenres = ((_dnaProfile['dominant_genres'] as List?) ??
            ['Science Fiction', 'Action', 'Adventure'])
        .map((e) => e.toString())
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Hero Movie DNA Summary Banner
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF312E81), Color(0xFF1E1B4B), Color(0xFF0F172A)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF6366F1).withValues(alpha: 0.45),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF34D399).withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'BEHAVIORAL DNA • $confPct% CONFIDENCE',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF34D399),
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => _tabController.animateTo(3),
                    icon: const Icon(
                      Icons.radar,
                      color: Color(0xFFA5B4FC),
                      size: 15,
                    ),
                    label: const Text(
                      'Full Radar',
                      style: TextStyle(color: Color(0xFFA5B4FC), fontSize: 11.5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                pType,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Secondary Tendency: $secondary',
                style: const TextStyle(
                  color: Color(0xFFA5B4FC),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tagline,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final g in domGenres)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        g,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Quick Intelligent Action Grid
        const Text(
          'INTELLIGENT TOOLS & KNOWLEDGE MODULES',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.55,
          children: [
            _buildToolCard(
              icon: Icons.chat_bubble_outline,
              title: 'Ask Vies AI',
              subtitle: 'Multi-turn spoiler-safe chat',
              accent: const Color(0xFF6366F1),
              onTap: () => _tabController.animateTo(1),
            ),
            _buildToolCard(
              icon: Icons.help_outline,
              title: 'Forgot the Title?',
              subtitle: 'Find films from plot clues',
              accent: const Color(0xFFF59E0B),
              onTap: () {
                setState(() => _activeDiscoverTool = 'movie_finder');
                _tabController.animateTo(2);
              },
            ),
            _buildToolCard(
              icon: Icons.psychology_outlined,
              title: '5D Deep Dive',
              subtitle: 'Story, History, Science & Fact-Check',
              accent: const Color(0xFF10B981),
              onTap: () {
                setState(() => _activeDiscoverTool = 'deep_dive');
                _tabController.animateTo(2);
              },
            ),
            _buildToolCard(
              icon: Icons.menu_book_outlined,
              title: 'Verified Resources',
              subtitle: 'Wikipedia, OpenAlex & Books',
              accent: const Color(0xFF06B6D4),
              onTap: () {
                setState(() => _activeDiscoverTool = 'resources');
                _tabController.animateTo(2);
              },
            ),
            _buildToolCard(
              icon: Icons.calendar_month_outlined,
              title: 'AI Watch Planner',
              subtitle: 'Custom schedule by time & mood',
              accent: const Color(0xFFEC4899),
              onTap: () {
                setState(() => _activeDiscoverTool = 'watch_planner');
                _tabController.animateTo(2);
              },
            ),
            _buildToolCard(
              icon: Icons.school_outlined,
              title: 'Learning & Trivia',
              subtitle: 'Study guides & XP quizzes',
              accent: const Color(0xFFA855F7),
              onTap: () {
                setState(() => _activeDiscoverTool = 'learning');
                _tabController.animateTo(2);
              },
            ),
          ],
        ),
        const SizedBox(height: 22),

        // Explainable Personalized Recommendations
        Row(
          children: [
            const Expanded(
              child: Text(
                'EXPLAINABLE PICKS FOR YOUR DNA',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                setState(() => _activeDiscoverTool = 'mood_time');
                _tabController.animateTo(2);
              },
              child: const Text(
                'Filter by Mood & Time',
                style: TextStyle(color: Color(0xFF818CF8), fontSize: 12),
              ),
            ),
          ],
        ),
        for (final rec in _recommendations.take(5))
          _buildExplainableCatalogCard(rec),
      ],
    );
  }

  Widget _buildToolCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: const Color(0xFF151824),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: accent, size: 22),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExplainableCatalogCard(Map<String, dynamic> item) {
    final title = item['title']?.toString() ?? 'Title';
    final year = item['release_year']?.toString() ?? '';
    final badge = item['availability_badge']?.toString() ?? 'Catalog';
    final isPlayable = item['is_playable'] == true;
    final matchPct = item['match_percentage'] ?? 90;
    final explanation = item['explanation']?.toString() ??
        item['match_explanation']?.toString() ??
        'Matched with your Movie DNA profile.';
    final genres =
        ((item['genres'] as List?) ?? []).map((e) => e.toString()).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF151824),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isPlayable
                        ? const Color(0xFF10B981).withValues(alpha: 0.2)
                        : const Color(0xFFF59E0B).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    badge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isPlayable
                          ? const Color(0xFF34D399)
                          : const Color(0xFFFBBF24),
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$matchPct% DNA Match',
                  style: const TextStyle(
                    color: Color(0xFFA5B4FC),
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                year,
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (genres.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              genres.join(' • '),
              style: const TextStyle(color: Colors.white54, fontSize: 11.5),
            ),
          ],
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF1C2030),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.auto_awesome,
                  color: Color(0xFF818CF8),
                  size: 15,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    explanation,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (item['id'] != null) ...[
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isPlayable
                          ? const Color(0xFF10B981)
                          : const Color(0xFF6366F1),
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: Icon(
                      isPlayable ? Icons.play_arrow_rounded : Icons.info_outline,
                      size: 16,
                    ),
                    label: Text(
                      isPlayable ? 'Watch Now' : 'View Details',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                    onPressed: () => ContentNavigator.openMap(context, item),
                  ),
                  const SizedBox(width: 8),
                ],
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF818CF8),
                    side: const BorderSide(color: Color(0xFF6366F1)),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.psychology_outlined, size: 15),
                  label: const Text('Deep Dive & Facts', style: TextStyle(fontSize: 11.5)),
                  onPressed: () {
                    ContextualViesAiSheet.show(
                      context,
                      contextType: item['content_type']?.toString() ?? 'movie',
                      contentId: item['id']?.toString(),
                      title: title,
                      subtitleOrOverview: item['overview']?.toString(),
                      initialTab: 'deep_dive',
                    );
                  },
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'More like this',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.thumb_up_alt_outlined,
                    color: Colors.white60,
                    size: 17,
                  ),
                  onPressed: () async {
                    await _api.submitViesAiRecommendationFeedback(
                      contentId: item['id']?.toString() ?? title,
                      feedbackType: 'more_like_this',
                      contentTitle: title,
                      genres: genres,
                    );
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Movie DNA updated: Boosted ${genres.take(2).join(" & ")}!',
                          ),
                        ),
                      );
                    }
                  },
                ),
                IconButton(
                  tooltip: 'Not interested',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.thumb_down_alt_outlined,
                    color: Colors.white38,
                    size: 17,
                  ),
                  onPressed: () async {
                    await _api.submitViesAiRecommendationFeedback(
                      contentId: item['id']?.toString() ?? title,
                      feedbackType: 'not_interested',
                      contentTitle: title,
                      genres: genres,
                    );
                    await _api.recordRecommendationSignal(
                      signalType: 'skip',
                      movieId: (item['id'] as num?)?.toInt(),
                      title: title,
                      genres: genres,
                      country: item['origin_country']?.toString(),
                      language: item['original_language']?.toString(),
                      reason: 'not_interested_in_ai_hub',
                    );
                    setState(() {
                      _recommendations.removeWhere(
                        (r) => r['id'] == item['id'] && r['title'] == title,
                      );
                    });
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TAB 2: ASK VIES AI (MULTI-TURN ASSISTANT WITH RICH CARDS & SPOILER GUARD)
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildAskViesAiTab() {
    return Column(
      children: [
        // Spoiler & Language Toolbar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          color: const Color(0xFF141824),
          child: Row(
            children: [
              const Icon(Icons.shield_outlined, color: Color(0xFF34D399), size: 15),
              const SizedBox(width: 6),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final mode in const [
                        ('spoiler_free', 'Spoiler-Free'),
                        ('up_to_current_episode', 'Up to Current Ep'),
                        ('allow_spoilers', 'Allow Spoilers'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(
                              mode.$2,
                              style: TextStyle(
                                fontSize: 11,
                                color: _spoilerMode == mode.$1
                                    ? Colors.white
                                    : Colors.white70,
                              ),
                            ),
                            selected: _spoilerMode == mode.$1,
                            selectedColor: const Color(0xFF6366F1),
                            backgroundColor: const Color(0xFF1D2233),
                            onSelected: (_) =>
                                setState(() => _spoilerMode = mode.$1),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              DropdownButton<String>(
                value: _language,
                dropdownColor: const Color(0xFF1A1D28),
                underline: const SizedBox.shrink(),
                style: const TextStyle(color: Colors.white, fontSize: 12),
                items: const [
                  DropdownMenuItem(value: 'en', child: Text('English')),
                  DropdownMenuItem(value: 'lg', child: Text('Luganda')),
                  DropdownMenuItem(value: 'sw', child: Text('Kiswahili')),
                  DropdownMenuItem(value: 'fr', child: Text('Français')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _language = v);
                },
              ),
              IconButton(
                tooltip: 'New Conversation',
                icon: const Icon(Icons.add_comment_outlined, color: Colors.white70, size: 18),
                onPressed: () {
                  setState(() {
                    _conversationId = null;
                    _chatMessages.clear();
                  });
                },
              ),
            ],
          ),
        ),

        // Chat Transcript
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _chatMessages.length,
            itemBuilder: (context, idx) {
              final msg = _chatMessages[idx];
              final isUser = msg['role'] == 'user';
              final cards = (msg['cards'] as List?) ?? const [];
              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment:
                      isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  children: [
                    Container(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.85,
                      ),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isUser
                            ? const Color(0xFF4F46E5)
                            : const Color(0xFF171B29),
                        borderRadius: BorderRadius.circular(16),
                        border: isUser
                            ? null
                            : Border.all(color: Colors.white12),
                      ),
                      child: Text(
                        msg['content']?.toString() ?? '',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                    if (cards.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      for (final rawCard in cards.take(3))
                        _buildRichChatCard(
                          Map<String, dynamic>.from(rawCard as Map),
                        ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),

        // Quick Suggestion Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              for (final prompt in const [
                'Recommend a mind-bending sci-fi movie under 2 hours',
                'Find books & academic papers on Oppenheimer',
                'Build a 5-day Watch Plan for my Explorer DNA',
                'Analyze today\'s top football tactical storylines',
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    backgroundColor: const Color(0xFF171B29),
                    side: const BorderSide(color: Colors.white12),
                    label: Text(
                      prompt,
                      style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                    ),
                    onPressed: () => _sendChat(prompt),
                  ),
                ),
            ],
          ),
        ),

        // Message Composer (lifted safely above Android navigation bar & soft keyboard)
        Container(
          decoration: const BoxDecoration(
            color: Color(0xFF121520),
            border: Border(top: BorderSide(color: Colors.white12)),
          ),
          child: SafeArea(
            top: false,
            minimum: EdgeInsets.only(
              bottom: (() {
                final mq = MediaQuery.of(context);
                final unconsumedSystemBottom =
                    (mq.viewPadding.bottom - mq.padding.bottom).clamp(0.0, 96.0);
                final keyboardVisible = mq.viewInsets.bottom > 0;
                if (keyboardVisible) return 8.0;
                return unconsumedSystemBottom > 12.0
                    ? unconsumedSystemBottom + 6.0
                    : 12.0;
              })(),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _chatController,
                      style: const TextStyle(color: Colors.white, fontSize: 13.5),
                      textInputAction: TextInputAction.send,
                      decoration: InputDecoration(
                        hintText:
                            'Ask Vies AI about movies, plot clues, history, science, or sports...',
                        hintStyle: const TextStyle(color: Colors.white38, fontSize: 12.5),
                        filled: true,
                        fillColor: const Color(0xFF1C2030),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onSubmitted: (_) => _sendChat(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                    ),
                    icon: _sendingChat
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send, color: Colors.white, size: 18),
                    onPressed: () => _sendChat(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRichChatCard(Map<String, dynamic> card) {
    final cType = card['card_type']?.toString() ?? 'catalog_item';
    final data = Map<String, dynamic>.from((card['data'] as Map?) ?? {});
    if (cType == 'external_resource') {
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF151928),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF06B6D4).withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(Icons.menu_book, color: Color(0xFF06B6D4), size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data['title']?.toString() ?? 'Verified Reference',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    '${data['badge_label']} • ${data['source_provider']}',
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.open_in_new, color: Color(0xFF06B6D4), size: 18),
              onPressed: () => _openVerifiedExternalUrl(data['url']?.toString()),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF151928),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.movie_outlined, color: Color(0xFF818CF8), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${data['title'] ?? 'Title'} (${data['release_year'] ?? ''})',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                Text(
                  data['availability_badge']?.toString() ?? 'Catalog Match',
                  style: TextStyle(
                    color: data['is_playable'] == true
                        ? const Color(0xFF34D399)
                        : const Color(0xFFFBBF24),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () {
              ContextualViesAiSheet.show(
                context,
                contextType: data['content_type']?.toString() ?? 'movie',
                contentId: data['id']?.toString(),
                title: data['title']?.toString() ?? 'Title',
                subtitleOrOverview: data['overview']?.toString(),
                initialTab: 'deep_dive',
              );
            },
            child: const Text('Deep Dive', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TAB 3: DISCOVER & KNOWLEDGE TOOLS
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildDiscoverToolsTab() {
    final tools = const [
      ('smart_search', Icons.manage_search, 'AI Smart Search'),
      ('movie_finder', Icons.help_outline, 'Forgot the Title?'),
      ('mood_time', Icons.mood, 'Mood & Time Budget'),
      ('watch_planner', Icons.calendar_month, 'AI Watch Planner'),
      ('deep_dive', Icons.psychology, '5D Deep Dive & Fact Check'),
      ('resources', Icons.menu_book, 'Verified External Sources'),
      ('learning', Icons.school, 'Learning Mode & Trivia'),
    ];

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              for (final t in tools)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    avatar: Icon(t.$2, size: 15, color: Colors.white),
                    label: Text(
                      t.$3,
                      style: TextStyle(
                        fontSize: 12,
                        color: _activeDiscoverTool == t.$1
                            ? Colors.white
                            : Colors.white70,
                      ),
                    ),
                    selected: _activeDiscoverTool == t.$1,
                    selectedColor: const Color(0xFF6366F1),
                    backgroundColor: const Color(0xFF171A26),
                    onSelected: (_) =>
                        setState(() => _activeDiscoverTool = t.$1),
                  ),
                ),
            ],
          ),
        ),
        const Divider(color: Color(0xFF1E2230), height: 1),
        Expanded(
          child: _discoverLoading
              ? const Center(
                  child: CircularProgressIndicator(color: Color(0xFF6366F1)),
                )
              : _buildSelectedDiscoverToolView(),
        ),
      ],
    );
  }

  Widget _buildSelectedDiscoverToolView() {
    switch (_activeDiscoverTool) {
      case 'movie_finder':
        return _buildForgottenMovieFinderTool();
      case 'mood_time':
        return _buildMoodTimeDiscoveryTool();
      case 'watch_planner':
        return _buildWatchPlannerTool();
      case 'deep_dive':
        return _buildDeepDiveExplorerTool();
      case 'resources':
        return _buildExternalResourcesExplorerTool();
      case 'learning':
        return _buildLearningAndTriviaTool();
      default:
        return _buildSmartSearchTool();
    }
  }

  Widget _buildSmartSearchTool() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'AI Natural-Language Smart Search',
          style: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Search by mood, runtime ("sci-fi under 2 hours"), decade ("1990s crime"), or availability ("watch now").',
          style: TextStyle(color: Colors.white60, fontSize: 12.5),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _smartSearchController,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'e.g., Mind-bending sci-fi movie under 3 hours...',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 12.5),
                  filled: true,
                  fillColor: const Color(0xFF171A26),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                onSubmitted: (q) => _runSmartSearch(q),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6366F1),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
              onPressed: () => _runSmartSearch(_smartSearchController.text),
              child: const Text('Search'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        for (final item in _smartSearchResults)
          _buildExplainableCatalogCard(item),
      ],
    );
  }

  Widget _buildForgottenMovieFinderTool() {
    final candidates =
        ((_movieFinderResult?['candidates'] as List?) ?? []).whereType<Map>();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Forgotten Movie & Series Finder',
          style: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Describe any scene, plot twist, character clue, or setting you remember — Vies AI will rank matching titles.',
          style: TextStyle(color: Colors.white60, fontSize: 12.5),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _movieFinderController,
          maxLines: 3,
          style: const TextStyle(color: Colors.white, fontSize: 13.5),
          decoration: InputDecoration(
            hintText:
                'e.g., A thief enters people\'s dreams using a spinning top totem to plant an idea...',
            hintStyle: const TextStyle(color: Colors.white38, fontSize: 12.5),
            filled: true,
            fillColor: const Color(0xFF171A26),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 10),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFF59E0B),
            foregroundColor: Colors.black,
            padding: const EdgeInsets.symmetric(vertical: 13),
          ),
          icon: const Icon(Icons.travel_explore),
          label: const Text(
            'Identify Movie or Series from Clues',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          onPressed: () async {
            final clues = _movieFinderController.text.trim().isEmpty
                ? 'A team travels through a wormhole near Saturn to find a new habitable planet for humanity'
                : _movieFinderController.text.trim();
            setState(() => _discoverLoading = true);
            final res = await _api.findForgottenMovie(clues: clues);
            if (mounted) {
              setState(() {
                _movieFinderResult = res;
                _discoverLoading = false;
              });
            }
          },
        ),
        const SizedBox(height: 16),
        for (final raw in candidates)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF151824),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${raw['confidence_percentage'] ?? 85}% Clue Match',
                        style: const TextStyle(
                          color: Color(0xFFFBBF24),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        raw['availability_badge']?.toString() ?? 'Catalog',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: raw['is_playable'] == true
                              ? const Color(0xFF34D399)
                              : Colors.white54,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${raw['title']} (${raw['release_year'] ?? ''})',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  raw['why_it_matches']?.toString() ?? '',
                  style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 12.5),
                ),
                const SizedBox(height: 6),
                Text(
                  raw['overview']?.toString() ?? '',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildMoodTimeDiscoveryTool() {
    final moods = const [
      'Mind-Bending',
      'Intense',
      'Relaxing',
      'Emotional',
      'Inspiring',
      'Dark',
      'Family',
      'Weekend Binge',
    ];
    final timeWindows = const [
      (30, 'Under 30m'),
      (60, 'Under 1h'),
      (120, '1–2 Hours'),
      (180, 'Epic (2h+)'),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Mood & Viewing Time Budget Discovery',
          style: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in moods)
              ChoiceChip(
                label: Text(
                  m,
                  style: TextStyle(
                    fontSize: 12,
                    color: _selectedMood == m ? Colors.white : Colors.white70,
                  ),
                ),
                selected: _selectedMood == m,
                selectedColor: const Color(0xFF6366F1),
                backgroundColor: const Color(0xFF171A26),
                onSelected: (_) {
                  setState(() => _selectedMood = m);
                  _runMoodDiscovery();
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tw in timeWindows)
              ChoiceChip(
                label: Text(
                  tw.$2,
                  style: TextStyle(
                    fontSize: 12,
                    color: _selectedTimeBudget == tw.$1
                        ? Colors.white
                        : Colors.white70,
                  ),
                ),
                selected: _selectedTimeBudget == tw.$1,
                selectedColor: const Color(0xFF10B981),
                backgroundColor: const Color(0xFF171A26),
                onSelected: (_) {
                  setState(() => _selectedTimeBudget = tw.$1);
                  _runMoodDiscovery();
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_discoverLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: CircularProgressIndicator(color: Color(0xFF6366F1)),
            ),
          )
        else ...[
          for (final item in (_moodDiscoveryResults.isNotEmpty
              ? _moodDiscoveryResults
              : _recommendations))
            _buildExplainableCatalogCard(item),
        ],
      ],
    );
  }

  Widget _buildWatchPlannerTool() {
    final schedule =
        ((_watchPlanResult?['schedule'] as List?) ?? []).whereType<Map>();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Personalized AI Watch Planner',
          style: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Generates a balanced multi-day viewing schedule aligned with your Movie DNA and daily time window.',
          style: TextStyle(color: Colors.white60, fontSize: 12.5),
        ),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFEC4899),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 13),
          ),
          icon: const Icon(Icons.auto_awesome),
          label: Text(
            'Generate 5-Day $_selectedMood Watch Plan (${_selectedTimeBudget}m/day)',
          ),
          onPressed: () async {
            setState(() => _discoverLoading = true);
            final plan = await _api.createViesAiWatchPlan(
              mood: _selectedMood,
              daysCount: 5,
              minutesPerDay: _selectedTimeBudget,
            );
            if (mounted) {
              setState(() {
                _watchPlanResult = plan;
                _discoverLoading = false;
              });
            }
          },
        ),
        const SizedBox(height: 16),
        for (final day in schedule)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFF151824),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFFEC4899).withValues(alpha: 0.2),
                  child: Text(
                    'D${day['day_number']}',
                    style: const TextStyle(
                      color: Color(0xFFF472B6),
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${day['title']} (${day['date']})',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        day['session_plan']?.toString() ?? '',
                        style: const TextStyle(
                          color: Color(0xFF34D399),
                          fontSize: 11.5,
                        ),
                      ),
                      Text(
                        day['why_scheduled']?.toString() ?? '',
                        style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildDeepDiveExplorerTool() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          '5-Dimension AI Deep Dive & Fact Checker',
          style: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Explore Story, Historical, Scientific, Cultural, and Production truths behind any film or series.',
          style: TextStyle(color: Colors.white60, fontSize: 12.5),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _resourceTopicController,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Enter movie or historical topic (e.g., Oppenheimer)...',
                  hintStyle: const TextStyle(color: Colors.white38),
                  filled: true,
                  fillColor: const Color(0xFF171A26),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                ContextualViesAiSheet.show(
                  context,
                  contextType: 'movie',
                  title: _resourceTopicController.text.trim().isEmpty
                      ? 'Oppenheimer'
                      : _resourceTopicController.text.trim(),
                  initialTab: 'deep_dive',
                );
              },
              child: const Text('Launch 5D Sheet'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        for (final item in _recommendations.take(4))
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            tileColor: const Color(0xFF151824),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            title: Text(
              item['title']?.toString() ?? '',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            subtitle: const Text(
              'Tap to open Story, History, Science & Fact-Check Deep Dive',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            trailing: const Icon(Icons.open_in_new, color: Color(0xFF34D399)),
            onTap: () {
              ContextualViesAiSheet.show(
                context,
                contextType: item['content_type']?.toString() ?? 'movie',
                contentId: item['id']?.toString(),
                title: item['title']?.toString() ?? 'Title',
                subtitleOrOverview: item['overview']?.toString(),
                initialTab: 'deep_dive',
              );
            },
          ),
      ],
    );
  }

  Widget _buildExternalResourcesExplorerTool() {
    final resources =
        ((_resourcesResult?['resources'] as List?) ?? []).whereType<Map>();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Verified External Resource Discovery',
          style: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Live verified encyclopedia articles (Wikipedia), peer-reviewed academic papers (OpenAlex), books (Open Library), and primary archives (Internet Archive).',
          style: TextStyle(color: Colors.white60, fontSize: 12.5),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _resourceTopicController,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Enter movie, scientific concept, or historical event...',
                  filled: true,
                  fillColor: const Color(0xFF171A26),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF06B6D4),
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                setState(() => _discoverLoading = true);
                final res = await _api.searchViesAiExternalResources(
                  topic: _resourceTopicController.text,
                );
                if (mounted) {
                  setState(() {
                    _resourcesResult = res;
                    _discoverLoading = false;
                  });
                }
              },
              child: const Text('Find Sources'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        for (final r in resources)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF151824),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF06B6D4).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        r['badge_label']?.toString() ?? 'Verified Source',
                        style: const TextStyle(
                          color: Color(0xFF22D3EE),
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        r['source_provider']?.toString() ?? '',
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white54, fontSize: 11),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  r['title']?.toString() ?? '',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  r['summary']?.toString() ?? '',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    icon: const Icon(Icons.open_in_new, size: 15),
                    label: const Text('Open Official Source'),
                    onPressed: () =>
                        _openVerifiedExternalUrl(r['url']?.toString()),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildLearningAndTriviaTool() {
    final questions =
        ((_triviaResult?['questions'] as List?) ?? []).whereType<Map>().toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'AI Learning Mode & Grounded Trivia Challenge',
          style: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _resourceTopicController,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Enter title for Study Guide & Trivia...',
                  filled: true,
                  fillColor: const Color(0xFF171A26),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFA855F7),
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                setState(() {
                  _discoverLoading = true;
                  _triviaSelectedAnswers.clear();
                });
                final results = await Future.wait([
                  _api.getViesAiLearningGuide(
                    title: _resourceTopicController.text,
                  ),
                  _api.generateViesAiTrivia(
                    title: _resourceTopicController.text,
                  ),
                ]);
                if (mounted) {
                  setState(() {
                    _learningGuideResult = results[0];
                    _triviaResult = results[1];
                    _discoverLoading = false;
                  });
                }
              },
              child: const Text('Generate'),
            ),
          ],
        ),
        if (_learningGuideResult != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF151824),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFA855F7).withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _learningGuideResult!['module_title']?.toString() ??
                      'Learning Guide',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                for (final obj
                    in (_learningGuideResult!['learning_objectives'] as List?) ??
                        const [])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• $obj',
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (questions.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'GROUNDED TRIVIA QUIZ (+25 XP / QUESTION)',
            style: TextStyle(
              color: Color(0xFFD8B4FE),
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          for (int qIdx = 0; qIdx < questions.length; qIdx++)
            _buildTriviaQuestionCard(qIdx, Map<String, dynamic>.from(questions[qIdx])),
        ],
      ],
    );
  }

  Widget _buildTriviaQuestionCard(int qIdx, Map<String, dynamic> q) {
    final options = ((q['options'] as List?) ?? []).map((e) => e.toString()).toList();
    final correctIdx = (q['correct_index'] as num?)?.toInt() ?? 0;
    final selectedIdx = _triviaSelectedAnswers[qIdx];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF151824),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Q${qIdx + 1}: ${q['question']}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 13.5,
            ),
          ),
          const SizedBox(height: 10),
          for (int optIdx = 0; optIdx < options.length; optIdx++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                onTap: selectedIdx != null
                    ? null
                    : () => setState(() => _triviaSelectedAnswers[qIdx] = optIdx),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: selectedIdx == null
                        ? const Color(0xFF1D2233)
                        : (optIdx == correctIdx
                            ? const Color(0xFF10B981).withValues(alpha: 0.25)
                            : (selectedIdx == optIdx
                                ? Colors.redAccent.withValues(alpha: 0.25)
                                : const Color(0xFF1D2233))),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          options[optIdx],
                          style: const TextStyle(color: Colors.white, fontSize: 12.5),
                        ),
                      ),
                      if (selectedIdx != null && optIdx == correctIdx)
                        const Icon(
                          Icons.check_circle,
                          color: Color(0xFF34D399),
                          size: 16,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          if (selectedIdx != null) ...[
            const SizedBox(height: 6),
            Text(
              q['explanation']?.toString() ?? '',
              style: const TextStyle(color: Color(0xFFA5B4FC), fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TAB 4: GENUINE BEHAVIORAL MOVIE DNA (14 GENRES, HORIZONTAL RADAR, 12 ARCHETYPES)
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildMovieDnaTab() {
    final pType = _dnaProfile['personality_type']?.toString() ?? 'The Explorer';
    final personalityEnum = MoviePersonality.fromTitle(pType);
    final secondary =
        _dnaProfile['secondary_archetype']?.toString() ?? 'The Thinker';
    final explanation = _dnaProfile['classification_explanation']?.toString() ??
        'Calculated from your genuine viewing completion, ratings, and preferences.';
    final confPct = _dnaProfile['confidence_percentage'] ?? 76;
    final rawScores = (_dnaProfile['genre_scores'] as Map?) ?? {};
    final Map<String, double> genreScores = {
      for (final g in BackendApiService.kCanonicalGenres)
        g: ((rawScores[g] as num?)?.toDouble() ?? 0.45).clamp(0.1, 1.0),
    };

    // Select top 6 genres for a clean, legible horizontal-label radar chart
    final sortedGenres = genreScores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final radarAxes = sortedGenres.take(6).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Personality Classification Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    personalityEnum.emoji,
                    style: const TextStyle(fontSize: 38),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'PRIMARY ENTERTAINMENT PERSONALITY',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Text(
                          pType,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Secondary Archetype: $secondary • $confPct% Profile Confidence',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                explanation,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final trait in ((_dnaProfile['characteristics'] as List?) ??
                      personalityEnum.traits))
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        trait.toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Horizontal-Label DNA Radar Map (angle: 0 so labels never rotate upside down)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF151824),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'DNA Radar Map (Top 6 Dimensions)',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _showCustomizeTasteModal,
                    icon: const Icon(Icons.tune, size: 15),
                    label: const Text('Calibrate', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 250,
                child: RadarChart(
                  RadarChartData(
                    radarShape: RadarShape.polygon,
                    dataSets: [
                      RadarDataSet(
                        fillColor: const Color(0xFF6366F1).withValues(alpha: 0.28),
                        borderColor: const Color(0xFF818CF8),
                        borderWidth: 2.5,
                        entryRadius: 3.5,
                        dataEntries: [
                          for (final axis in radarAxes)
                            RadarEntry(value: axis.value * 100),
                        ],
                      ),
                    ],
                    radarBackgroundColor: Colors.transparent,
                    borderData: FlBorderData(show: false),
                    radarBorderData: const BorderSide(color: Colors.white24),
                    titlePositionPercentageOffset: 0.22,
                    titleTextStyle: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                    getTitle: (index, _) {
                      if (index < 0 || index >= radarAxes.length) {
                        return const RadarChartTitle(text: '');
                      }
                      final entry = radarAxes[index];
                      return RadarChartTitle(
                        text: '${entry.key}\n${(entry.value * 100).round()}%',
                        angle: 0, // Strictly horizontal for readability (Section 14)
                      );
                    },
                    tickCount: 3,
                    ticksTextStyle: const TextStyle(
                      color: Colors.transparent,
                      fontSize: 8,
                    ),
                    tickBorderData: const BorderSide(color: Colors.white12),
                    gridBorderData: const BorderSide(color: Colors.white12, width: 1),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Full 14-Genre Affinity Breakdown
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF151824),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'All 14 Canonical Genre Dimensions',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              for (final entry in sortedGenres)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            entry.key,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            '${(entry.value * 100).round()}%',
                            style: const TextStyle(
                              color: Color(0xFF818CF8),
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: entry.value,
                          minHeight: 7,
                          backgroundColor: const Color(0xFF222738),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFF6366F1),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Taste Evolution History
        if (_tasteHistory.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF151824),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Taste Evolution Timeline',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                for (final snap in _tasteHistory)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.timeline, color: Color(0xFF34D399)),
                    title: Text(
                      '${snap['snapshot_month']} • ${snap['primary_archetype']}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                    subtitle: Text(
                      'Top Genres: ${((snap['top_genres'] as List?) ?? []).join(", ")}',
                      style: const TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TAB 5: CONSENT-BASED FRIEND COMPATIBILITY & GROUP WATCH (SECTIONS 25, 26)
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildFriendsCompatibilityTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Invite & Group Watch Action Header
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF151824),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Connect Friends & Compare Movie DNA',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Calculates weighted 14-genre cosine similarity and generates joint Watch-Together picks.',
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inviteController,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Friend username or invite code...',
                        hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                        filled: true,
                        fillColor: const Color(0xFF1D2233),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.person_add_alt_1, size: 16),
                    label: const Text('Connect'),
                    onPressed: () async {
                      final target = _inviteController.text.trim();
                      if (target.isEmpty) return;
                      final res = await _api.inviteViesAiFriend(target);
                      _inviteController.clear();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              res['message']?.toString() ?? 'Friend connected!',
                            ),
                          ),
                        );
                        await _loadEcosystemData();
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Multi-User Group Watch Consensus Recommender
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            icon: const Icon(Icons.groups),
            label: Text(
              'Launch Multi-User Group Watch (${_friends.length + 1} Viewers)',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            onPressed: () async {
              final fIds = _friends
                  .map((f) => f['friend_id']?.toString() ?? '')
                  .where((s) => s.isNotEmpty)
                  .toList();
              final groupRes = await _api.runViesAiGroupWatch(friendIds: fIds);
              if (!mounted) return;
              final picks = ((groupRes['group_recommendations'] as List?) ?? [])
                  .whereType<Map>()
                  .toList();
              showModalBottomSheet(
                context: context,
                backgroundColor: const Color(0xFF121521),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                builder: (ctx) => ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    const Text(
                      'Group Watch Consensus Recommendations',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Consensus Genres: ${((groupRes['consensus_genres'] as List?) ?? []).join(" • ")}',
                      style: const TextStyle(
                        color: Color(0xFF34D399),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 14),
                    for (final p in picks.take(5))
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 4),
                        title: Text(
                          '${p['title']} (${p['group_match_percentage'] ?? 90}% Group Match)',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          p['group_explanation']?.toString() ?? '',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 18),

        // Friend Compatibility Cards
        for (final friend in _friends) _buildFriendCompatibilityCard(friend),

        // Collaborative Watchlists
        if (_collaborativeWatchlists.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'SHARED COLLABORATIVE WATCHLISTS',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 8),
          for (final wl in _collaborativeWatchlists)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF151824),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFF34D399).withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    wl['title']?.toString() ?? 'Shared Watchlist',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final it in ((wl['items'] as List?) ?? []).take(3))
                    Text(
                      '• ${(it as Map)['title']} (${it['availability_badge'] ?? "Catalog"})',
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildFriendCompatibilityCard(Map<String, dynamic> friend) {
    final name = friend['display_name']?.toString() ?? 'Friend';
    final initials = friend['avatar_initials']?.toString() ?? 'VF';
    final pType = friend['personality_type']?.toString() ?? 'The Explorer';
    final matchPct = (friend['compatibility_percentage'] as num?)?.toInt() ?? 85;
    final confPct = (friend['confidence_percentage'] as num?)?.toInt() ?? 88;
    final sharedGenres = ((friend['shared_genres'] as List?) ?? [])
        .map((e) => e.toString())
        .toList();
    final whyCompat = friend['why_compatible']?.toString() ?? '';
    final jointPicks =
        ((friend['watch_together_recommendations'] as List?) ?? [])
            .whereType<Map>()
            .toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF151824),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: const Color(0xFF6366F1),
                child: Text(
                  initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '$pType • $confPct% Confidence',
                      style: const TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$matchPct% Match',
                  style: const TextStyle(
                    color: Color(0xFF34D399),
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            whyCompat,
            style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.35),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final g in sharedGenres)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    g,
                    style: const TextStyle(
                      color: Color(0xFFA5B4FC),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          if (jointPicks.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'TOP WATCH-TOGETHER PICKS:',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            for (final jp in jointPicks.take(2))
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '• ${jp['title']} (${jp['release_year'] ?? ""}) — ${jp['availability_badge'] ?? "Catalog"}',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF818CF8),
                side: const BorderSide(color: Color(0xFF6366F1)),
              ),
              icon: const Icon(Icons.playlist_add_check, size: 18),
              label: Text('Create Shared Watchlist with $name'),
              onPressed: () async {
                final res = await _api.createViesAiCollaborativeWatchlist(
                  friendId: friend['friend_id']?.toString() ?? 'friend_amara_k',
                  title: 'You & $name — Joint Watchlist',
                );
                if (!mounted) return;
                final wl = Map<String, dynamic>.from(
                  (res['watchlist'] as Map?) ?? {},
                );
                setState(() {
                  _collaborativeWatchlists.insert(0, wl);
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Created shared watchlist "${wl['title']}" with $name!',
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

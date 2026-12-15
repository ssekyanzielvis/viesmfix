import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../services/api/backend_api_service.dart';

/// Reusable Contextual "Ask Vies AI / Deep Dive / Recap / Fact-Check" Bottom Sheet
/// Launchable from Movie Details, Series Details, Video Player, Live Sports Match Centre, and News.
class ContextualViesAiSheet extends StatefulWidget {
  final String contextType; // 'movie', 'series', 'video_player', 'sports_match', 'news_article'
  final String? contentId;
  final String title;
  final String? subtitleOrOverview;
  final int? seasonNumber;
  final int? episodeNumber;
  final int? playbackPositionSeconds;
  final String? activeSubtitleSnippet;
  final String? homeTeam;
  final String? awayTeam;
  final String? competitionName;
  final String? scoreContext;
  final String initialTab; // 'ask', 'deep_dive', 'recap', 'fact_check', 'resources', 'learning'

  const ContextualViesAiSheet({
    super.key,
    required this.contextType,
    required this.title,
    this.contentId,
    this.subtitleOrOverview,
    this.seasonNumber,
    this.episodeNumber,
    this.playbackPositionSeconds,
    this.activeSubtitleSnippet,
    this.homeTeam,
    this.awayTeam,
    this.competitionName,
    this.scoreContext,
    this.initialTab = 'ask',
  });

  static Future<void> show(
    BuildContext context, {
    required String contextType,
    required String title,
    String? contentId,
    String? subtitleOrOverview,
    int? seasonNumber,
    int? episodeNumber,
    int? playbackPositionSeconds,
    String? activeSubtitleSnippet,
    String? homeTeam,
    String? awayTeam,
    String? competitionName,
    String? scoreContext,
    String initialTab = 'ask',
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ContextualViesAiSheet(
        contextType: contextType,
        title: title,
        contentId: contentId,
        subtitleOrOverview: subtitleOrOverview,
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
        playbackPositionSeconds: playbackPositionSeconds,
        activeSubtitleSnippet: activeSubtitleSnippet,
        homeTeam: homeTeam,
        awayTeam: awayTeam,
        competitionName: competitionName,
        scoreContext: scoreContext,
        initialTab: initialTab,
      ),
    );
  }

  @override
  State<ContextualViesAiSheet> createState() => _ContextualViesAiSheetState();
}

class _ContextualViesAiSheetState extends State<ContextualViesAiSheet> {
  final BackendApiService _api = BackendApiService.instance;
  final TextEditingController _questionController = TextEditingController();
  final TextEditingController _factClaimController = TextEditingController();

  late String _activeTab;
  String _spoilerMode = 'spoiler_free';
  String _language = 'en';
  String _deepDiveDimension = 'story';

  bool _loading = false;
  String? _conversationId;
  final List<Map<String, dynamic>> _chatHistory = [];
  Map<String, dynamic>? _deepDiveData;
  Map<String, dynamic>? _recapData;
  Map<String, dynamic>? _factCheckData;
  Map<String, dynamic>? _resourcesData;
  Map<String, dynamic>? _sportsData;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
    if (widget.contextType == 'video_player') {
      _spoilerMode = 'up_to_playback_position';
    } else if (widget.contextType == 'series') {
      _spoilerMode = 'up_to_current_episode';
    }
    _loadInitialTabContent();
  }

  @override
  void dispose() {
    _questionController.dispose();
    _factClaimController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialTabContent() async {
    if (_activeTab == 'deep_dive' && _deepDiveData == null) {
      await _fetchDeepDive();
    } else if (_activeTab == 'recap' && _recapData == null) {
      await _fetchRecap();
    } else if (_activeTab == 'resources' && _resourcesData == null) {
      await _fetchResources();
    } else if (widget.contextType == 'sports_match' && _sportsData == null) {
      await _fetchSportsAnalysis();
    }
  }

  Future<void> _sendQuestion([String? presetQuestion]) async {
    final q = (presetQuestion ?? _questionController.text).trim();
    if (q.isEmpty) return;
    if (presetQuestion == null) _questionController.clear();
    setState(() {
      _chatHistory.add({'role': 'user', 'text': q});
      _loading = true;
    });
    try {
      final res = await _api.sendViesAiChatMessage(
        message: q,
        conversationId: _conversationId,
        contextType: widget.contextType,
        contextId: widget.contentId,
        contextMetadata: {
          'title': widget.title,
          if (widget.subtitleOrOverview != null)
            'overview': widget.subtitleOrOverview,
          if (widget.homeTeam != null) 'home_team': widget.homeTeam,
          if (widget.awayTeam != null) 'away_team': widget.awayTeam,
          if (widget.competitionName != null)
            'competition': widget.competitionName,
        },
        spoilerMode: _spoilerMode,
        language: _language,
      );
      if (mounted) {
        setState(() {
          _conversationId = res['conversation_id']?.toString() ?? _conversationId;
          _chatHistory.add({
            'role': 'assistant',
            'text': res['reply']?.toString() ?? '',
          });
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fetchDeepDive() async {
    setState(() => _loading = true);
    try {
      final res = await _api.getViesAiDeepDive(
        contentId: widget.contentId,
        title: widget.title,
        dimension: _deepDiveDimension,
        spoilerMode: _spoilerMode,
        language: _language,
      );
      if (mounted) setState(() => _deepDiveData = res);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fetchRecap() async {
    setState(() => _loading = true);
    try {
      final res = await _api.getViesAiRecapOrSceneExplanation(
        contentId: widget.contentId,
        title: widget.title,
        mode: widget.contextType == 'video_player'
            ? 'scene_explanation'
            : 'episode_catchup',
        seasonNumber: widget.seasonNumber,
        episodeNumber: widget.episodeNumber,
        playbackPositionSeconds: widget.playbackPositionSeconds,
        subtitleSnippet: widget.activeSubtitleSnippet,
        spoilerMode: _spoilerMode,
        language: _language,
      );
      if (mounted) setState(() => _recapData = res);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runFactCheck([String? presetClaim]) async {
    final claim = (presetClaim ?? _factClaimController.text).trim();
    final effectiveClaim = claim.isEmpty
        ? 'How historically and scientifically accurate is ${widget.title}?'
        : claim;
    setState(() => _loading = true);
    try {
      final res = await _api.checkViesAiContentFact(
        claim: effectiveClaim,
        contentId: widget.contentId,
        title: widget.title,
      );
      if (mounted) setState(() => _factCheckData = res);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fetchResources() async {
    setState(() => _loading = true);
    try {
      final res = await _api.searchViesAiExternalResources(topic: widget.title);
      if (mounted) setState(() => _resourcesData = res);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fetchSportsAnalysis() async {
    setState(() => _loading = true);
    try {
      final res = await _api.analyzeViesAiSportsMatch(
        homeTeam: widget.homeTeam ?? widget.title,
        awayTeam: widget.awayTeam ?? 'Opponent',
        competitionName: widget.competitionName,
        scoreContext: widget.scoreContext,
      );
      if (mounted) setState(() => _sportsData = res);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openVerifiedUrl(String? rawUrl) async {
    if (rawUrl == null || rawUrl.isEmpty) return;
    final uri = Uri.tryParse(rawUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      height: MediaQuery.of(context).size.height * 0.84,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Color(0xFF0E1017),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: Color(0xFF2E3348), width: 1)),
      ),
      child: Column(
        children: [
          // Drag handle & header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(
              children: [
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6366F1), Color(0xFFA855F7)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.auto_awesome,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Vies AI • ${widget.title}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Spoiler Policy: ${_spoilerMode.replaceAll("_", " ").toUpperCase()}',
                            style: const TextStyle(
                              color: Color(0xFF34D399),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Language selector
                    DropdownButton<String>(
                      value: _language,
                      dropdownColor: const Color(0xFF1A1D28),
                      underline: const SizedBox.shrink(),
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                      items: const [
                        DropdownMenuItem(value: 'en', child: Text('EN')),
                        DropdownMenuItem(value: 'lg', child: Text('LG')),
                        DropdownMenuItem(value: 'sw', child: Text('SW')),
                        DropdownMenuItem(value: 'fr', child: Text('FR')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _language = val);
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Spoiler Mode Selector Bar
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                const Icon(Icons.shield_outlined, size: 14, color: Color(0xFF34D399)),
                const SizedBox(width: 6),
                for (final mode in const [
                  ('spoiler_free', 'Spoiler-Free'),
                  ('up_to_current_episode', 'Up to Current Ep'),
                  ('up_to_playback_position', 'Up to Timestamp'),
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
                      selectedColor: const Color(0xFF4F46E5),
                      backgroundColor: const Color(0xFF1A1D28),
                      onSelected: (_) => setState(() => _spoilerMode = mode.$1),
                    ),
                  ),
              ],
            ),
          ),

          // Action Tabs
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                _buildTabPill('ask', Icons.chat_bubble_outline, 'Ask Vies AI'),
                if (widget.contextType != 'sports_match') ...[
                  _buildTabPill('deep_dive', Icons.psychology_outlined, '5D Deep Dive'),
                  _buildTabPill(
                    'recap',
                    Icons.history_edu_outlined,
                    widget.contextType == 'video_player'
                        ? 'Explain Scene'
                        : 'Spoiler-Safe Recap',
                  ),
                  _buildTabPill('fact_check', Icons.fact_check_outlined, 'Fact Check'),
                  _buildTabPill('resources', Icons.menu_book_outlined, 'Verified Sources'),
                ],
              ],
            ),
          ),
          const Divider(color: Color(0xFF222634), height: 1),

          // Body
          Expanded(
            child: _loading
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: Color(0xFF6366F1)),
                        SizedBox(height: 12),
                        Text(
                          'Vies AI is analyzing grounded metadata & verified sources...',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  )
                : _buildActiveTabBody(),
          ),
        ],
      ),
    );
  }

  Widget _buildTabPill(String id, IconData icon, String label) {
    final selected = _activeTab == id;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          setState(() => _activeTab = id);
          _loadInitialTabContent();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF6366F1) : const Color(0xFF1A1D28),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? const Color(0xFF818CF8) : Colors.white12,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveTabBody() {
    switch (_activeTab) {
      case 'deep_dive':
        return _buildDeepDiveView();
      case 'recap':
        return _buildRecapView();
      case 'fact_check':
        return _buildFactCheckView();
      case 'resources':
        return _buildResourcesView();
      default:
        return _buildAskView();
    }
  }

  Widget _buildAskView() {
    final presets = widget.contextType == 'sports_match'
        ? [
            'What are the key tactical battlegrounds in this match?',
            'Explain the standings & qualification implications',
            'Who has the momentum based on recent form?',
          ]
        : widget.contextType == 'video_player'
            ? [
                'Explain what just happened in this scene without spoilers',
                'Who are the characters in this scene and what are their motives?',
                'What historical or cultural reference was just mentioned?',
              ]
            : [
                'Give me a spoiler-free introduction to ${widget.title}',
                'What is based on real history or science vs dramatized?',
                'Find books, Wikipedia articles, and academic papers on ${widget.title}',
              ];

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_sportsData != null && widget.contextType == 'sports_match')
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF171A26),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF34D399).withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _sportsData!['headline']?.toString() ?? 'Tactical Briefing',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _sportsData!['tactical_summary']?.toString() ?? '',
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              const Text(
                'QUICK QUESTIONS',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              for (final p in presets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    onTap: () => _sendQuestion(p),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A1D28),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.auto_awesome_outlined,
                            color: Color(0xFF818CF8),
                            size: 16,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              p,
                              style: const TextStyle(color: Colors.white, fontSize: 13),
                            ),
                          ),
                          const Icon(Icons.chevron_right, color: Colors.white38, size: 18),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_chatHistory.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final msg in _chatHistory)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: msg['role'] == 'user'
                          ? const Color(0xFF232842)
                          : const Color(0xFF171B2A),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: msg['role'] == 'user'
                            ? Colors.white12
                            : const Color(0xFF6366F1).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              msg['role'] == 'user'
                                  ? Icons.person_outline
                                  : Icons.auto_awesome,
                              color: msg['role'] == 'user'
                                  ? Colors.white70
                                  : const Color(0xFF818CF8),
                              size: 15,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              msg['role'] == 'user' ? 'You' : 'Vies AI',
                              style: TextStyle(
                                color: msg['role'] == 'user'
                                    ? Colors.white70
                                    : const Color(0xFF818CF8),
                                fontWeight: FontWeight.bold,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          msg['text']?.toString() ?? '',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
        // Input bar
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          decoration: const BoxDecoration(
            color: Color(0xFF141722),
            border: Border(top: BorderSide(color: Colors.white12)),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _questionController,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Ask Vies AI about ${widget.title}...',
                    hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                    filled: true,
                    fillColor: const Color(0xFF1E2231),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onSubmitted: (_) => _sendQuestion(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF6366F1),
                ),
                icon: const Icon(Icons.send, color: Colors.white, size: 18),
                onPressed: () => _sendQuestion(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDeepDiveView() {
    final dims = const [
      ('story', 'Story & Themes'),
      ('historical', 'Historical Context'),
      ('scientific', 'Science & Tech'),
      ('cultural', 'Cultural Impact'),
      ('production', 'Production Craft'),
    ];
    final d = _deepDiveData;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final dim in dims)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      dim.$2,
                      style: TextStyle(
                        fontSize: 12,
                        color: _deepDiveDimension == dim.$1
                            ? Colors.white
                            : Colors.white70,
                      ),
                    ),
                    selected: _deepDiveDimension == dim.$1,
                    selectedColor: const Color(0xFF6366F1),
                    backgroundColor: const Color(0xFF1A1D28),
                    onSelected: (_) {
                      setState(() => _deepDiveDimension = dim.$1);
                      _fetchDeepDive();
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (d != null) ...[
          Text(
            d['headline']?.toString() ?? 'Deep Dive Analysis',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            d['executive_summary']?.toString() ?? '',
            style: const TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.45),
          ),
          const SizedBox(height: 16),
          _buildBulletSection(
            'VERIFIED FACTS & REAL-WORLD FOUNDATION',
            const Color(0xFF34D399),
            (d['verified_facts'] as List?)?.map((e) => e.toString()).toList() ?? [],
          ),
          const SizedBox(height: 12),
          _buildBulletSection(
            'CREATIVE DRAMATIZATION & SYMBOLISM',
            const Color(0xFFF59E0B),
            (d['creative_interpretation'] as List?)
                    ?.map((e) => e.toString())
                    .toList() ??
                [],
          ),
          const SizedBox(height: 12),
          _buildBulletSection(
            'KEY TAKEAWAYS',
            const Color(0xFF818CF8),
            (d['key_takeaways'] as List?)?.map((e) => e.toString()).toList() ?? [],
          ),
        ],
      ],
    );
  }

  Widget _buildRecapView() {
    final r = _recapData;
    if (r == null) return const SizedBox.shrink();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFF34D399).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            r['spoiler_badge']?.toString() ?? 'Verified Spoiler-Safe',
            style: const TextStyle(
              color: Color(0xFF34D399),
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          r['heading']?.toString() ?? 'Spoiler-Safe Recap',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          r['summary']?.toString() ?? '',
          style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.45),
        ),
        const SizedBox(height: 16),
        _buildBulletSection(
          'KEY CHARACTERS & CURRENT MOTIVATIONS',
          const Color(0xFF818CF8),
          (r['key_characters'] as List?)?.map((e) => e.toString()).toList() ?? [],
        ),
        const SizedBox(height: 12),
        _buildBulletSection(
          'ACTIVE STORY THREADS TO WATCH',
          const Color(0xFFFBBF24),
          (r['unresolved_threads'] as List?)?.map((e) => e.toString()).toList() ?? [],
        ),
      ],
    );
  }

  Widget _buildFactCheckView() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _factClaimController,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Enter a scene or historical claim to fact-check...',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                  filled: true,
                  fillColor: const Color(0xFF1A1D28),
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
                backgroundColor: const Color(0xFF6366F1),
                foregroundColor: Colors.white,
              ),
              onPressed: () => _runFactCheck(),
              child: const Text('Verify'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_factCheckData == null)
          Center(
            child: TextButton.icon(
              icon: const Icon(Icons.fact_check, color: Color(0xFF818CF8)),
              label: Text(
                'Fact-Check "${widget.title}" Now',
                style: const TextStyle(color: Color(0xFF818CF8)),
              ),
              onPressed: () => _runFactCheck(),
            ),
          )
        else ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF171B2A),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF34D399).withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.verified, color: Color(0xFF34D399), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Verdict: ${_factCheckData!['verdict']} (${_factCheckData!['confidence_percentage']}% Confidence)',
                        style: const TextStyle(
                          color: Color(0xFF34D399),
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'WHAT IS SUPPORTED BY EVIDENCE:',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _factCheckData!['what_is_factual']?.toString() ?? '',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
                const SizedBox(height: 10),
                const Text(
                  'WHAT IS DRAMATIZED OR FICTIONAL:',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _factCheckData!['what_is_dramatized']?.toString() ?? '',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildResourcesView() {
    final list = (_resourcesData?['resources'] as List?) ?? [];
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      itemBuilder: (context, idx) {
        final r = Map<String, dynamic>.from(list[idx] as Map);
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF171A26),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      r['badge_label']?.toString() ?? 'Verified Source',
                      style: const TextStyle(
                        color: Color(0xFF818CF8),
                        fontSize: 10,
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
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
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
                  icon: const Icon(Icons.open_in_new, size: 14),
                  label: const Text('Open Verified Source', style: TextStyle(fontSize: 12)),
                  onPressed: () => _openVerifiedUrl(r['url']?.toString()),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBulletSection(String heading, Color accent, List<String> items) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF171A26),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: TextStyle(
              color: accent,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          for (final b in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ', style: TextStyle(color: accent, fontWeight: FontWeight.bold)),
                  Expanded(
                    child: Text(
                      b,
                      style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

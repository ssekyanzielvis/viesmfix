import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../../providers/sports_providers.dart';
import 'live_match_center_screen.dart';
import 'live_player_screen.dart';

final liveStreamsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String?>((ref, category) async {
      final api = BackendApiService.instance;
      return api.getLiveStreams(category: category);
    });

final sportsOverviewProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String?>((ref, dateStr) async {
      return BackendApiService.instance.getSportsOverview(date: dateStr);
    });

final sportsCompetitionsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
      return BackendApiService.instance.getSportsCompetitions();
    });

final mySportsHubProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      return BackendApiService.instance.getMySportsHub();
    });

final liveNewsFeedProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, categoryAndQuery) async {
      final parts = categoryAndQuery.split('|');
      final cat = parts.isNotEmpty ? parts.first : 'all';
      final q = parts.length > 1 && parts[1].trim().isNotEmpty ? parts[1].trim() : null;
      return BackendApiService.instance.getLiveNewsFeed(category: cat, query: q);
    });

class LiveHubScreen extends ConsumerStatefulWidget {
  const LiveHubScreen({super.key});

  @override
  ConsumerState<LiveHubScreen> createState() => _LiveHubScreenState();
}

class _LiveHubScreenState extends ConsumerState<LiveHubScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _initialCompetitionLeagueId = 39;
  String _initialCompetitionName = 'Premier League';

  static const List<String> _tabs = [
    'Sports Overview',
    'Live Scores',
    'Competitions',
    'My Sports',
    'Live Broadcasts',
    'Live TV',
    'Live News',
    'Events',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _jumpToCompetition(int leagueId, String name) {
    setState(() {
      _initialCompetitionLeagueId = leagueId;
      _initialCompetitionName = name;
    });
    _tabController.animateTo(2);
  }

  void _refreshAll() {
    ref.invalidate(sportsOverviewProvider);
    ref.invalidate(sportsCompetitionsProvider);
    ref.invalidate(mySportsHubProvider);
    ref.invalidate(liveStreamsProvider);
    ref.invalidate(liveNewsFeedProvider);
    ref.read(liveMatchesProvider.notifier).refresh();
    ref.read(upcomingMatchesProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E0E14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF151520),
        title: const Text(
          'Live Sports & TV',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh All Live Data',
            icon: const Icon(Icons.refresh),
            onPressed: _refreshAll,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: const Color(0xFF10B981),
          labelColor: const Color(0xFF10B981),
          unselectedLabelColor: Colors.white60,
          tabs: _tabs.map((c) => Tab(text: c)).toList(),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _SportsOverviewTab(
            onSelectCompetition: _jumpToCompetition,
            onOpenLiveScores: () => _tabController.animateTo(1),
            onOpenMySports: () => _tabController.animateTo(3),
          ),
          const _LiveScoresByCompetitionTab(),
          _CompetitionsExplorerTab(
            key: ValueKey('comp_$_initialCompetitionLeagueId'),
            initialLeagueId: _initialCompetitionLeagueId,
            initialLeagueName: _initialCompetitionName,
          ),
          const _MySportsHubTab(),
          _AdminLiveBroadcastsTab(
            onOpenLiveScores: () => _tabController.animateTo(1),
          ),
          const _LiveTvChannelsTab(),
          const _LiveNewsHubTab(),
          const _LiveEventsArenaTab(),
        ],
      ),
    );
  }
}

// ── 1. SPORTS OVERVIEW TAB ───────────────────────────────────────────────────

class _SportsOverviewTab extends ConsumerWidget {
  final void Function(int leagueId, String name) onSelectCompetition;
  final VoidCallback onOpenLiveScores;
  final VoidCallback onOpenMySports;

  const _SportsOverviewTab({
    required this.onSelectCompetition,
    required this.onOpenLiveScores,
    required this.onOpenMySports,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overviewAsync = ref.watch(sportsOverviewProvider(null));

    return overviewAsync.when(
      data: (data) {
        final featured = List<Map<String, dynamic>>.from(
          (data['featured_matches'] as List?) ?? const [],
        );
        final liveMatches = List<Map<String, dynamic>>.from(
          (data['live_matches'] as List?) ?? const [],
        );
        final todays = List<Map<String, dynamic>>.from(
          (data['todays_fixtures'] as List?) ?? const [],
        );
        final upcoming = List<Map<String, dynamic>>.from(
          (data['upcoming_matches'] as List?) ?? const [],
        );
        final results = List<Map<String, dynamic>>.from(
          (data['recent_results'] as List?) ?? const [],
        );
        final broadcasts = List<Map<String, dynamic>>.from(
          (data['available_live_broadcasts'] as List?) ?? const [],
        );
        final competitions = List<Map<String, dynamic>>.from(
          (data['popular_competitions'] as List?) ?? const [],
        );
        final freshness = data['freshness'] is Map
            ? Map<String, dynamic>.from(data['freshness'] as Map)
            : const <String, dynamic>{};
        final isStale = freshness['is_stale'] == true;

        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(sportsOverviewProvider(null));
            await ref.read(sportsOverviewProvider(null).future);
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Data Freshness Banner
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: isStale
                      ? Colors.amber.withValues(alpha: 0.12)
                      : const Color(0xFF10B981).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      isStale ? Icons.schedule : Icons.verified,
                      size: 16,
                      color: isStale ? Colors.amberAccent : const Color(0xFF10B981),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isStale
                            ? 'Showing cached fixtures & standings while daily API quota resets.'
                            : 'Live Real-Time Football Feed · ${todays.length} Matches Today (${liveMatches.length} Live)',
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ),
                    TextButton(
                      onPressed: onOpenMySports,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'My Teams',
                        style: TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Popular Competitions Ribbon (Tapping opens that league's Standings & Fixtures)
              if (competitions.isNotEmpty) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Popular Competitions',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    TextButton(
                      onPressed: () => onSelectCompetition(39, 'Premier League'),
                      child: const Text(
                        'View Standings →',
                        style: TextStyle(color: Color(0xFF10B981), fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 76,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: competitions.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (_, idx) {
                      final comp = competitions[idx];
                      final lid = (comp['league_id'] as num?)?.toInt() ??
                          int.tryParse(comp['id']?.toString() ?? '39') ??
                          39;
                      final name = (comp['name'] ?? 'League').toString();
                      final logo = (comp['logo'] ?? comp['logo_url'])?.toString();
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => onSelectCompetition(lid, name),
                        child: Container(
                          width: 155,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF181824),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Row(
                            children: [
                              if (logo != null && logo.isNotEmpty)
                                CachedNetworkImage(
                                  imageUrl: logo,
                                  width: 28,
                                  height: 28,
                                  fit: BoxFit.contain,
                                  errorWidget: (_, _, _) =>
                                      const Icon(Icons.emoji_events, color: Color(0xFF10B981), size: 22),
                                )
                              else
                                const Icon(Icons.emoji_events, color: Color(0xFF10B981), size: 22),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                    Text(
                                      (comp['country'] ?? comp['country_name'] ?? '').toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white54, fontSize: 10),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // Available Admin-Linked Live Video Broadcasts
              if (broadcasts.isNotEmpty) ...[
                Row(
                  children: [
                    const Icon(Icons.live_tv, color: Color(0xFF10B981), size: 18),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'Admin Live Video Broadcasts',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...broadcasts.take(5).map((fx) => _FixtureRowTile(fixture: fx)),
                const SizedBox(height: 16),
              ],

              // Live Matches Right Now
              if (liveMatches.isNotEmpty) ...[
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF43F5E),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Live Matches In Play (${liveMatches.length})',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...liveMatches.take(12).map((fx) => _FixtureRowTile(fixture: fx)),
                const SizedBox(height: 16),
              ],

              // Featured Matches
              if (featured.isNotEmpty) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Featured Matches',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    TextButton(
                      onPressed: onOpenLiveScores,
                      child: const Text(
                        'All Scores →',
                        style: TextStyle(color: Color(0xFF10B981), fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ...featured.take(10).map((fx) => _FixtureRowTile(fixture: fx)),
                const SizedBox(height: 16),
              ],

              // Upcoming Matches
              if (upcoming.isNotEmpty) ...[
                const Text(
                  'Today\'s Upcoming Fixtures',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 10),
                ...upcoming.take(15).map((fx) => _FixtureRowTile(fixture: fx)),
                const SizedBox(height: 16),
              ],

              // Recent Results
              if (results.isNotEmpty) ...[
                const Text(
                  'Completed Results',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 10),
                ...results.take(12).map((fx) => _FixtureRowTile(fixture: fx)),
              ],
            ],
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text('Could not load Sports Overview: $e', style: const TextStyle(color: Colors.white54)),
      ),
    );
  }
}

// ── 2. LIVE SCORES BY COMPETITION & DATE TAB ─────────────────────────────────

class _LiveScoresByCompetitionTab extends ConsumerStatefulWidget {
  const _LiveScoresByCompetitionTab();

  @override
  ConsumerState<_LiveScoresByCompetitionTab> createState() =>
      _LiveScoresByCompetitionTabState();
}

class _LiveScoresByCompetitionTabState
    extends ConsumerState<_LiveScoresByCompetitionTab> {
  String _selectedDate = DateTime.now().toUtc().toIso8601String().split('T').first;
  bool _liveOnly = false;
  int _selectedLeagueFilter = 0; // 0 = All Competitions

  List<Map<String, String>> get _dateStrip {
    final now = DateTime.now().toUtc();
    return [
      {'label': 'Yesterday', 'date': now.subtract(const Duration(days: 1)).toIso8601String().split('T').first},
      {'label': 'Today', 'date': now.toIso8601String().split('T').first},
      {'label': 'Tomorrow', 'date': now.add(const Duration(days: 1)).toIso8601String().split('T').first},
    ];
  }

  Future<void> _pickCustomDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_selectedDate) ?? now,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now.add(const Duration(days: 60)),
    );
    if (picked != null && mounted) {
      setState(() {
        _liveOnly = false;
        _selectedDate = picked.toIso8601String().split('T').first;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(sportsOverviewProvider(_selectedDate));

    return Column(
      children: [
        // Date & Live Filter Strip (Horizontally scrollable — never overflows)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: const Color(0xFF151520),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ..._dateStrip.map((d) {
                  final isSelected = !_liveOnly && _selectedDate == d['date'];
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(d['label']!, style: const TextStyle(fontSize: 12)),
                      selected: isSelected,
                      selectedColor: const Color(0xFF10B981),
                      onSelected: (_) {
                        setState(() {
                          _liveOnly = false;
                          _selectedDate = d['date']!;
                        });
                      },
                    ),
                  );
                }),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.calendar_month, size: 15, color: Color(0xFF10B981)),
                    label: Text(
                      _dateStrip.any((d) => d['date'] == _selectedDate) ? 'Date' : _selectedDate,
                      style: const TextStyle(fontSize: 11),
                    ),
                    onPressed: _pickCustomDate,
                  ),
                ),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: const Text(
                    'LIVE ONLY',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  selected: _liveOnly,
                  selectedColor: const Color(0xFFF43F5E),
                  onSelected: (v) => setState(() => _liveOnly = v),
                ),
              ],
            ),
          ),
        ),

        Expanded(
          child: overviewAsync.when(
            data: (data) {
              final rawGroups = List<Map<String, dynamic>>.from(
                (data['competition_groups'] as List?) ?? const [],
              );
              final flatMatches = List<Map<String, dynamic>>.from(
                (_liveOnly ? data['live_matches'] : data['todays_fixtures']) as List? ?? const [],
              );

              final groups = _selectedLeagueFilter == 0
                  ? rawGroups
                  : rawGroups
                      .where((g) => (g['league_id'] as num?)?.toInt() == _selectedLeagueFilter)
                      .toList();

              if (flatMatches.isEmpty && groups.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.sports_soccer, size: 48, color: Colors.white24),
                        const SizedBox(height: 12),
                        Text(
                          _liveOnly
                              ? 'No live matches in play at this exact minute.'
                              : 'No fixtures scheduled for $_selectedDate.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold),
                        ),
                        if (_liveOnly) ...[
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: () => setState(() => _liveOnly = false),
                            child: const Text('Show All Fixtures Today'),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }

              return Column(
                children: [
                  if (rawGroups.length > 1 && !_liveOnly)
                    Container(
                      height: 44,
                      color: const Color(0xFF12121A),
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text('All (${flatMatches.length})', style: const TextStyle(fontSize: 11)),
                              selected: _selectedLeagueFilter == 0,
                              selectedColor: const Color(0xFF10B981),
                              onSelected: (_) => setState(() => _selectedLeagueFilter = 0),
                            ),
                          ),
                          ...rawGroups.map((g) {
                            final lid = (g['league_id'] as num?)?.toInt() ?? 0;
                            final gMatches = (g['matches'] as List?) ?? const [];
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  '${g['name']} (${gMatches.length})',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                selected: _selectedLeagueFilter == lid,
                                selectedColor: const Color(0xFF10B981),
                                onSelected: (_) => setState(() => _selectedLeagueFilter = lid),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  Expanded(
                    child: (_liveOnly || groups.isEmpty)
                        ? ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: flatMatches.length,
                            itemBuilder: (_, idx) => _FixtureRowTile(fixture: flatMatches[idx]),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: groups.length,
                            itemBuilder: (_, idx) {
                              final grp = groups[idx];
                              final matches = List<Map<String, dynamic>>.from(
                                (grp['matches'] as List?) ?? const [],
                              );
                              if (matches.isEmpty) return const SizedBox.shrink();
                              return Container(
                                margin: const EdgeInsets.only(bottom: 18),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        if (grp['logo'] != null && grp['logo'].toString().isNotEmpty)
                                          CachedNetworkImage(
                                            imageUrl: grp['logo'].toString(),
                                            width: 20,
                                            height: 20,
                                            errorWidget: (_, _, _) =>
                                                const Icon(Icons.emoji_events, size: 18, color: Color(0xFF10B981)),
                                          )
                                        else
                                          const Icon(Icons.emoji_events, size: 18, color: Color(0xFF10B981)),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            '${grp['name']} (${grp['country'] ?? 'World'})',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${matches.length} matches',
                                          style: const TextStyle(color: Colors.white38, fontSize: 11),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    ...matches.map((m) => _FixtureRowTile(fixture: m)),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
          ),
        ),
      ],
    );
  }
}

// ── 3. COMPETITIONS EXPLORER TAB ─────────────────────────────────────────────

class _CompetitionsExplorerTab extends ConsumerStatefulWidget {
  final int initialLeagueId;
  final String initialLeagueName;

  const _CompetitionsExplorerTab({
    super.key,
    this.initialLeagueId = 39,
    this.initialLeagueName = 'Premier League',
  });

  @override
  ConsumerState<_CompetitionsExplorerTab> createState() =>
      _CompetitionsExplorerTabState();
}

class _CompetitionsExplorerTabState
    extends ConsumerState<_CompetitionsExplorerTab> {
  late int _selectedLeagueId;
  late String _selectedLeagueName;
  int _subViewIndex = 0; // 0: Standings, 1: Fixtures & Results, 2: Clubs & Stats
  bool _loadingDetail = false;
  Map<String, dynamic>? _detail;

  @override
  void initState() {
    super.initState();
    _selectedLeagueId = widget.initialLeagueId;
    _selectedLeagueName = widget.initialLeagueName;
    _loadLeagueDetail(_selectedLeagueId, _selectedLeagueName);
  }

  Future<void> _loadLeagueDetail(int leagueId, String name) async {
    setState(() {
      _selectedLeagueId = leagueId;
      _selectedLeagueName = name;
      _loadingDetail = true;
    });
    final res = await BackendApiService.instance.getSportsCompetitionDetail(leagueId);
    if (!mounted) return;
    setState(() {
      _detail = res;
      _loadingDetail = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final compsAsync = ref.watch(sportsCompetitionsProvider);
    final standingsGroups = (_detail?['standings'] is List) ? (_detail!['standings'] as List) : const [];
    final firstTable = (standingsGroups.isNotEmpty && standingsGroups.first is List)
        ? (standingsGroups.first as List)
        : standingsGroups;
    final compFixtures = (_detail?['fixtures'] is List)
        ? List<Map<String, dynamic>>.from((_detail!['fixtures'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)))
        : const <Map<String, dynamic>>[];
    final compResults = (_detail?['results'] is List)
        ? List<Map<String, dynamic>>.from((_detail!['results'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)))
        : const <Map<String, dynamic>>[];
    final compTeams = (_detail?['teams'] is List)
        ? List<Map<String, dynamic>>.from((_detail!['teams'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)))
        : const <Map<String, dynamic>>[];

    return Column(
      children: [
        // Competition Selector Bar
        compsAsync.when(
          data: (comps) => Container(
            height: 54,
            color: const Color(0xFF151520),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              scrollDirection: Axis.horizontal,
              itemCount: comps.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final c = comps[idx];
                final lid = (c['league_id'] as num?)?.toInt() ??
                    int.tryParse(c['id']?.toString() ?? '39') ??
                    39;
                final name = (c['name'] ?? 'League').toString();
                final isSelected = lid == _selectedLeagueId;
                return ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(name, style: const TextStyle(fontSize: 12)),
                  selected: isSelected,
                  selectedColor: const Color(0xFF10B981),
                  onSelected: (_) => _loadLeagueDetail(lid, name),
                );
              },
            ),
          ),
          loading: () => const SizedBox(height: 54),
          error: (_, _) => const SizedBox.shrink(),
        ),

        // Sub-Tab Switcher: Standings | Fixtures & Results | Clubs
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: const Color(0xFF12121A),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildSubTabChip(0, Icons.format_list_numbered, 'League Table (${firstTable.length})'),
                const SizedBox(width: 8),
                _buildSubTabChip(1, Icons.event_note, 'Fixtures & Results (${compFixtures.length + compResults.length})'),
                const SizedBox(width: 8),
                _buildSubTabChip(2, Icons.shield_outlined, 'Clubs (${compTeams.isNotEmpty ? compTeams.length : firstTable.length})'),
              ],
            ),
          ),
        ),

        Expanded(
          child: _loadingDetail
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: () => _loadLeagueDetail(_selectedLeagueId, _selectedLeagueName),
                  child: _subViewIndex == 0
                      ? _buildStandingsTable(firstTable)
                      : (_subViewIndex == 1
                          ? _buildCompetitionFixturesView(compFixtures, compResults)
                          : _buildCompetitionClubsView(compTeams, firstTable)),
                ),
        ),
      ],
    );
  }

  Widget _buildSubTabChip(int idx, IconData icon, String label) {
    final selected = _subViewIndex == idx;
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      avatar: Icon(icon, size: 15, color: selected ? Colors.black : Colors.white70),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          color: selected ? Colors.black : Colors.white70,
        ),
      ),
      selected: selected,
      selectedColor: const Color(0xFF10B981),
      onSelected: (_) => setState(() => _subViewIndex = idx),
    );
  }

  Widget _buildStandingsTable(List<dynamic> firstTable) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                '$_selectedLeagueName — 2025/26 Standings',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
            const Text(
              'P   W   D   L   GD   PTS',
              style: TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (firstTable.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF181824),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              ' Knockout tournament stage — switch to "Fixtures & Results" to view matchday ties.',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
          )
        else
          ...firstTable.whereType<Map>().map((row) {
            final team = (row['team'] as Map?) ?? const {};
            final allStats = (row['all'] as Map?) ?? const {};
            final logoUrl = team['logo']?.toString();
            final rank = (row['rank'] as num?)?.toInt() ?? 0;
            final played = allStats['played'] ?? 0;
            final win = allStats['win'] ?? 0;
            final draw = allStats['draw'] ?? 0;
            final lose = allStats['lose'] ?? 0;
            final gd = row['goalsDiff'] ?? 0;
            final pts = row['points'] ?? 0;

            Color rankColor = Colors.white70;
            if (rank >= 1 && rank <= 4) {
              rankColor = const Color(0xFF10B981);
            } else if (rank == 5 || rank == 6) {
              rankColor = Colors.blueAccent;
            } else if (rank >= 18) {
              rankColor = const Color(0xFFF43F5E);
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF181824),
                borderRadius: BorderRadius.circular(10),
                border: Border(
                  left: BorderSide(color: rankColor, width: 3),
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '$rank',
                      style: TextStyle(color: rankColor, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                  if (logoUrl != null && logoUrl.isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: logoUrl,
                      width: 22,
                      height: 22,
                      errorWidget: (_, _, _) =>
                          const Icon(Icons.shield_outlined, size: 18, color: Colors.white54),
                    )
                  else
                    const Icon(Icons.shield_outlined, size: 18, color: Colors.white54),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (team['name'] ?? 'Club').toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$played   $win   $draw   $lose   ${(gd is num && gd > 0) ? '+$gd' : gd}',
                    style: const TextStyle(color: Colors.white60, fontSize: 11),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 30,
                    child: Text(
                      '$pts',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: Color(0xFF10B981),
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildCompetitionFixturesView(
    List<Map<String, dynamic>> fixtures,
    List<Map<String, dynamic>> results,
  ) {
    if (fixtures.isEmpty && results.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No scheduled fixtures in the current matchweek window for this competition.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (fixtures.isNotEmpty) ...[
          Text(
            '$_selectedLeagueName — Upcoming & Live Matches',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 10),
          ...fixtures.map((fx) => _FixtureRowTile(fixture: fx)),
          const SizedBox(height: 16),
        ],
        if (results.isNotEmpty) ...[
          Text(
            '$_selectedLeagueName — Recent Results',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 10),
          ...results.map((fx) => _FixtureRowTile(fixture: fx)),
        ],
      ],
    );
  }

  Widget _buildCompetitionClubsView(
    List<Map<String, dynamic>> teams,
    List<dynamic> standingsRows,
  ) {
    final clubs = teams.isNotEmpty
        ? teams
        : standingsRows
            .whereType<Map>()
            .map((r) {
              final t = (r['team'] as Map?) ?? const {};
              final all = (r['all'] as Map?) ?? const {};
              final goals = (all['goals'] as Map?) ?? const {};
              return <String, dynamic>{
                'id': t['id'] ?? 0,
                'name': t['name'] ?? 'Club',
                'logo': t['logo'] ?? '',
                'rank': r['rank'] ?? 0,
                'points': r['points'] ?? 0,
                'played': all['played'] ?? 0,
                'goals_for': goals['for'] ?? 0,
                'goals_against': goals['against'] ?? 0,
              };
            })
            .toList();

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: clubs.length,
      itemBuilder: (_, idx) {
        final club = clubs[idx];
        final logo = club['logo']?.toString();
        final name = (club['name'] ?? 'Club').toString();
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF181824),
            borderRadius: BorderRadius.circular(12),
          ),
          child: ListTile(
            leading: (logo != null && logo.isNotEmpty)
                ? CachedNetworkImage(
                    imageUrl: logo,
                    width: 34,
                    height: 34,
                    errorWidget: (_, _, _) => const Icon(Icons.shield, color: Color(0xFF10B981)),
                  )
                : const Icon(Icons.shield, color: Color(0xFF10B981)),
            title: Text(
              name,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
            ),
            subtitle: Text(
              'Rank #${club['rank'] ?? idx + 1} · ${club['points'] ?? 0} pts · GF: ${club['goals_for'] ?? 0} / GA: ${club['goals_against'] ?? 0}',
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
            trailing: TextButton.icon(
              onPressed: () async {
                final hub = await BackendApiService.instance.getMySportsHub();
                final prefs = Map<String, dynamic>.from((hub['preferences'] as Map?) ?? {});
                final favMeta = List<Map<String, dynamic>>.from(
                  ((prefs['favorite_teams_meta'] as List?) ?? const [])
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e)),
                );
                if (!favMeta.any((t) => t['name'].toString().toLowerCase() == name.toLowerCase())) {
                  favMeta.add({
                    'id': club['id'] ?? DateTime.now().millisecondsSinceEpoch,
                    'name': name,
                    'league': _selectedLeagueName,
                    'country': '',
                    'logo': logo ?? '',
                  });
                  await BackendApiService.instance.updateMySportsPreferences({
                    'favorite_teams_meta': favMeta,
                    'favorite_team_ids': favMeta.map((e) => e['id']).toList(),
                  });
                  ref.invalidate(mySportsHubProvider);
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Added $name to your Favorite Teams in My Sports!'),
                      backgroundColor: const Color(0xFF10B981),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.star_border, size: 16, color: Color(0xFF10B981)),
              label: const Text('Follow', style: TextStyle(color: Color(0xFF10B981), fontSize: 12)),
            ),
          ),
        );
      },
    );
  }
}

// ── 4. MY SPORTS HUB TAB (FAVORITE TEAMS, FOLLOWED COMPETITIONS, REMINDERS) ──

class _MySportsHubTab extends ConsumerStatefulWidget {
  const _MySportsHubTab();

  @override
  ConsumerState<_MySportsHubTab> createState() => _MySportsHubTabState();
}

class _MySportsHubTabState extends ConsumerState<_MySportsHubTab> {
  List<Map<String, dynamic>>? _localFavTeams;
  Set<int>? _localFollowedLeagues;
  Map<String, dynamic>? _localPrefs;
  List<Map<String, dynamic>>? _localReminders;
  int? _activeLeagueFilterId;
  String? _activeTeamFilterName;

  List<Map<String, dynamic>> _computeFilteredFeed({
    required List<Map<String, dynamic>> allToday,
    required List<Map<String, dynamic>> favTeams,
    required Set<int> followedLeagueIds,
    required List<Map<String, dynamic>> defaultPersonalized,
  }) {
    if (_activeTeamFilterName != null && _activeTeamFilterName!.isNotEmpty) {
      final tLow = _activeTeamFilterName!.toLowerCase().trim();
      return allToday.where((fx) {
        final h = (fx['home_team'] ?? '').toString().toLowerCase();
        final a = (fx['away_team'] ?? '').toString().toLowerCase();
        return h.contains(tLow) || tLow.contains(h) || a.contains(tLow) || tLow.contains(a);
      }).toList();
    }

    if (_activeLeagueFilterId != null && _activeLeagueFilterId! > 0) {
      return allToday.where((fx) {
        final lg = (fx['league'] is Map)
            ? Map<String, dynamic>.from(fx['league'] as Map)
            : const <String, dynamic>{};
        final lid = (lg['league_id'] as num?)?.toInt() ??
            int.tryParse((lg['id'] ?? '0').toString()) ??
            0;
        return lid == _activeLeagueFilterId;
      }).toList();
    }

    if (allToday.isEmpty) return defaultPersonalized;

    final favNames = favTeams
        .map((t) => (t['name'] ?? '').toString().toLowerCase().trim())
        .where((s) => s.isNotEmpty)
        .toSet();

    final favMatches = allToday.where((fx) {
      final h = (fx['home_team'] ?? '').toString().toLowerCase();
      final a = (fx['away_team'] ?? '').toString().toLowerCase();
      return favNames.any(
        (fn) => h.contains(fn) || fn.contains(h) || a.contains(fn) || fn.contains(a),
      );
    }).toList();

    final leagueMatches = allToday.where((fx) {
      final lg = (fx['league'] is Map)
          ? Map<String, dynamic>.from(fx['league'] as Map)
          : const <String, dynamic>{};
      final lid = (lg['league_id'] as num?)?.toInt() ??
          int.tryParse((lg['id'] ?? '0').toString()) ??
          0;
      return followedLeagueIds.contains(lid);
    }).toList();

    final combined = <Map<String, dynamic>>[
      ...favMatches,
      ...leagueMatches.where(
        (m) => !favMatches.any((f) => f['fixture_id'] == m['fixture_id']),
      ),
    ];
    return combined.isNotEmpty ? combined : allToday.take(15).toList();
  }

  @override
  Widget build(BuildContext context) {
    final mySportsAsync = ref.watch(mySportsHubProvider);
    final compsAsync = ref.watch(sportsCompetitionsProvider);

    return mySportsAsync.when(
      data: (data) {
        final serverPrefs = data['preferences'] is Map
            ? Map<String, dynamic>.from(data['preferences'] as Map)
            : const <String, dynamic>{};
        final prefs = _localPrefs ?? serverPrefs;

        final favTeams = _localFavTeams ??
            List<Map<String, dynamic>>.from(
              ((prefs['favorite_teams_meta'] as List?) ?? const [])
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e)),
            );

        final followedLeagueIds = _localFollowedLeagues ??
            ((prefs['followed_league_ids'] as List?) ?? const [])
                .map((e) => int.tryParse(e.toString()) ?? 0)
                .where((id) => id > 0)
                .toSet();

        final reminders = _localReminders ??
            List<Map<String, dynamic>>.from(
              (data['reminders'] as List?) ?? const [],
            );

        final allToday = List<Map<String, dynamic>>.from(
          (data['all_today_fixtures'] as List?) ??
              (data['personalized_fixtures'] as List?) ??
              const [],
        );
        final defaultPersonalized = List<Map<String, dynamic>>.from(
          (data['personalized_fixtures'] as List?) ?? const [],
        );

        final personalized = _computeFilteredFeed(
          allToday: allToday,
          favTeams: favTeams,
          followedLeagueIds: followedLeagueIds,
          defaultPersonalized: defaultPersonalized,
        );

        return RefreshIndicator(
          onRefresh: () async {
            setState(() {
              _localFavTeams = null;
              _localFollowedLeagues = null;
              _localPrefs = null;
              _localReminders = null;
            });
            await BackendApiService.instance.getMySportsHub(forceRefresh: true);
            ref.invalidate(mySportsHubProvider);
            await ref.read(mySportsHubProvider.future);
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // 1. FAVORITE TEAMS SECTION
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Flexible(
                    child: Text(
                      'My Favorite Teams',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    onPressed: () => _showManageFavoriteTeamsSheet(context, favTeams),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text(
                      'Add / Manage Teams',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (favTeams.isEmpty)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _showManageFavoriteTeamsSheet(context, favTeams),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF181824),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.add_circle_outline, color: Color(0xFF10B981)),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Tap here or "Add / Manage Teams" to pick your favorite clubs and track their live scores & upcoming matches.',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SizedBox(
                  height: 104,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: favTeams.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (_, idx) {
                      final t = favTeams[idx];
                      final logo = t['logo']?.toString();
                      final name = (t['name'] ?? 'Club').toString();
                      final isTeamFiltered = _activeTeamFilterName != null &&
                          _activeTeamFilterName!.toLowerCase() == name.toLowerCase();
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          setState(() {
                            if (isTeamFiltered) {
                              _activeTeamFilterName = null;
                            } else {
                              _activeTeamFilterName = name;
                              _activeLeagueFilterId = null;
                            }
                          });
                        },
                        child: Container(
                          width: 158,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isTeamFiltered
                                ? const Color(0xFF10B981).withValues(alpha: 0.18)
                                : const Color(0xFF181824),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isTeamFiltered
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFF10B981).withValues(alpha: 0.35),
                              width: isTeamFiltered ? 1.5 : 1.0,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  if (logo != null && logo.isNotEmpty)
                                    CachedNetworkImage(
                                      imageUrl: logo,
                                      width: 28,
                                      height: 28,
                                      errorWidget: (_, _, _) => const Icon(
                                        Icons.shield,
                                        color: Color(0xFF10B981),
                                        size: 24,
                                      ),
                                    )
                                  else
                                    const Icon(
                                      Icons.shield,
                                      color: Color(0xFF10B981),
                                      size: 24,
                                    ),
                                  const Spacer(),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () async {
                                      final updated = List<Map<String, dynamic>>.from(favTeams)
                                        ..removeAt(idx);
                                      setState(() {
                                        _localFavTeams = updated;
                                        if (_activeTeamFilterName?.toLowerCase() ==
                                            name.toLowerCase()) {
                                          _activeTeamFilterName = null;
                                        }
                                      });
                                      await BackendApiService.instance.updateMySportsPreferences({
                                        'favorite_teams_meta': updated,
                                        'favorite_team_ids': updated.map((e) => e['id']).toList(),
                                      });
                                    },
                                    child: const Padding(
                                      padding: EdgeInsets.all(4.0),
                                      child: Icon(Icons.close, size: 16, color: Colors.white54),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                (t['league'] ?? 'Football').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white54, fontSize: 10),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 22),

              // 2. FOLLOWED COMPETITIONS SECTION
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Followed Competitions',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    '${followedLeagueIds.length} followed',
                    style: const TextStyle(
                      color: Color(0xFF10B981),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Tap any competition chip to follow or unfollow it and update your personalized feed below.',
                style: TextStyle(color: Colors.white54, fontSize: 11.5),
              ),
              const SizedBox(height: 10),
              compsAsync.when(
                data: (comps) => Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: comps.map((c) {
                    final rawLid = c['league_id'] ?? c['id'];
                    final lid = (rawLid is num)
                        ? rawLid.toInt()
                        : (int.tryParse(rawLid?.toString() ?? '0') ?? 0);
                    final cName = (c['name'] ?? 'League').toString();
                    final isFollowed = followedLeagueIds.contains(lid);
                    return FilterChip(
                      visualDensity: VisualDensity.compact,
                      checkmarkColor: Colors.black,
                      selectedColor: const Color(0xFF10B981),
                      backgroundColor: const Color(0xFF181824),
                      side: BorderSide(
                        color: isFollowed
                            ? const Color(0xFF10B981)
                            : Colors.white24,
                      ),
                      label: Text(
                        cName,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: isFollowed ? FontWeight.bold : FontWeight.normal,
                          color: isFollowed ? Colors.black : Colors.white,
                        ),
                      ),
                      selected: isFollowed,
                      onSelected: (val) async {
                        final updated = Set<int>.from(followedLeagueIds);
                        if (val) {
                          updated.add(lid);
                        } else {
                          updated.remove(lid);
                          if (_activeLeagueFilterId == lid) {
                            _activeLeagueFilterId = null;
                          }
                        }
                        setState(() {
                          _localFollowedLeagues = updated;
                        });
                        await BackendApiService.instance.updateMySportsPreferences({
                          'followed_league_ids': updated.toList(),
                        });
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).clearSnackBars();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                val
                                    ? 'Following $cName — feed updated!'
                                    : 'Unfollowed $cName.',
                              ),
                              backgroundColor: val
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFF27273A),
                              duration: const Duration(milliseconds: 1400),
                            ),
                          );
                        }
                      },
                    );
                  }).toList(),
                ),
                loading: () => const SizedBox(height: 36),
                error: (_, _) => const SizedBox.shrink(),
              ),
              const SizedBox(height: 22),

              // 3. ACTIVE MATCH REMINDERS SECTION
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Active Match Reminders (${reminders.length})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (reminders.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF181824),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.notifications_none, color: Colors.white54, size: 20),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Tap the bell icon on any upcoming fixture card to receive a 15-minute kickoff alert.',
                          style: TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                )
              else
                ...reminders.map(
                  (r) => Card(
                    color: const Color(0xFF181824),
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: const Icon(
                        Icons.notifications_active,
                        color: Color(0xFF10B981),
                      ),
                      title: Text(
                        (r['match_title'] ?? 'Match #${r['fixture_id']}').toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        'Kickoff: ${(r['kickoff_at'] ?? '').toString().replaceFirst('T', ' ').split('.').first} UTC',
                        style: const TextStyle(color: Colors.white54, fontSize: 11),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.white54),
                        onPressed: () async {
                          final fid = (r['fixture_id'] as num?)?.toInt();
                          if (fid != null) {
                            final updatedRem = List<Map<String, dynamic>>.from(reminders)
                              ..removeWhere((item) => (item['fixture_id'] as num?)?.toInt() == fid);
                            setState(() => _localReminders = updatedRem);
                            await BackendApiService.instance.toggleSportsMatchReminder(
                              fid,
                              enable: false,
                            );
                          }
                        },
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 22),

              // 4. PERSONALIZED FIXTURES FEED
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      _activeTeamFilterName != null
                          ? '$_activeTeamFilterName Matches (${personalized.length})'
                          : 'My Teams & Followed Leagues Feed (${personalized.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  if (_activeTeamFilterName != null || _activeLeagueFilterId != null)
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _activeTeamFilterName = null;
                          _activeLeagueFilterId = null;
                        });
                      },
                      child: const Text(
                        'Show All',
                        style: TextStyle(color: Color(0xFF10B981), fontSize: 12),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (personalized.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF181824),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'No matches scheduled today for your selected team or competition filter.',
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                )
              else
                ...personalized.map((fx) => _FixtureRowTile(fixture: fx)),

              const SizedBox(height: 20),

              // 5. NOTIFICATION ALERT PREFERENCES
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF181824),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Sports Alert Preferences',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildPrefSwitch(prefs, 'notify_kickoff', 'Kickoff Reminders (15m before start)'),
                    _buildPrefSwitch(prefs, 'notify_goals', 'Live Goal Alerts'),
                    _buildPrefSwitch(prefs, 'notify_red_cards', 'Red Card Alerts'),
                    _buildPrefSwitch(prefs, 'notify_fulltime', 'Final Score Notifications'),
                  ],
                ),
              ),
            ],
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }

  void _showManageFavoriteTeamsSheet(
    BuildContext context,
    List<Map<String, dynamic>> currentFavorites,
  ) {
    final catalog = BackendApiService.instance.getPopularClubsCatalog();
    final TextEditingController searchCtrl = TextEditingController();
    String search = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        final favList = List<Map<String, dynamic>>.from(currentFavorites);
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final q = search.trim();
            final qLow = q.toLowerCase();
            final filtered = qLow.isEmpty
                ? catalog
                : catalog
                    .where((c) =>
                        c['name'].toString().toLowerCase().contains(qLow) ||
                        c['league'].toString().toLowerCase().contains(qLow) ||
                        c['country'].toString().toLowerCase().contains(qLow))
                    .toList();

            final exactExists = qLow.isNotEmpty &&
                catalog.any((c) => c['name'].toString().toLowerCase() == qLow);

            Future<void> toggleClub(Map<String, dynamic> club) async {
              final name = club['name'].toString();
              final isFav = favList.any(
                (f) => f['name'].toString().toLowerCase() == name.toLowerCase(),
              );
              setSheetState(() {
                if (isFav) {
                  favList.removeWhere(
                    (f) => f['name'].toString().toLowerCase() == name.toLowerCase(),
                  );
                } else {
                  favList.insert(0, club);
                }
              });
              setState(() {
                _localFavTeams = List<Map<String, dynamic>>.from(favList);
              });
              await BackendApiService.instance.updateMySportsPreferences({
                'favorite_teams_meta': favList,
                'favorite_team_ids': favList.map((e) => e['id']).toList(),
              });
            }

            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
            return Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.80,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Add / Manage Favorite Teams',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                              Text(
                                '${favList.length} team(s) selected · Tap any row to add or remove',
                                style: const TextStyle(
                                  color: Color(0xFF10B981),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF10B981),
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                            ),
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text(
                              'Done',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: searchCtrl,
                        style: const TextStyle(color: Colors.white),
                        onChanged: (v) => setSheetState(() => search = v),
                        decoration: InputDecoration(
                          hintText:
                              'Search or type any club name (e.g. Arsenal, Como, Vipers)...',
                          hintStyle: const TextStyle(
                            color: Colors.white38,
                            fontSize: 13,
                          ),
                          prefixIcon: const Icon(
                            Icons.search,
                            color: Colors.white54,
                          ),
                          suffixIcon: search.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.clear,
                                    color: Colors.white54,
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    searchCtrl.clear();
                                    setSheetState(() => search = '');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: Colors.white10,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Allow adding any custom club typed by the user immediately
                      if (q.length >= 2 && !exactExists)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFF10B981).withValues(alpha: 0.4),
                            ),
                          ),
                          child: ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFF10B981),
                              child: Icon(Icons.add, color: Colors.black),
                            ),
                            title: Text(
                              'Add "$q" to My Favorite Teams',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                              ),
                            ),
                            subtitle: const Text(
                              'Track live scores & fixtures for this team',
                              style: TextStyle(color: Colors.white70, fontSize: 11.5),
                            ),
                            onTap: () async {
                              await toggleClub({
                                'id': q.toLowerCase().hashCode.abs(),
                                'name': q,
                                'league': 'Global Football',
                                'country': 'International',
                                'logo': '',
                              });
                              searchCtrl.clear();
                              setSheetState(() => search = '');
                            },
                          ),
                        ),
                      Expanded(
                        child: ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final club = filtered[i];
                            final name = club['name'].toString();
                            final logo = club['logo']?.toString() ?? '';
                            final isFav = favList.any(
                              (f) =>
                                  f['name'].toString().toLowerCase() ==
                                  name.toLowerCase(),
                            );
                            return Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              decoration: BoxDecoration(
                                color: isFav
                                    ? const Color(0xFF10B981).withValues(alpha: 0.12)
                                    : const Color(0xFF1C1C2A),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isFav
                                      ? const Color(0xFF10B981).withValues(alpha: 0.5)
                                      : Colors.white10,
                                ),
                              ),
                              child: ListTile(
                                onTap: () => toggleClub(club),
                                leading: logo.isNotEmpty
                                    ? CachedNetworkImage(
                                        imageUrl: logo,
                                        width: 32,
                                        height: 32,
                                        errorWidget: (_, _, _) => const Icon(
                                          Icons.shield,
                                          color: Color(0xFF10B981),
                                        ),
                                      )
                                    : const Icon(
                                        Icons.shield,
                                        color: Color(0xFF10B981),
                                      ),
                                title: Text(
                                  name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                subtitle: Text(
                                  '${club['league']} · ${club['country']}',
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                  ),
                                ),
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isFav
                                        ? const Color(0xFF10B981)
                                        : Colors.white10,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        isFav ? Icons.check : Icons.add,
                                        size: 14,
                                        color: isFav ? Colors.black : Colors.white,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        isFav ? 'Following' : 'Follow',
                                        style: TextStyle(
                                          color: isFav ? Colors.black : Colors.white,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPrefSwitch(
    Map<String, dynamic> prefs,
    String key,
    String label,
  ) {
    final current = prefs[key] != false;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      activeThumbColor: const Color(0xFF10B981),
      title: Text(
        label,
        style: const TextStyle(color: Colors.white, fontSize: 13),
      ),
      value: current,
      onChanged: (v) async {
        setState(() {
          _localPrefs = {...prefs, key: v};
        });
        await BackendApiService.instance.updateMySportsPreferences({key: v});
      },
    );
  }
}

// ── 5. ADMIN LIVE BROADCASTS TAB ("lives are to be from links provided by the admin") ──

class _AdminLiveBroadcastsTab extends ConsumerWidget {
  final VoidCallback onOpenLiveScores;
  const _AdminLiveBroadcastsTab({required this.onOpenLiveScores});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streamsAsync = ref.watch(liveStreamsProvider('Live Sports'));
    final overviewAsync = ref.watch(sportsOverviewProvider(null));

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(liveStreamsProvider('Live Sports'));
        ref.invalidate(sportsOverviewProvider(null));
        await ref.read(liveStreamsProvider('Live Sports').future);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF181824),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
            ),
            child: const Row(
              children: [
                Icon(Icons.verified_user, color: Color(0xFF10B981), size: 22),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Official Admin Broadcast Feed: Only live stream links published by the ViesMFlix Administrator appear here.',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          streamsAsync.when(
            data: (adminStreams) {
              if (adminStreams.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF181824),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.live_tv, size: 48, color: Colors.white24),
                      const SizedBox(height: 12),
                      const Text(
                        'No Admin Live Broadcast Links Active Right Now',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'When an administrator links an HLS/MP4 stream URL to a match in the Admin CMS (Live Programming or Sports Broadcast Control Center), it becomes playable here immediately.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                      const SizedBox(height: 14),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.black,
                        ),
                        onPressed: onOpenLiveScores,
                        icon: const Icon(Icons.sports_soccer, size: 16),
                        label: const Text('Follow Real-Time Live Scores & Match Centre'),
                      ),
                    ],
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Active Admin Live Broadcasts (${adminStreams.length})',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 10),
                  ...adminStreams.map((stream) => _buildAdminStreamCard(context, stream)),
                ],
              );
            },
            loading: () => const Center(child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            )),
            error: (e, _) => Text('Error loading broadcasts: $e', style: const TextStyle(color: Colors.white54)),
          ),

          const SizedBox(height: 24),
          overviewAsync.when(
            data: (data) {
              final todays = List<Map<String, dynamic>>.from(
                (data['todays_fixtures'] as List?) ?? const [],
              );
              if (todays.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Today\'s Match Centre & Broadcast Status',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 10),
                  ...todays.take(15).map((fx) => _FixtureRowTile(fixture: fx)),
                ],
              );
            },
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildAdminStreamCard(BuildContext context, Map<String, dynamic> stream) {
    final rawUrl = (stream['stream_url'] ?? '').toString().trim();
    final isLive = stream['status'] == 'live';
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF181824),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.45)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => LivePlayerScreen(
                streamId: stream['id'].toString(),
                title: (stream['title'] ?? 'Live Broadcast').toString(),
                streamUrl: rawUrl,
                viewerCount: (stream['viewer_count'] as num?)?.toInt() ?? 0,
                isLive: isLive,
                homeTeam: stream['home_team'] as String?,
                awayTeam: stream['away_team'] as String?,
                homeScore: (stream['home_score'] as num?)?.toInt(),
                awayScore: (stream['away_score'] as num?)?.toInt(),
                leagueName: stream['league'] as String?,
                matchStatus: stream['match_status'] as String?,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 68,
                height: 52,
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.play_circle_fill, color: Color(0xFF10B981), size: 32),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF43F5E),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'ADMIN LIVE STREAM',
                            style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      (stream['title'] ?? 'Live Sports Broadcast').toString(),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    Text(
                      (stream['description'] ?? 'Tap to launch live stream player').toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Color(0xFF10B981)),
            ],
          ),
        ),
      ),
    );
  }
}

// ── 6. COMPLETE LIVE TV CHANNELS HUB TAB ─────────────────────────────────────

class _LiveTvChannelsTab extends ConsumerStatefulWidget {
  const _LiveTvChannelsTab();

  @override
  ConsumerState<_LiveTvChannelsTab> createState() => _LiveTvChannelsTabState();
}

class _LiveTvChannelsTabState extends ConsumerState<_LiveTvChannelsTab> {
  String _selectedSubCat = 'All';
  String _searchQuery = '';

  static const List<String> _subCats = [
    'All',
    'Admin Channels',
    'Sports & Action',
    'News & Current Affairs',
    'Documentary & Culture',
    'Science & Space',
  ];

  @override
  Widget build(BuildContext context) {
    final streamsAsync = ref.watch(liveStreamsProvider('Live TV'));

    return Column(
      children: [
        Container(
          color: const Color(0xFF151520),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            children: [
              TextField(
                style: const TextStyle(color: Colors.white, fontSize: 13),
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: InputDecoration(
                  hintText: 'Search Live TV channels...',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                  prefixIcon: const Icon(Icons.search, color: Colors.white54, size: 18),
                  filled: true,
                  fillColor: Colors.white10,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _subCats.map((sc) {
                    final sel = _selectedSubCat == sc;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(sc, style: const TextStyle(fontSize: 11)),
                        selected: sel,
                        selectedColor: const Color(0xFF10B981),
                        onSelected: (_) => setState(() => _selectedSubCat = sc),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: streamsAsync.when(
            data: (channels) {
              final filtered = channels.where((c) {
                if (_searchQuery.trim().isNotEmpty) {
                  final q = _searchQuery.trim().toLowerCase();
                  final t = (c['title'] ?? '').toString().toLowerCase();
                  final d = (c['description'] ?? '').toString().toLowerCase();
                  if (!t.contains(q) && !d.contains(q)) return false;
                }
                if (_selectedSubCat == 'Admin Channels') {
                  return c['admin_created'] == true;
                }
                if (_selectedSubCat != 'All') {
                  final sub = (c['sub_category'] ?? c['category'] ?? '').toString().toLowerCase();
                  return sub.contains(_selectedSubCat.split(' ').first.toLowerCase());
                }
                return true;
              }).toList();

              if (filtered.isEmpty) {
                return const Center(
                  child: Text(
                    'No Live TV channels match this filter.',
                    style: TextStyle(color: Colors.white54),
                  ),
                );
              }

              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(liveStreamsProvider('Live TV'));
                  await ref.read(liveStreamsProvider('Live TV').future);
                },
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (_, idx) {
                    final ch = filtered[idx];
                    final isAdmin = ch['admin_created'] == true;
                    final rawUrl = (ch['stream_url'] ?? '').toString().trim();
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF181824),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isAdmin
                              ? const Color(0xFF10B981).withValues(alpha: 0.4)
                              : Colors.white10,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => LivePlayerScreen(
                                streamId: ch['id'].toString(),
                                title: (ch['title'] ?? 'Live TV').toString(),
                                streamUrl: rawUrl,
                                viewerCount: (ch['viewer_count'] as num?)?.toInt() ?? 0,
                                isLive: true,
                              ),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 110,
                                  height: 66,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      CachedNetworkImage(
                                        imageUrl: (ch['thumbnail_url'] ?? '').toString(),
                                        fit: BoxFit.cover,
                                        errorWidget: (_, _, _) => Container(
                                          color: Colors.white10,
                                          child: const Icon(Icons.tv, color: Colors.white38),
                                        ),
                                      ),
                                      Container(color: Colors.black26),
                                      const Center(
                                        child: Icon(Icons.play_circle_fill, color: Colors.white, size: 30),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: isAdmin ? const Color(0xFF10B981) : const Color(0xFFF43F5E),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            isAdmin ? 'ADMIN CHANNEL' : '24/7 LIVE HD',
                                            style: TextStyle(
                                              color: isAdmin ? Colors.black : Colors.white,
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            (ch['sub_category'] ?? ch['category'] ?? 'Live TV').toString(),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Colors.white54, fontSize: 10),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      (ch['title'] ?? 'Live Channel').toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      (ch['description'] ?? '').toString(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white60, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error loading Live TV: $e')),
          ),
        ),
      ],
    );
  }
}

// ── 7. COMPLETE LIVE NEWS HUB TAB (ALL NEWS OF ANY NATURE + LIVE NEWS TV) ────

class _LiveNewsHubTab extends ConsumerStatefulWidget {
  const _LiveNewsHubTab();

  @override
  ConsumerState<_LiveNewsHubTab> createState() => _LiveNewsHubTabState();
}

class _LiveNewsHubTabState extends ConsumerState<_LiveNewsHubTab> {
  String _selectedCategory = 'all';
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();

  static const List<Map<String, String>> _newsCategories = [
    {'id': 'all',           'label': 'All News'},
    {'id': 'world',         'label': 'World & Breaking'},
    {'id': 'africa',        'label': 'Africa & Uganda'},
    {'id': 'sports',        'label': 'Sports News'},
    {'id': 'technology',    'label': 'Tech & AI'},
    {'id': 'business',      'label': 'Business & Economy'},
    {'id': 'entertainment', 'label': 'Entertainment'},
    {'id': 'science',       'label': 'Science & Space'},
    {'id': 'health',        'label': 'Health'},
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final providerKey = '$_selectedCategory|$_searchQuery';
    final newsAsync = ref.watch(liveNewsFeedProvider(providerKey));
    final liveTvAsync = ref.watch(liveStreamsProvider('Live TV'));

    return Column(
      children: [
        // Search & Category Bar
        Container(
          color: const Color(0xFF151520),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            children: [
              TextField(
                controller: _searchCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                onSubmitted: (v) => setState(() => _searchQuery = v.trim()),
                decoration: InputDecoration(
                  hintText: 'Search breaking news, countries, sports, business, tech...',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                  prefixIcon: const Icon(Icons.search, color: Colors.white54, size: 18),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, color: Colors.white54, size: 16),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white10,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _newsCategories.map((c) {
                    final sel = _selectedCategory == c['id'];
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(c['label']!, style: const TextStyle(fontSize: 11)),
                        selected: sel,
                        selectedColor: const Color(0xFF10B981),
                        onSelected: (_) => setState(() => _selectedCategory = c['id']!),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),

        Expanded(
          child: newsAsync.when(
            data: (articles) {
              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(liveNewsFeedProvider(providerKey));
                  await ref.read(liveNewsFeedProvider(providerKey).future);
                },
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // 24/7 Live News Video Channels Ribbon
                    liveTvAsync.when(
                      data: (channels) {
                        final newsChannels = channels.where((ch) {
                          final sub = (ch['sub_category'] ?? ch['title'] ?? '').toString().toLowerCase();
                          return sub.contains('news') || sub.contains('jazeera') || sub.contains('dw') || sub.contains('nhk');
                        }).toList();
                        if (newsChannels.isEmpty) return const SizedBox.shrink();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.fiber_manual_record, color: Color(0xFFF43F5E), size: 12),
                                SizedBox(width: 6),
                                Text(
                                  '24/7 Live News TV Broadcasts',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 78,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: newsChannels.length,
                                separatorBuilder: (_, _) => const SizedBox(width: 10),
                                itemBuilder: (_, idx) {
                                  final nch = newsChannels[idx];
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => LivePlayerScreen(
                                            streamId: nch['id'].toString(),
                                            title: (nch['title'] ?? 'Live News TV').toString(),
                                            streamUrl: (nch['stream_url'] ?? '').toString(),
                                            viewerCount: (nch['viewer_count'] as num?)?.toInt() ?? 0,
                                            isLive: true,
                                          ),
                                        ),
                                      );
                                    },
                                    child: Container(
                                      width: 225,
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF181824),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: const Color(0xFFF43F5E).withValues(alpha: 0.4)),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.play_circle_fill, color: Color(0xFFF43F5E), size: 32),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Text(
                                                  (nch['title'] ?? 'Live News').toString(),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                const Text(
                                                  'Tap to watch live TV feed',
                                                  style: TextStyle(color: Color(0xFF10B981), fontSize: 10),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 18),
                          ],
                        );
                      },
                      loading: () => const SizedBox.shrink(),
                      error: (_, _) => const SizedBox.shrink(),
                    ),

                    Text(
                      'Live Headlines (${articles.length} stories)',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 10),
                    if (articles.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            'No news articles matched this query.',
                            style: TextStyle(color: Colors.white54),
                          ),
                        ),
                      )
                    else
                      ...articles.map((art) => _buildNewsArticleCard(context, art)),
                  ],
                ),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error loading Live News: $e')),
          ),
        ),
      ],
    );
  }

  Widget _buildNewsArticleCard(BuildContext context, Map<String, dynamic> art) {
    final sourceName = ((art['source'] is Map) ? (art['source'] as Map)['name'] : art['author'])?.toString() ?? 'Global Desk';
    final title = (art['title'] ?? 'Breaking Story').toString();
    final desc = (art['description'] ?? '').toString();
    final imgUrl = (art['urlToImage'] ?? '').toString();
    final pubAt = (art['publishedAt'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF181824),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _showNewsReaderSheet(context, art),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (imgUrl.isNotEmpty)
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                child: CachedNetworkImage(
                  imageUrl: imgUrl,
                  height: 165,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          sourceName.toUpperCase(),
                          style: const TextStyle(
                            color: Color(0xFF10B981),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          pubAt.replaceFirst('T', ' ').split('.').first,
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white38, fontSize: 10),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      height: 1.3,
                    ),
                  ),
                  if (desc.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      desc,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.35),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showNewsReaderSheet(BuildContext context, Map<String, dynamic> art) {
    final sourceName = ((art['source'] is Map) ? (art['source'] as Map)['name'] : art['author'])?.toString() ?? 'Global Desk';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    sourceName.toUpperCase(),
                    style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 11),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close, color: Colors.white54),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              (art['title'] ?? '').toString(),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 19, height: 1.3),
            ),
            const SizedBox(height: 8),
            Text(
              'Published: ${(art['publishedAt'] ?? '').toString()}',
              style: const TextStyle(color: Colors.white38, fontSize: 11),
            ),
            const SizedBox(height: 16),
            if ((art['urlToImage'] ?? '').toString().isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: CachedNetworkImage(
                  imageUrl: art['urlToImage'].toString(),
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            const SizedBox(height: 16),
            Text(
              (art['description'] ?? art['content'] ?? '').toString(),
              style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.55),
            ),
            if ((art['content'] ?? '').toString().isNotEmpty &&
                art['content'] != art['description']) ...[
              const SizedBox(height: 12),
              Text(
                art['content'].toString(),
                style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── 8. CREATIVE LIVE EVENTS, TOURNAMENT FINALS & WATCH-PARTY ARENA TAB ───────

class _LiveEventsArenaTab extends ConsumerStatefulWidget {
  const _LiveEventsArenaTab();

  @override
  ConsumerState<_LiveEventsArenaTab> createState() => _LiveEventsArenaTabState();
}

class _LiveEventsArenaTabState extends ConsumerState<_LiveEventsArenaTab> {
  String _eventFilter = 'all';
  Timer? _countdownTimer;
  DateTime _now = DateTime.now().toUtc();
  final Set<String> _rsvpedIds = {};

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now().toUtc());
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  String _formatCountdown(String? isoDate) {
    if (isoDate == null || isoDate.isEmpty) return 'LIVE SOON';
    try {
      final target = DateTime.parse(isoDate).toUtc();
      final diff = target.difference(_now);
      if (diff.isNegative) return 'IN PROGRESS / LIVE';
      final days = diff.inDays;
      final hours = (diff.inHours % 24).toString().padLeft(2, '0');
      final mins = (diff.inMinutes % 60).toString().padLeft(2, '0');
      final secs = (diff.inSeconds % 60).toString().padLeft(2, '0');
      return days > 0 ? '${days}d : ${hours}h : ${mins}m : ${secs}s' : '${hours}h : ${mins}m : ${secs}s';
    } catch (_) {
      return 'UPCOMING';
    }
  }

  @override
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(sportsOverviewProvider(null));
    final adminEventsAsync = ref.watch(liveStreamsProvider('Events'));

    return Column(
      children: [
        // Filter Strip
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: const Color(0xFF151520),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterPill('all', 'All Arena Events'),
                const SizedBox(width: 8),
                _buildFilterPill('clashes', 'Headline Football Clashes'),
                const SizedBox(width: 8),
                _buildFilterPill('admin', 'Admin Special Broadcasts'),
                const SizedBox(width: 8),
                _buildFilterPill('watch_party', 'Fan Watch Parties'),
              ],
            ),
          ),
        ),
        Expanded(
          child: overviewAsync.when(
            data: (data) {
              final featured = List<Map<String, dynamic>>.from(
                (data['featured_matches'] as List?) ?? const [],
              );
              final upcoming = List<Map<String, dynamic>>.from(
                (data['upcoming_matches'] as List?) ?? const [],
              );
              final spotlightMatch = upcoming.isNotEmpty
                  ? upcoming.first
                  : (featured.isNotEmpty ? featured.first : null);

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // 1. LIVE COUNTDOWN SPOTLIGHT HERO BANNER
                  if (spotlightMatch != null)
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0F2922), Color(0xFF181828)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.45)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'HEADLINE EVENT SPOTLIGHT',
                                  style: TextStyle(color: Colors.black, fontSize: 10, fontWeight: FontWeight.w900),
                                ),
                              ),
                              Text(
                                ((spotlightMatch['league'] as Map?)?['name'] ?? 'Major Clash').toString(),
                                style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '${spotlightMatch['home_team']} vs ${spotlightMatch['away_team']}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Venue: ${spotlightMatch['venue'] ?? 'Main Stadium'}',
                            style: const TextStyle(color: Colors.white60, fontSize: 12),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                            decoration: BoxDecoration(
                              color: Colors.black38,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'KICKOFF COUNTDOWN:',
                                  style: TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  _formatCountdown(spotlightMatch['kickoff_at']?.toString()),
                                  style: const TextStyle(
                                    color: Color(0xFF10B981),
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF10B981),
                                    foregroundColor: Colors.black,
                                  ),
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => LiveMatchCenterScreen(
                                          matchId: spotlightMatch['id'].toString(),
                                          homeTeam: spotlightMatch['home_team']?.toString(),
                                          awayTeam: spotlightMatch['away_team']?.toString(),
                                          matchStatus: spotlightMatch['clock']?.toString(),
                                          initialFixture: spotlightMatch,
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.stadium, size: 16),
                                  label: const Text('Enter Event Arena & Chat', style: TextStyle(fontWeight: FontWeight.bold)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final fid = (spotlightMatch['fixture_id'] as num?)?.toInt() ?? 0;
                                  final title = '${spotlightMatch['home_team']} vs ${spotlightMatch['away_team']}';
                                  await BackendApiService.instance.toggleSportsMatchReminder(
                                    fid,
                                    enable: true,
                                    matchTitle: title,
                                    kickoffAt: spotlightMatch['kickoff_at']?.toString(),
                                  );
                                  ref.invalidate(mySportsHubProvider);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Reminder set for $title!'),
                                        backgroundColor: const Color(0xFF10B981),
                                      ),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.notifications_active, size: 16, color: Color(0xFF10B981)),
                                label: const Text('RSVP', style: TextStyle(color: Color(0xFF10B981))),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 20),

                  // 2. ADMIN-PUBLISHED SPECIAL EVENTS & GALAS
                  if (_eventFilter == 'all' || _eventFilter == 'admin')
                    adminEventsAsync.when(
                      data: (adminEvents) {
                        if (adminEvents.isEmpty) return const SizedBox.shrink();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Admin Live Special Events & Keynotes',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            const SizedBox(height: 10),
                            ...adminEvents.map((ev) => Card(
                                  color: const Color(0xFF181824),
                                  margin: const EdgeInsets.only(bottom: 10),
                                  child: ListTile(
                                    leading: const Icon(Icons.celebration, color: Color(0xFF10B981)),
                                    title: Text(
                                      (ev['title'] ?? 'Special Event').toString(),
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: Text(
                                      (ev['description'] ?? '').toString(),
                                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                                    ),
                                    trailing: ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF10B981),
                                        foregroundColor: Colors.black,
                                      ),
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => LivePlayerScreen(
                                              streamId: ev['id'].toString(),
                                              title: (ev['title'] ?? 'Special Event').toString(),
                                              streamUrl: (ev['stream_url'] ?? '').toString(),
                                              viewerCount: (ev['viewer_count'] as num?)?.toInt() ?? 0,
                                              isLive: true,
                                            ),
                                          ),
                                        );
                                      },
                                      child: const Text('Watch'),
                                    ),
                                  ),
                                )),
                            const SizedBox(height: 16),
                          ],
                        );
                      },
                      loading: () => const SizedBox.shrink(),
                      error: (_, _) => const SizedBox.shrink(),
                    ),

                  // 3. HEADLINE TOURNAMENT CLASHES & COMMUNITY WATCH PARTIES
                  if (_eventFilter != 'admin') ...[
                    const Text(
                      'Major Matchday Watch Parties & Fan Rooms',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 10),
                    ...(featured.isNotEmpty ? featured : upcoming).take(12).map((fx) {
                      final fid = (fx['fixture_id'] as num?)?.toInt() ?? 0;
                      final rsvped = _rsvpedIds.contains(fid.toString());
                      final title = '${fx['home_team']} vs ${fx['away_team']}';
                      final leagueName = ((fx['league'] as Map?)?['name'] ?? 'Tournament Clash').toString();
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF181824),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    '$leagueName · Watch Party Room',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ),
                                Text(
                                  _formatCountdown(fx['kickoff_at']?.toString()),
                                  style: const TextStyle(color: Colors.amberAccent, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              title,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Live match centre, real-time tactical lineups, and live fan discussion chat.',
                              style: const TextStyle(color: Colors.white54, fontSize: 11),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton.icon(
                                  onPressed: () async {
                                    setState(() {
                                      if (rsvped) {
                                        _rsvpedIds.remove(fid.toString());
                                      } else {
                                        _rsvpedIds.add(fid.toString());
                                      }
                                    });
                                    await BackendApiService.instance.toggleSportsMatchReminder(
                                      fid,
                                      enable: !rsvped,
                                      matchTitle: title,
                                      kickoffAt: fx['kickoff_at']?.toString(),
                                    );
                                    ref.invalidate(mySportsHubProvider);
                                  },
                                  icon: Icon(
                                    rsvped ? Icons.check_circle : Icons.notifications_none,
                                    size: 16,
                                    color: const Color(0xFF10B981),
                                  ),
                                  label: Text(
                                    rsvped ? 'Going / Reminded' : 'Remind Me',
                                    style: const TextStyle(color: Color(0xFF10B981), fontSize: 12),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white12,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => LiveMatchCenterScreen(
                                          matchId: fx['id'].toString(),
                                          homeTeam: fx['home_team']?.toString(),
                                          awayTeam: fx['away_team']?.toString(),
                                          matchStatus: fx['clock']?.toString(),
                                          initialFixture: fx,
                                        ),
                                      ),
                                    );
                                  },
                                  child: const Text('Join Room', style: TextStyle(fontSize: 12)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ],
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error loading events: $e')),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterPill(String id, String label) {
    final sel = _eventFilter == id;
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: sel,
      selectedColor: const Color(0xFF10B981),
      onSelected: (_) => setState(() => _eventFilter = id),
    );
  }
}

// ── SHARED FIXTURE ROW TILE (WITH ONE-TAP REMINDER & HONEST STREAM BADGE) ────

class _FixtureRowTile extends ConsumerWidget {
  final Map<String, dynamic> fixture;
  const _FixtureRowTile({required this.fixture});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fid = (fixture['fixture_id'] ?? fixture['id'] ?? '').toString();
    final fidInt = int.tryParse(fid) ?? 0;
    final home = (fixture['home_team'] ?? 'Home').toString();
    final away = (fixture['away_team'] ?? 'Away').toString();
    final homeLogo = fixture['home_team_logo']?.toString();
    final awayLogo = fixture['away_team_logo']?.toString();
    final status = (fixture['status'] ?? 'upcoming').toString();
    final clock = (fixture['clock'] ?? fixture['status_short'] ?? 'NS').toString();
    final score = fixture['score'] is Map
        ? Map<String, dynamic>.from(fixture['score'] as Map)
        : const <String, dynamic>{};
    final hScore = score['home_score'] ?? score['home'] ?? 0;
    final aScore = score['away_score'] ?? score['away'] ?? 0;
    final hasStream = fixture['has_authorized_stream'] == true;
    final broadcastLabel = (fixture['broadcast_label'] ??
            (hasStream ? 'Watch Live' : 'Follow Live Scores'))
        .toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF181824),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasStream
              ? const Color(0xFF10B981).withValues(alpha: 0.35)
              : Colors.white10,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => LiveMatchCenterScreen(
                matchId: fid,
                homeTeam: home,
                awayTeam: away,
                matchStatus: clock,
                initialFixture: fixture,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        if (homeLogo != null && homeLogo.isNotEmpty)
                          CachedNetworkImage(
                            imageUrl: homeLogo,
                            width: 24,
                            height: 24,
                            errorWidget: (_, _, _) =>
                                const Icon(Icons.shield_outlined, size: 20, color: Colors.white54),
                          )
                        else
                          const Icon(Icons.shield_outlined, size: 20, color: Colors.white54),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            home,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: status == 'live'
                          ? const Color(0xFFF43F5E).withValues(alpha: 0.2)
                          : Colors.black26,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      status == 'upcoming' ? clock : '$hScore - $aScore',
                      style: TextStyle(
                        color: status == 'live' ? const Color(0xFFF43F5E) : Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text(
                            away,
                            textAlign: TextAlign.right,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (awayLogo != null && awayLogo.isNotEmpty)
                          CachedNetworkImage(
                            imageUrl: awayLogo,
                            width: 24,
                            height: 24,
                            errorWidget: (_, _, _) =>
                                const Icon(Icons.shield_outlined, size: 20, color: Colors.white54),
                          )
                        else
                          const Icon(Icons.shield_outlined, size: 20, color: Colors.white54),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      status == 'live' ? 'LIVE · $clock' : (fixture['venue']?.toString() ?? clock),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: status == 'live' ? const Color(0xFFF43F5E) : Colors.white54,
                        fontSize: 11,
                        fontWeight: status == 'live' ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (status == 'upcoming' && fidInt > 0)
                        InkWell(
                          onTap: () async {
                            await BackendApiService.instance.toggleSportsMatchReminder(
                              fidInt,
                              enable: true,
                              matchTitle: '$home vs $away',
                              kickoffAt: fixture['kickoff_at']?.toString(),
                            );
                            ref.invalidate(mySportsHubProvider);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Reminder added for $home vs $away!'),
                                  backgroundColor: const Color(0xFF10B981),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                          child: const Padding(
                            padding: EdgeInsets.only(right: 10),
                            child: Icon(Icons.notifications_none, size: 16, color: Color(0xFF10B981)),
                          ),
                        ),
                      Icon(
                        hasStream ? Icons.play_circle_fill : Icons.analytics_outlined,
                        size: 14,
                        color: hasStream ? const Color(0xFF10B981) : Colors.white54,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        broadcastLabel,
                        style: TextStyle(
                          color: hasStream ? const Color(0xFF10B981) : Colors.white60,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

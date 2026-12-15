import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../movie_dna/widgets/contextual_vies_ai_sheet.dart';
import 'live_player_screen.dart';

class LiveMatchCenterScreen extends StatefulWidget {
  final String? matchId;
  final String? homeTeam;
  final String? awayTeam;
  final String? matchStatus;
  final Map<String, dynamic>? initialFixture;

  const LiveMatchCenterScreen({
    super.key,
    this.matchId,
    this.homeTeam,
    this.awayTeam,
    this.matchStatus,
    this.initialFixture,
  });

  @override
  State<LiveMatchCenterScreen> createState() => _LiveMatchCenterScreenState();
}

class _LiveMatchCenterScreenState extends State<LiveMatchCenterScreen> {
  final BackendApiService _api = BackendApiService.instance;
  final TextEditingController _commentController = TextEditingController();

  bool _loading = true;
  bool _postingComment = false;
  Map<String, dynamic>? _matchData;
  List<Map<String, dynamic>> _comments = [];

  @override
  void initState() {
    super.initState();
    _matchData = widget.initialFixture;
    _loadMatchCentre();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  int? get _resolvedFixtureId {
    final raw = widget.matchId ??
        _matchData?['fixture_id']?.toString() ??
        _matchData?['id']?.toString();
    if (raw == null) return null;
    final clean = raw.replaceFirst('sport_', '').trim();
    return int.tryParse(clean);
  }

  Future<void> _loadMatchCentre() async {
    final fid = _resolvedFixtureId;
    if (fid == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    final detail = await _api.getSportsMatchCentre(fid.toString());
    final comments = await _api.fetchComments(fid);
    if (!mounted) return;
    setState(() {
      if (detail != null) {
        _matchData = detail;
      }
      _comments = comments;
      _loading = false;
    });
  }

  Future<void> _submitMatchComment() async {
    final fid = _resolvedFixtureId;
    final text = _commentController.text.trim();
    if (fid == null || text.isEmpty || _postingComment) return;
    setState(() => _postingComment = true);
    final home = (_matchData?['home_team'] ?? widget.homeTeam ?? 'Home').toString();
    final away = (_matchData?['away_team'] ?? widget.awayTeam ?? 'Away').toString();
    final ok = await _api.submitComment(
      fid,
      text,
      movieTitle: '$home vs $away',
    );
    if (!mounted) return;
    setState(() => _postingComment = false);
    if (ok) {
      _commentController.clear();
      final refreshed = await _api.fetchComments(fid);
      if (mounted) {
        setState(() => _comments = refreshed);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _matchData ?? const <String, dynamic>{};
    final homeName = (d['home_team'] ?? widget.homeTeam ?? 'Home Team').toString();
    final awayName = (d['away_team'] ?? widget.awayTeam ?? 'Away Team').toString();
    final homeLogo = d['home_team_logo']?.toString();
    final awayLogo = d['away_team_logo']?.toString();
    final league = d['league'] is Map
        ? Map<String, dynamic>.from(d['league'] as Map)
        : const <String, dynamic>{};
    final score = d['score'] is Map
        ? Map<String, dynamic>.from(d['score'] as Map)
        : const <String, dynamic>{};
    final status = (d['status'] ?? 'upcoming').toString();
    final clock = (d['clock'] ?? d['status_short'] ?? widget.matchStatus ?? 'NS').toString();
    final hScore = score['home_score'] ?? score['home'] ?? 0;
    final aScore = score['away_score'] ?? score['away'] ?? 0;

    final hasStream = d['has_authorized_stream'] == true &&
        (d['stream_url']?.toString().trim().isNotEmpty ?? false);
    final streamUrl = d['stream_url']?.toString() ?? '';
    final broadcastLabel = (d['broadcast_label'] ??
            (hasStream ? 'Watch Live' : 'Follow Live Scores'))
        .toString();

    final timeline = (d['timeline'] is List)
        ? List<Map<String, dynamic>>.from(
            (d['timeline'] as List).whereType<Map>().map(
                  (e) => Map<String, dynamic>.from(e),
                ),
          )
        : const <Map<String, dynamic>>[];

    final stats = (d['statistics'] is List)
        ? List<Map<String, dynamic>>.from(
            (d['statistics'] as List).whereType<Map>().map(
                  (e) => Map<String, dynamic>.from(e),
                ),
          )
        : const <Map<String, dynamic>>[];

    final lineups = (d['lineups'] is List)
        ? List<Map<String, dynamic>>.from(
            (d['lineups'] as List).whereType<Map>().map(
                  (e) => Map<String, dynamic>.from(e),
                ),
          )
        : const <Map<String, dynamic>>[];

    final h2h = (d['head_to_head'] is List)
        ? List<Map<String, dynamic>>.from(
            (d['head_to_head'] as List).whereType<Map>().map(
                  (e) => Map<String, dynamic>.from(e),
                ),
          )
        : const <Map<String, dynamic>>[];

    final predictions = d['predictions'] is Map
        ? Map<String, dynamic>.from(d['predictions'] as Map)
        : null;

    final standingsGroups = (d['standings'] is List) ? (d['standings'] as List) : const [];

    final freshness = d['freshness'] is Map
        ? Map<String, dynamic>.from(d['freshness'] as Map)
        : const <String, dynamic>{};
    final isStale = freshness['is_stale'] == true;
    final syncedAtStr = freshness['synced_at']?.toString();

    // Build dynamic tabs — hide unsupported sections rather than filling with fabricated data
    final tabs = <Tab>[
      const Tab(text: 'OVERVIEW'),
      if (timeline.isNotEmpty || status == 'live' || status == 'finished')
        const Tab(text: 'TIMELINE'),
      if (stats.isNotEmpty) const Tab(text: 'STATISTICS'),
      if (lineups.isNotEmpty) const Tab(text: 'LINEUPS'),
      if (h2h.isNotEmpty || predictions != null) const Tab(text: 'H2H & ODDS'),
      if (standingsGroups.isNotEmpty) const Tab(text: 'STANDINGS'),
      const Tab(text: 'DISCUSSION'),
    ];

    final tabViews = <Widget>[
      _buildOverviewTab(
        d: d,
        timeline: timeline,
        hasStream: hasStream,
        streamUrl: streamUrl,
        broadcastLabel: broadcastLabel,
        homeName: homeName,
        awayName: awayName,
        hScore: (hScore as num?)?.toInt() ?? 0,
        aScore: (aScore as num?)?.toInt() ?? 0,
        leagueName: league['name']?.toString(),
        clock: clock,
      ),
      if (timeline.isNotEmpty || status == 'live' || status == 'finished')
        _buildTimelineTab(timeline, homeName),
      if (stats.isNotEmpty) _buildStatsTab(stats),
      if (lineups.isNotEmpty) _buildLineupsTab(lineups),
      if (h2h.isNotEmpty || predictions != null)
        _buildH2HAndPredictionsTab(h2h, predictions),
      if (standingsGroups.isNotEmpty) _buildStandingsTab(standingsGroups),
      _buildDiscussionTab(),
    ];

    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        backgroundColor: const Color(0xFF0E0E14),
        appBar: AppBar(
          backgroundColor: const Color(0xFF151520),
          title: Text(
            league['name']?.toString() ?? 'Match Centre',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          actions: [
            IconButton(
              tooltip: 'Vies AI Match Analyst',
              icon: const Icon(Icons.auto_awesome, color: Color(0xFF818CF8)),
              onPressed: () {
                ContextualViesAiSheet.show(
                  context,
                  contextType: 'sports_match',
                  contentId: _resolvedFixtureId?.toString(),
                  title: '$homeName vs $awayName',
                  homeTeam: homeName,
                  awayTeam: awayName,
                  competitionName: league['name']?.toString(),
                  scoreContext: '$hScore - $aScore ($clock)',
                  initialTab: 'ask',
                );
              },
            ),
            IconButton(
              tooltip: 'Refresh Match Data',
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              onPressed: _loading ? null : _loadMatchCentre,
            ),
          ],
        ),
        body: Column(
          children: [
            // Scoreboard Header
            Container(
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF1E1E2E), Color(0xFF12121A)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: Column(
                children: [
                  // Freshness & Venue Bar
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          d['venue']?.toString() ?? league['country']?.toString() ?? 'API-Football Official Feed',
                          style: const TextStyle(color: Colors.white54, fontSize: 11),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isStale
                              ? Colors.amber.withValues(alpha: 0.15)
                              : const Color(0xFF10B981).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          isStale
                              ? 'Cached Feed · Quota Protected'
                              : _formatFreshness(syncedAtStr),
                          style: TextStyle(
                            color: isStale ? Colors.amberAccent : const Color(0xFF10B981),
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: _buildTeamBadge(homeName, homeLogo, Colors.redAccent)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Column(
                          children: [
                            Text(
                              status == 'upcoming' ? 'VS' : '$hScore - $aScore',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                              decoration: BoxDecoration(
                                color: status == 'live'
                                    ? const Color(0xFFF43F5E).withValues(alpha: 0.2)
                                    : Colors.white10,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                status == 'live' ? 'LIVE · $clock' : clock,
                                style: TextStyle(
                                  color: status == 'live'
                                      ? const Color(0xFFF43F5E)
                                      : Colors.white70,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(child: _buildTeamBadge(awayName, awayLogo, Colors.blueAccent)),
                    ],
                  ),
                ],
              ),
            ),

            // Dynamic Tabs
            Container(
              color: const Color(0xFF151520),
              child: TabBar(
                isScrollable: true,
                indicatorColor: const Color(0xFF10B981),
                labelColor: const Color(0xFF10B981),
                unselectedLabelColor: Colors.white54,
                tabs: tabs,
              ),
            ),

            Expanded(
              child: TabBarView(
                children: tabViews,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatFreshness(String? iso) {
    if (iso == null || iso.isEmpty) return 'Verified Feed';
    try {
      final dt = DateTime.parse(iso).toUtc();
      final diff = DateTime.now().toUtc().difference(dt);
      if (diff.inMinutes < 1) return 'Updated just now';
      if (diff.inMinutes < 60) return 'Updated ${diff.inMinutes}m ago';
      return 'Updated ${diff.inHours}h ago';
    } catch (_) {
      return 'Verified Feed';
    }
  }

  Widget _buildTeamBadge(String name, String? logoUrl, Color fallbackColor) {
    return Column(
      children: [
        if (logoUrl != null && logoUrl.isNotEmpty)
          CachedNetworkImage(
            imageUrl: logoUrl,
            width: 52,
            height: 52,
            fit: BoxFit.contain,
            errorWidget: (_, _, _) => CircleAvatar(
              radius: 26,
              backgroundColor: fallbackColor.withValues(alpha: 0.2),
              child: Text(
                _teamCode(name),
                style: TextStyle(color: fallbackColor, fontWeight: FontWeight.bold),
              ),
            ),
          )
        else
          CircleAvatar(
            radius: 26,
            backgroundColor: fallbackColor.withValues(alpha: 0.2),
            child: Text(
              _teamCode(name),
              style: TextStyle(color: fallbackColor, fontWeight: FontWeight.bold),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          name,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ],
    );
  }

  Widget _buildOverviewTab({
    required Map<String, dynamic> d,
    required List<Map<String, dynamic>> timeline,
    required bool hasStream,
    required String streamUrl,
    required String broadcastLabel,
    required String homeName,
    required String awayName,
    required int hScore,
    required int aScore,
    required String? leagueName,
    required String clock,
  }) {
    final venue = d['venue']?.toString();
    final referee = d['referee']?.toString();
    final round = (d['league'] is Map) ? (d['league'] as Map)['round']?.toString() : null;
    final viewerMetrics = d['viewer_analytics'] is Map
        ? Map<String, dynamic>.from(d['viewer_analytics'] as Map)
        : const <String, dynamic>{};

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Broadcast Action Card ("Watch Live" vs "Follow Live Scores")
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A26),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasStream
                  ? const Color(0xFF10B981).withValues(alpha: 0.4)
                  : Colors.white12,
            ),
          ),
          child: Row(
            children: [
              Icon(
                hasStream ? Icons.play_circle_fill : Icons.sports_soccer,
                color: hasStream ? const Color(0xFF10B981) : Colors.white54,
                size: 36,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasStream
                          ? 'Authorized Live Video Broadcast Available'
                          : 'Live Score & Match Tracker Mode',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hasStream
                          ? 'Stream verified via ViesMFlix Cloudflare delivery. Concurrent viewers: ${viewerMetrics['concurrent_viewers'] ?? 0}'
                          : 'No live video feed is linked to this fixture. Follow official API-Football scores, events, and stats here.',
                      style: const TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (hasStream)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => LivePlayerScreen(
                          streamId: 'sport_${_resolvedFixtureId ?? 0}',
                          title: '$homeName vs $awayName',
                          streamUrl: streamUrl,
                          viewerCount: (viewerMetrics['concurrent_viewers'] as num?)?.toInt() ?? 0,
                          isLive: d['status'] == 'live',
                          homeTeam: homeName,
                          awayTeam: awayName,
                          homeScore: hScore,
                          awayScore: aScore,
                          leagueName: leagueName,
                          matchStatus: clock,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.live_tv, size: 16),
                  label: Text(broadcastLabel),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Match Info Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF161622),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Match Information',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 12),
              if (leagueName != null) _buildInfoRow(Icons.emoji_events_outlined, 'Competition', leagueName),
              if (round != null) _buildInfoRow(Icons.flag_outlined, 'Stage / Round', round),
              if (venue != null) _buildInfoRow(Icons.stadium_outlined, 'Stadium', venue),
              if (referee != null) _buildInfoRow(Icons.sports, 'Referee', referee),
            ],
          ),
        ),

        if (timeline.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'Key Match Events',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          ...timeline.take(8).map((ev) => _buildEventTile(ev, homeName)),
        ],
      ],
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.white54),
          const SizedBox(width: 8),
          Text('$label: ', style: const TextStyle(color: Colors.white54, fontSize: 12)),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineTab(List<Map<String, dynamic>> timeline, String homeName) {
    if (timeline.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No timeline events recorded for this fixture yet.',
            style: TextStyle(color: Colors.white54),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: timeline.length,
      itemBuilder: (_, idx) => _buildEventTile(timeline[idx], homeName),
    );
  }

  Widget _buildEventTile(Map<String, dynamic> ev, String homeName) {
    final type = (ev['type'] ?? '').toString().toLowerCase();
    final detail = (ev['detail'] ?? '').toString();
    final player = (ev['player_name'] ?? 'Player').toString();
    final assist = ev['assist_name']?.toString();
    final teamName = (ev['team_name'] ?? '').toString();
    final min = ev['minute']?.toString() ?? '';
    final extra = ev['extra'] != null ? '+${ev['extra']}' : '';

    IconData icon = Icons.sports_soccer;
    Color color = const Color(0xFF10B981);
    if (type.contains('card')) {
      icon = Icons.style;
      color = detail.toLowerCase().contains('red') ? Colors.redAccent : Colors.amber;
    } else if (type.contains('subst')) {
      icon = Icons.swap_horiz;
      color = Colors.blueAccent;
    } else if (type.contains('var')) {
      icon = Icons.tv;
      color = Colors.purpleAccent;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF181824),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(
              "$min$extra'",
              style: const TextStyle(
                color: Color(0xFF10B981),
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$player ($teamName)',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                ),
                Text(
                  assist != null && assist.isNotEmpty ? '$detail · Assist: $assist' : detail,
                  style: const TextStyle(color: Colors.white60, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsTab(List<Map<String, dynamic>> stats) {
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: stats.length,
      itemBuilder: (_, idx) {
        final s = stats[idx];
        final label = (s['type'] ?? '').toString();
        final homeStr = (s['home'] ?? '0').toString();
        final awayStr = (s['away'] ?? '0').toString();
        final hNum = double.tryParse(homeStr.replaceAll('%', '').trim()) ?? 0;
        final aNum = double.tryParse(awayStr.replaceAll('%', '').trim()) ?? 0;
        final total = (hNum + aNum) <= 0 ? 1.0 : (hNum + aNum);
        final hFlex = ((hNum / total) * 100).round().clamp(5, 95);
        final aFlex = (100 - hFlex).clamp(5, 95);

        return Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(homeStr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  Text(awayStr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    flex: hFlex,
                    child: Container(
                      height: 7,
                      decoration: const BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.horizontal(left: Radius.circular(4)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    flex: aFlex,
                    child: Container(
                      height: 7,
                      decoration: const BoxDecoration(
                        color: Colors.blueAccent,
                        borderRadius: BorderRadius.horizontal(right: Radius.circular(4)),
                      ),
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

  Widget _buildLineupsTab(List<Map<String, dynamic>> lineups) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: lineups.length,
      itemBuilder: (_, idx) {
        final teamLineup = lineups[idx];
        final team = (teamLineup['team'] as Map?) ?? const {};
        final coach = (teamLineup['coach'] as Map?) ?? const {};
        final formation = teamLineup['formation']?.toString() ?? '—';
        final startXI = (teamLineup['startXI'] as List?) ?? const [];
        final subs = (teamLineup['substitutes'] as List?) ?? const [];

        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF181824),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      (team['name'] ?? 'Team').toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Formation: $formation',
                      style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                ],
              ),
              if (coach['name'] != null) ...[
                const SizedBox(height: 6),
                Text('Coach: ${coach['name']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
              const Divider(color: Colors.white12, height: 20),
              const Text('Starting XI', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 12)),
              const SizedBox(height: 8),
              ...startXI.whereType<Map>().map((entry) {
                final p = (entry['player'] as Map?) ?? const {};
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text(
                          '${p['number'] ?? ''}',
                          style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          (p['name'] ?? '').toString(),
                          style: const TextStyle(color: Colors.white, fontSize: 13),
                        ),
                      ),
                      Text(
                        (p['pos'] ?? '').toString(),
                        style: const TextStyle(color: Colors.white54, fontSize: 11),
                      ),
                    ],
                  ),
                );
              }),
              if (subs.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('Substitutes', style: TextStyle(color: Colors.white54, fontWeight: FontWeight.bold, fontSize: 12)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: subs.whereType<Map>().map((entry) {
                    final p = (entry['player'] as Map?) ?? const {};
                    return Chip(
                      backgroundColor: Colors.white10,
                      label: Text(
                        '${p['number'] ?? ''} ${p['name'] ?? ''}',
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildH2HAndPredictionsTab(
    List<Map<String, dynamic>> h2h,
    Map<String, dynamic>? predictions,
  ) {
    final predData = (predictions?['data'] is Map)
        ? Map<String, dynamic>.from(predictions!['data'] as Map)
        : null;
    final percent = (predData?['percent'] is Map)
        ? Map<String, dynamic>.from(predData!['percent'] as Map)
        : null;
    final advice = predData?['advice']?.toString();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (predictions != null && predData != null) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF181824),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Match Win Probability',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'STATISTICAL ESTIMATE',
                        style: TextStyle(color: Colors.amber, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (advice != null)
                  Text(advice, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                if (percent != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildProbBox('Home', percent['home']?.toString() ?? '—'),
                      _buildProbBox('Draw', percent['draw']?.toString() ?? '—'),
                      _buildProbBox('Away', percent['away']?.toString() ?? '—'),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (h2h.isNotEmpty) ...[
          const Text(
            'Head-to-Head Meetings',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 10),
          ...h2h.map((m) {
            final sc = (m['score'] as Map?) ?? const {};
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF161622),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      m['home_team']?.toString() ?? '',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      '${sc['home_score'] ?? 0} - ${sc['away_score'] ?? 0}',
                      style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      m['away_team']?.toString() ?? '',
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildProbBox(String label, String pct) {
    return Column(
      children: [
        Text(pct, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
      ],
    );
  }

  Widget _buildStandingsTab(List<dynamic> standingsGroups) {
    final firstGroup = (standingsGroups.isNotEmpty && standingsGroups.first is List)
        ? (standingsGroups.first as List)
        : standingsGroups;

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: firstGroup.length,
      itemBuilder: (_, idx) {
        final row = firstGroup[idx];
        if (row is! Map) return const SizedBox.shrink();
        final team = (row['team'] as Map?) ?? const {};
        final allStats = (row['all'] as Map?) ?? const {};
        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF181824),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 26,
                child: Text(
                  '${row['rank'] ?? idx + 1}',
                  style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold),
                ),
              ),
              Expanded(
                child: Text(
                  (team['name'] ?? 'Team').toString(),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                'P:${allStats['played'] ?? 0}  GD:${row['goalsDiff'] ?? 0}',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(width: 12),
              Text(
                '${row['points'] ?? 0} pts',
                style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDiscussionTab() {
    return Column(
      children: [
        Expanded(
          child: _comments.isEmpty
              ? const Center(
                  child: Text(
                    'No match discussion comments yet. Start the conversation!',
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _comments.length,
                  itemBuilder: (_, idx) {
                    final c = _comments[idx];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF181824),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (c['username'] ?? c['user'] ?? 'Viewer').toString(),
                            style: const TextStyle(
                              color: Color(0xFF10B981),
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            (c['content'] ?? '').toString(),
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.all(12),
          color: const Color(0xFF151520),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _commentController,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _submitMatchComment(),
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Share your thoughts on this match...',
                    hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                    filled: true,
                    fillColor: Colors.white10,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: _postingComment ? null : _submitMatchComment,
                icon: _postingComment
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send, color: Color(0xFF10B981)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _teamCode(String? team) {
    if (team == null || team.trim().isEmpty) return 'FC';
    final compact = team.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    return compact.length <= 3
        ? compact.toUpperCase()
        : compact.substring(0, 3).toUpperCase();
  }
}

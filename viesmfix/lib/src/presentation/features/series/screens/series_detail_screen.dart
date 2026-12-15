import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/themes/colors.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../../../services/engagement_tracker.dart';
import '../../gamification/screens/gamification_dashboard.dart';
import '../../movie_dna/widgets/contextual_vies_ai_sheet.dart';
import 'episode_player_screen.dart';

class SeriesDetailScreen extends StatefulWidget {
  final int? seriesId;
  final int? tmdbId;
  final String? initialTitle;

  const SeriesDetailScreen({
    super.key,
    this.seriesId,
    this.tmdbId,
    this.initialTitle,
  });

  @override
  State<SeriesDetailScreen> createState() => _SeriesDetailScreenState();
}

class _SeriesDetailScreenState extends State<SeriesDetailScreen>
    with SingleTickerProviderStateMixin {
  final BackendApiService _api = BackendApiService.instance;
  late final TabController _tabController;

  bool _loading = true;
  bool _loadingSeasonEps = false;
  String? _error;
  Map<String, dynamic>? _series;
  int _selectedSeasonIdx = 0;
  String _episodeFilter = 'all'; // 'all' | 'playable' | 'unwatched'

  bool _isNotified = false;
  bool _isFavorite = false;
  bool _isWatchLater = false;
  int _userRating = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    final trackedId = widget.seriesId ?? widget.tmdbId ?? 0;
    if (trackedId > 0) {
      EngagementTracker.instance.track('series_detail_opened', movieId: trackedId);
    }
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  int get _effectiveId =>
      ((_series?['id'] ?? _series?['local_series_id'] ?? widget.seriesId ?? _series?['tmdb_id'] ?? widget.tmdbId) as num?)
          ?.toInt() ??
      0;

  int? get _localSeriesId {
    final raw = _series?['id'] ?? _series?['local_series_id'] ?? widget.seriesId;
    if (raw is num && (_series?['in_cms'] == true || widget.seriesId != null || _series?['is_published'] == true)) {
      return raw.toInt();
    }
    return null;
  }

  int? get _tmdbId =>
      ((_series?['tmdb_id'] ?? widget.tmdbId) as num?)?.toInt();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      Map<String, dynamic>? sr;
      if (widget.seriesId != null) {
        sr = await _api.getUnifiedSeriesDetail(widget.seriesId!, byTmdb: false).catchError((_) => null);
        sr ??= await _api.getPublishedSeriesDetail(widget.seriesId!).catchError((_) => null);
      }
      if (sr == null && widget.tmdbId != null) {
        sr = await _api.getUnifiedSeriesDetail(widget.tmdbId!, byTmdb: true);
      }
      if (!mounted) return;
      if (sr == null) {
        setState(() {
          _error = 'Unable to load series details.';
          _loading = false;
        });
        return;
      }

      // Default to Season 1 (skip Season 0 Specials initially if Season 1+ exists)
      final seasons = List<Map<String, dynamic>>.from(sr['seasons'] ?? []);
      int initialIdx = 0;
      final firstRegularIdx = seasons.indexWhere((s) => ((s['season_number'] as num?)?.toInt() ?? 0) >= 1);
      if (firstRegularIdx >= 0) {
        initialIdx = firstRegularIdx;
      }

      setState(() {
        _series = sr;
        _selectedSeasonIdx = initialIdx;
        _isNotified = sr!['is_notified'] == true;
        _isFavorite = sr['is_favorite'] == true;
        _isWatchLater = sr['is_watch_later'] == true;
        _userRating = (sr['user_rating'] as num?)?.toInt() ?? 0;
        _loading = false;
      });
      await _ensureSeasonEpisodesLoaded(_selectedSeasonIdx);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load series details.';
        _loading = false;
      });
    }
  }

  Future<void> _ensureSeasonEpisodesLoaded(int seasonIndex) async {
    final sr = _series;
    if (sr == null) return;
    final seasons = List<Map<String, dynamic>>.from(sr['seasons'] ?? []);
    if (seasonIndex < 0 || seasonIndex >= seasons.length) return;
    final sn = Map<String, dynamic>.from(seasons[seasonIndex]);
    final existingEps = sn['episodes'];
    if (existingEps is List && existingEps.isNotEmpty) return;

    final tmdbId = _tmdbId;
    final snNum = (sn['season_number'] as num?)?.toInt();
    if (tmdbId == null || snNum == null) return;

    setState(() => _loadingSeasonEps = true);
    try {
      final eps = await _api.getTmdbSeasonEpisodes(tmdbId, snNum);
      if (!mounted) return;
      setState(() {
        sn['episodes'] = eps;
        seasons[seasonIndex] = sn;
        _series = {...sr, 'seasons': seasons};
        _loadingSeasonEps = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingSeasonEps = false);
    }
  }

  String _formatCanonicalContentType(String? ct) {
    switch ((ct ?? 'tv_series').toLowerCase()) {
      case 'miniseries':
        return 'MINISERIES';
      case 'anime_series':
        return 'ANIME SERIES';
      case 'animated_series':
        return 'ANIMATED SERIES';
      case 'documentary_series':
        return 'DOCUSERIES';
      case 'multipart_content':
        return 'MULTIPART';
      case 'tv_special':
        return 'TV SPECIAL';
      default:
        return 'TV SERIES';
    }
  }

  String _formatDuration(dynamic secondsOrMinutes) {
    if (secondsOrMinutes == null) return '';
    final val = (secondsOrMinutes as num).toInt();
    if (val <= 0) return '';
    final mins = val > 240 ? (val / 60).round() : val;
    if (mins >= 60) {
      final h = mins ~/ 60;
      final m = mins % 60;
      return m > 0 ? '${h}h ${m}m' : '${h}h';
    }
    return '${mins}m';
  }

  Future<void> _toggleNotify({String mediaType = 'tv', int? contentId, String? title}) async {
    final sr = _series;
    if (sr == null) return;
    final cid = contentId ?? _effectiveId;
    final itemTitle = title ?? sr['title']?.toString() ?? 'Series';
    if (mediaType == 'tv' && _isNotified) {
      await _api.unsubscribeNotifyMe(mediaType: 'tv', contentId: cid);
      if (!mounted) return;
      setState(() => _isNotified = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Removed from availability notifications')),
      );
    } else {
      await _api.subscribeNotifyMe(
        mediaType: mediaType,
        contentId: cid,
        title: itemTitle,
        tmdbId: _tmdbId,
      );
      if (!mounted) return;
      if (mediaType == 'tv') setState(() => _isNotified = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('We will notify you as soon as "$itemTitle" becomes available to stream!')),
      );
    }
  }

  Future<void> _handleToggleFavorite() async {
    final id = _effectiveId;
    if (id <= 0) return;
    final next = !_isFavorite;
    setState(() => _isFavorite = next);
    try {
      final res = await _api.toggleSeriesFavorite(id);
      if (mounted) setState(() => _isFavorite = res);
    } catch (_) {}
  }

  Future<void> _handleToggleWatchLater() async {
    final id = _effectiveId;
    if (id <= 0) return;
    final next = !_isWatchLater;
    setState(() => _isWatchLater = next);
    try {
      final res = await _api.toggleSeriesWatchLater(id);
      if (mounted) setState(() => _isWatchLater = res);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_isWatchLater ? 'Added to Watch Later' : 'Removed from Watch Later')),
        );
      }
    } catch (_) {}
  }

  void _showRateDialog({int? episodeId, String? episodeTitle}) {
    int tempRating = _userRating > 0 ? _userRating : 8;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF181826),
          title: Text(
            episodeTitle != null ? 'Rate $episodeTitle' : 'Rate ${_series?['title'] ?? 'Series'}',
            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$tempRating / 10',
                style: const TextStyle(color: accentGold, fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Slider(
                value: tempRating.toDouble(),
                min: 1,
                max: 10,
                divisions: 9,
                activeColor: accentGold,
                onChanged: (v) => setDialogState(() => tempRating = v.round()),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: primaryPurple),
              onPressed: () async {
                Navigator.pop(ctx);
                if (episodeId != null) {
                  await _api.rateEpisode(episodeId, tempRating).catchError((_) => null);
                } else {
                  final saved = await _api.rateSeries(_effectiveId, tempRating).catchError((_) => null);
                  if (mounted) setState(() => _userRating = saved ?? tempRating);
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Rated $tempRating/10!')),
                  );
                }
              },
              child: const Text('Submit Rating', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  void _showReportDialog() {
    final controller = TextEditingController();
    String reason = 'Broken Video / Stream';
    const reasons = [
      'Broken Video / Stream',
      'Missing Episodes',
      'Wrong Metadata / Artwork',
      'Audio / Subtitle Sync Issue',
      'Inappropriate Content',
    ];
    bool submitting = false;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF181826),
          title: const Text(
            'Report Series or Episode Issue',
            style: TextStyle(color: Colors.white, fontSize: 16),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: reason,
                dropdownColor: const Color(0xFF1E1E30),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: const InputDecoration(
                  labelText: 'Issue Category',
                  labelStyle: TextStyle(color: Colors.white60),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Colors.white24),
                  ),
                ),
                items: reasons
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => reason = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 3,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  hintText:
                      'Describe missing episodes, broken stream, wrong metadata, or subtitle sync issue...',
                  hintStyle: TextStyle(color: Colors.white38, fontSize: 13),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Colors.white24),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: primaryPurple),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: primaryPurple),
              onPressed: submitting
                  ? null
                  : () async {
                      final details = controller.text.trim();
                      final targetId = (_series?['tmdb_id'] as num?)?.toInt() ??
                          (_series?['id'] as num?)?.toInt() ??
                          widget.tmdbId ??
                          widget.seriesId ??
                          0;
                      setDialogState(() => submitting = true);
                      await _api.reportContent(
                        targetId,
                        reason,
                        details: details.isEmpty
                            ? 'Series issue reported from app'
                            : details,
                      );
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Thank you. Your report has been sent to our content moderation team.',
                            ),
                            backgroundColor: Colors.green,
                          ),
                        );
                      }
                    },
              child: submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Submit Report', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    ).whenComplete(controller.dispose);
  }

  void _showSeasonDownloadSheet(Map<String, dynamic>? activeSeason) {
    final sr = _series;
    if (sr == null) return;
    final seasons = List<Map<String, dynamic>>.from(sr['seasons'] ?? []);
    final sn = activeSeason ?? (seasons.isNotEmpty ? seasons[_selectedSeasonIdx] : null);
    final eps = List<Map<String, dynamic>>.from(sn?['episodes'] ?? []);
    final playableEps = eps.where((e) => e['is_playable'] == true && e['id'] != null).toList();
    String selectedQuality = '720p';

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141422),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.download_for_offline_rounded, color: primaryPurpleLight, size: 26),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Offline Downloads • ${sn?['title'] ?? 'Season'}',
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                playableEps.isEmpty
                    ? 'No playable episodes in this season are ready for offline download yet.'
                    : '${playableEps.length} playable episode(s) available in this season (Gold & Diamond plans).',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Text('Quality:', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(width: 12),
                  for (final q in ['720p', '1080p', '4K'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(q),
                        selected: selectedQuality == q,
                        selectedColor: primaryPurple,
                        labelStyle: TextStyle(
                          color: selectedQuality == q ? Colors.white : Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                        onSelected: (_) => setSheetState(() => selectedQuality = q),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (playableEps.isNotEmpty && _localSeriesId != null)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryPurple,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      try {
                        final res = await _api.startSeasonDownload(
                          seriesId: _localSeriesId!,
                          seasonNumber: (sn?['season_number'] as num?)?.toInt() ?? 1,
                          quality: selectedQuality,
                        );
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(res?['message']?.toString() ?? 'Season queued for offline download!'),
                          ),
                        );
                      } catch (err) {
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Offline downloads require an active Gold or Diamond subscription.'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.downloading_rounded, color: Colors.white),
                    label: Text(
                      'Download Entire ${sn?['title'] ?? 'Season'} (${playableEps.length} Episodes)',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openEpisodePlayer(Map<String, dynamic> ep, {int? seasonNumber}) async {
    final epId = (ep['id'] as num?)?.toInt();
    if (epId == null) return;
    final snNum = seasonNumber ?? (ep['season_number'] as num?)?.toInt() ?? 1;
    final epNum = (ep['episode_number'] as num?)?.toInt() ?? 1;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EpisodePlayerScreen(
          episodeId: epId,
          seriesId: _localSeriesId,
          seriesTitle: _series?['title']?.toString() ?? 'Series',
          episodeTitle: 'S${snNum.toString().padLeft(2, '0')}E${epNum.toString().padLeft(2, '0')} • ${ep['title'] ?? 'Episode'}',
        ),
      ),
    );
    _load();
  }

  Future<void> _launchTrailer(String? url) async {
    if (url == null || url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _openSeasonPickerModal(List<Map<String, dynamic>> seasons) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF121220),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (ctx, scrollController) => Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(
                children: [
                  const Icon(Icons.layers_rounded, color: primaryPurpleLight),
                  const SizedBox(width: 10),
                  Text(
                    'Select Season (${seasons.length})',
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            const Divider(color: Colors.white12, height: 1),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                padding: const EdgeInsets.all(16),
                itemCount: seasons.length,
                itemBuilder: (ctx, i) {
                  final sn = seasons[i];
                  final selected = i == _selectedSeasonIdx;
                  final snNum = (sn['season_number'] as num?)?.toInt() ?? (i + 1);
                  final isSpecials = snNum == 0 || sn['is_specials'] == true;
                  final epCount = sn['episode_count'] ?? (sn['episodes'] as List?)?.length ?? 0;
                  final poster = sn['poster_url']?.toString() ?? _series?['poster_url']?.toString() ?? '';
                  final airYear = (sn['air_date']?.toString() ?? '').length >= 4
                      ? sn['air_date'].toString().substring(0, 4)
                      : '';
                  return InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _selectedSeasonIdx = i);
                      _ensureSeasonEpisodesLoaded(i);
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: selected ? primaryPurple.withValues(alpha: 0.22) : const Color(0xFF1A1A2B),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected ? primaryPurpleLight : Colors.white10,
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(
                              width: 52,
                              height: 74,
                              child: poster.isNotEmpty
                                  ? CachedNetworkImage(imageUrl: poster, fit: BoxFit.cover)
                                  : Container(
                                      color: Colors.white10,
                                      child: const Icon(Icons.tv, color: Colors.white38),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        sn['title']?.toString() ?? (isSpecials ? 'Specials' : 'Season $snNum'),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ),
                                    if (isSpecials) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.amber.withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'SPECIALS',
                                          style: TextStyle(color: Colors.amber, fontSize: 9, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$epCount Episodes${airYear.isNotEmpty ? ' • $airYear' : ''}',
                                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                                ),
                                if ((sn['description']?.toString() ?? '').isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    sn['description'].toString(),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (selected)
                            const Icon(Icons.check_circle_rounded, color: primaryPurpleLight),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openEpisodeDetailSheet(Map<String, dynamic> ep, int seasonNumber) async {
    Map<String, dynamic> fullEp = Map<String, dynamic>.from(ep);
    final epId = (ep['id'] as num?)?.toInt();
    final epNum = (ep['episode_number'] as num?)?.toInt() ?? 1;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF121220),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final isPlayable = fullEp['is_playable'] == true && epId != null;
          final isWatched = fullEp['completed'] == true;
          final thumb = fullEp['still_url']?.toString().isNotEmpty == true
              ? fullEp['still_url'].toString()
              : (fullEp['thumbnail_url']?.toString() ?? _series?['background_url']?.toString() ?? '');
          final guestStars = List<Map<String, dynamic>>.from(fullEp['guest_stars'] ?? []);
          final directors = List<String>.from(
            (fullEp['directors'] as List?)?.map((e) => e.toString()) ?? const [],
          );
          final writers = List<String>.from(
            (fullEp['writers'] as List?)?.map((e) => e.toString()) ?? const [],
          );
          final subtitles = List<Map<String, dynamic>>.from(fullEp['subtitles'] ?? []);
          final audioTracks = List<Map<String, dynamic>>.from(fullEp['audio_tracks'] ?? []);
          final availLabel = fullEp['availability_label']?.toString() ??
              (isPlayable ? 'Playable' : 'Not Yet Available');

          return DraggableScrollableSheet(
            initialChildSize: 0.78,
            minChildSize: 0.5,
            maxChildSize: 0.94,
            expand: false,
            builder: (ctx, scrollCtrl) => ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(20),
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
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (thumb.isNotEmpty)
                          CachedNetworkImage(imageUrl: thumb, fit: BoxFit.cover)
                        else
                          Container(color: Colors.white10),
                        Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black87],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 14,
                          bottom: 12,
                          right: 14,
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: primaryPurple,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'S${seasonNumber.toString().padLeft(2, '0')} • E${epNum.toString().padLeft(2, '0')}',
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (_formatDuration(fullEp['duration'] ?? fullEp['runtime_minutes']).isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    _formatDuration(fullEp['duration'] ?? fullEp['runtime_minutes']),
                                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                                  ),
                                ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isPlayable ? Colors.green.shade700 : Colors.blueGrey.shade800,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  availLabel,
                                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  fullEp['title']?.toString() ?? 'Episode $epNum',
                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    if ((fullEp['air_date']?.toString() ?? '').isNotEmpty)
                      Text(
                        'Aired: ${fullEp['air_date']}',
                        style: const TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    if (((fullEp['vote_average'] as num?)?.toDouble() ?? 0) > 0)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.star_rounded, color: accentGold, size: 15),
                          const SizedBox(width: 3),
                          Text(
                            ((fullEp['vote_average'] as num).toDouble()).toStringAsFixed(1),
                            style: const TextStyle(color: accentGold, fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    if ((fullEp['production_code']?.toString() ?? '').isNotEmpty)
                      Text(
                        'Prod. #${fullEp['production_code']}',
                        style: const TextStyle(color: Colors.white38, fontSize: 12),
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                // Primary Episode Action
                if (isPlayable)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryPurple,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openEpisodePlayer(fullEp, seasonNumber: seasonNumber);
                    },
                    icon: const Icon(Icons.play_arrow_rounded, color: Colors.white),
                    label: Text(
                      ((fullEp['progress_seconds'] as num?)?.toInt() ?? 0) > 0 && !isWatched
                          ? 'Resume Episode (${((fullEp['progress_seconds'] as num).toInt() ~/ 60)}m in)'
                          : 'Play Episode',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  )
                else
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.amber),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _toggleNotify(
                        mediaType: 'episode',
                        contentId: epId ?? (seasonNumber * 1000 + epNum),
                        title: '${_series?['title'] ?? 'Series'} S${seasonNumber}E$epNum',
                      );
                    },
                    icon: const Icon(Icons.notifications_none_rounded, color: Colors.amber),
                    label: const Text(
                      'Notify Me When Episode Is Available',
                      style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold),
                    ),
                  ),

                const SizedBox(height: 14),

                // Episode Quick Actions Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    if (epId != null)
                      _buildMiniAction(
                        icon: isWatched ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded,
                        label: isWatched ? 'Watched' : 'Mark Watched',
                        color: isWatched ? Colors.greenAccent : Colors.white70,
                        onTap: () async {
                          final nextState = !isWatched;
                          await _api.markEpisodeWatched(epId, watched: nextState).catchError((_) => null);
                          setSheetState(() => fullEp['completed'] = nextState);
                          _load();
                        },
                      ),
                    if (isPlayable)
                      _buildMiniAction(
                        icon: Icons.download_rounded,
                        label: 'Download',
                        onTap: () async {
                          try {
                            await _api.startEpisodeDownload(
                              episodeId: epId,
                              seasonNumber: seasonNumber,
                              episodeNumber: epNum,
                            );
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Episode download started!')),
                            );
                          } catch (_) {
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Offline downloads require a Gold or Diamond plan.')),
                            );
                          }
                        },
                      ),
                    if (epId != null)
                      _buildMiniAction(
                        icon: Icons.star_border_rounded,
                        label: 'Rate Ep',
                        onTap: () => _showRateDialog(
                          episodeId: epId,
                          episodeTitle: 'S${seasonNumber}E$epNum: ${fullEp['title']}',
                        ),
                      ),
                    _buildMiniAction(
                      icon: Icons.auto_awesome_rounded,
                      label: 'Vies AI',
                      color: primaryPurpleLight,
                      onTap: () {
                        Navigator.pop(ctx);
                        ContextualViesAiSheet.show(
                          context,
                          title: '${_series?['title'] ?? 'Series'} - S${seasonNumber}E$epNum: ${fullEp['title']}',
                          contentId: _effectiveId.toString(),
                          contextType: 'series',
                          seasonNumber: seasonNumber,
                          episodeNumber: epNum,
                        );
                      },
                    ),
                    _buildMiniAction(
                      icon: Icons.share_rounded,
                      label: 'Share',
                      onTap: () {
                        Share.share(
                          'Watch ${_series?['title'] ?? 'Series'} S${seasonNumber}E$epNum "${fullEp['title']}" on ViesMFlix!',
                        );
                      },
                    ),
                  ],
                ),

                const SizedBox(height: 18),
                Text(
                  (fullEp['description']?.toString().isNotEmpty == true)
                      ? fullEp['description'].toString()
                      : 'No synopsis available for this episode.',
                  style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5),
                ),

                if (directors.isNotEmpty || writers.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (directors.isNotEmpty)
                          Text(
                            'Directed by: ${directors.join(', ')}',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        if (writers.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Written by: ${writers.join(', ')}',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],

                if (subtitles.isNotEmpty || audioTracks.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (audioTracks.isNotEmpty)
                        _buildInfoPill(
                          Icons.record_voice_over_rounded,
                          'Audio: ${audioTracks.map((a) => a['language_label'] ?? 'English').join(', ')}',
                        ),
                      if (subtitles.isNotEmpty)
                        _buildInfoPill(
                          Icons.subtitles_rounded,
                          'Subtitles: ${subtitles.map((s) => s['language_label'] ?? 'English').join(', ')}',
                        ),
                    ],
                  ),
                ],

                if (guestStars.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const Text(
                    'Guest Stars',
                    style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: guestStars.map((g) {
                      return Chip(
                        backgroundColor: const Color(0xFF1D1D30),
                        label: Text(
                          '${g['name']}${g['role'] != null ? ' as ${g['role']}' : ''}',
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
      ),
    );

    // Fetch enriched episode credits/details asynchronously if needed
    if (epId != null) {
      final enriched = await _api.getEpisodeDetail(epId);
      if (enriched != null && mounted) {
        fullEp.addAll(enriched);
      }
    } else if (_tmdbId != null) {
      final enriched = await _api.getTmdbEpisodeDetail(_tmdbId!, seasonNumber, epNum);
      if (enriched != null && mounted) {
        fullEp.addAll(enriched);
      }
    }
  }

  Widget _buildMiniAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color color = Colors.white70,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(color: color, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoPill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white60),
          const SizedBox(width: 6),
          Flexible(
            child: Text(text, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ),
        ],
      ),
    );
  }

  Widget _buildBadge(String label, {Color? bgColor, Color? textColor}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor ?? Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white24, width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor ?? Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Color(0xFF0B0B12),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null || _series == null) {
      return Scaffold(
        backgroundColor: const Color(0xFF0B0B12),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text(widget.initialTitle ?? 'Series'),
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 42),
              const SizedBox(height: 12),
              Text(_error ?? 'Series not found', style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final sr = _series!;
    final seasons = List<Map<String, dynamic>>.from(sr['seasons'] ?? []);
    final activeSeason = (_selectedSeasonIdx >= 0 && _selectedSeasonIdx < seasons.length)
        ? seasons[_selectedSeasonIdx]
        : null;
    final allSeasonEpisodes = List<Map<String, dynamic>>.from(activeSeason?['episodes'] ?? []);
    final episodes = allSeasonEpisodes.where((ep) {
      if (_episodeFilter == 'playable') return ep['is_playable'] == true;
      if (_episodeFilter == 'unwatched') return ep['completed'] != true;
      return true;
    }).toList();

    final isSeriesPlayable = sr['is_playable'] == true ||
        allSeasonEpisodes.any((e) => e['is_playable'] == true && e['id'] != null);
    final availLabel = sr['availability_label']?.toString() ??
        (isSeriesPlayable ? 'Available to Stream' : 'Metadata Only — Not Yet Available');
    final posterUrl = sr['poster_url']?.toString() ?? '';
    final backdropUrl = (sr['background_url']?.toString().isNotEmpty == true)
        ? sr['background_url'].toString()
        : posterUrl;
    final voteAvg = (sr['vote_average'] as num?)?.toDouble() ?? 0.0;
    final contentTypeLabel = _formatCanonicalContentType(sr['content_type']?.toString());
    final statusLabel = sr['status']?.toString() ?? sr['tmdb_status']?.toString() ?? 'Returning Series';
    final contentRating = sr['content_rating']?.toString() ?? 'TV-14';
    final country = sr['country']?.toString() ?? 'US';
    final releaseYear = sr['release_year']?.toString() ??
        ((sr['first_air_date']?.toString() ?? '').length >= 4
            ? sr['first_air_date'].toString().substring(0, 4)
            : '');
    final totalSeasons = (sr['number_of_seasons'] as num?)?.toInt() ??
        (sr['season_count'] as num?)?.toInt() ??
        seasons.where((s) => ((s['season_number'] as num?)?.toInt() ?? 1) > 0).length;
    final totalEpisodes = (sr['number_of_episodes'] as num?)?.toInt() ??
        (sr['total_episodes'] as num?)?.toInt() ??
        (sr['episode_count'] as num?)?.toInt() ??
        allSeasonEpisodes.length;
    final trailerUrl = sr['trailer_url']?.toString() ?? '';
    final userProgress = sr['user_progress'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(sr['user_progress'])
        : null;

    // Resolve Primary CTA Target Episode
    Map<String, dynamic>? targetEpisode = userProgress?['target_episode'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(userProgress!['target_episode'])
        : null;
    if (targetEpisode == null || targetEpisode['is_playable'] != true) {
      targetEpisode = allSeasonEpisodes.cast<Map<String, dynamic>?>().firstWhere(
            (e) => e != null && e['is_playable'] == true && e['id'] != null,
            orElse: () => null,
          );
    }
    final ctaMode = userProgress?['cta_mode']?.toString() ?? 'start';
    final watchedTotal = (userProgress?['watched_episodes'] as num?)?.toInt() ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B12),
      body: NestedScrollView(
        headerSliverBuilder: (ctx, innerScrolled) => [
          SliverAppBar(
            expandedHeight: 340,
            pinned: true,
            backgroundColor: const Color(0xFF0B0B12),
            actions: [
              IconButton(
                tooltip: 'Ask Vies AI',
                icon: const Icon(Icons.auto_awesome_rounded, color: primaryPurpleLight),
                onPressed: () {
                  final activeSnNum = (activeSeason?['season_number'] as num?)?.toInt();
                  ContextualViesAiSheet.show(
                    context,
                    title: sr['title']?.toString() ?? 'Series',
                    contentId: _effectiveId.toString(),
                    contextType: 'series',
                    seasonNumber: activeSnNum,
                  );
                },
              ),
              IconButton(
                tooltip: 'Share Series',
                icon: const Icon(Icons.share_rounded),
                onPressed: () {
                  Share.share('Check out "${sr['title']}" on ViesMFlix!');
                },
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (backdropUrl.isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: backdropUrl,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => Container(color: const Color(0xFF1A1A2E)),
                    )
                  else
                    Container(color: const Color(0xFF1A1A2E)),
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.0, 0.45, 1.0],
                        colors: [
                          Colors.black45,
                          Color(0x990B0B12),
                          Color(0xFF0B0B12),
                        ],
                      ),
                    ),
                  ),
                  // Poster + Hero Summary Overlay
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (posterUrl.isNotEmpty)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 96,
                              height: 142,
                              child: CachedNetworkImage(
                                imageUrl: posterUrl,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        if (posterUrl.isNotEmpty) const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isSeriesPlayable ? Colors.green.shade700 : Colors.amber.shade800,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  availLabel,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                sr['title']?.toString() ?? widget.initialTitle ?? 'Series',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if ((sr['tagline']?.toString() ?? '').isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  sr['tagline'].toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Text(
                                '${totalSeasons > 0 ? '$totalSeasons Season${totalSeasons > 1 ? 's' : ''}' : ''}'
                                '${totalEpisodes > 0 ? ' • $totalEpisodes Episodes' : ''}'
                                '${releaseYear.isNotEmpty ? ' • $releaseYear' : ''}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Metadata Badges, Dynamic Primary CTA, 8-Item Action Matrix & TabBar
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Metadata Badges Row
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (voteAvg > 0)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded, color: accentGold, size: 18),
                            const SizedBox(width: 3),
                            Text(
                              voteAvg.toStringAsFixed(1),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      _buildBadge(
                        contentTypeLabel,
                        bgColor: primaryPurple.withValues(alpha: 0.25),
                        textColor: primaryPurpleLight,
                      ),
                      _buildBadge(contentRating),
                      _buildBadge('Origin: $country'),
                      _buildBadge(statusLabel),
                      if (isSeriesPlayable && (sr['streaming_quality']?.toString() ?? '').isNotEmpty)
                        _buildBadge(sr['streaming_quality'].toString()),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Genres
                  if ((sr['genres'] as List?)?.isNotEmpty == true)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: (sr['genres'] as List)
                          .map(
                            (g) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: primaryPurple.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: primaryPurple.withValues(alpha: 0.4)),
                              ),
                              child: Text(
                                g.toString(),
                                style: const TextStyle(
                                  color: primaryPurpleLight,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),

                  // Series Watch Progress Bar (when user has watched episodes)
                  if (watchedTotal > 0 && totalEpisodes > 0) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: (watchedTotal / totalEpisodes).clamp(0.0, 1.0),
                              minHeight: 5,
                              backgroundColor: Colors.white12,
                              valueColor: const AlwaysStoppedAnimation<Color>(primaryPurpleLight),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '$watchedTotal / $totalEpisodes watched',
                          style: const TextStyle(color: Colors.white60, fontSize: 11),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 16),

                  // Dynamic Primary Action Button(s)
                  Row(
                    children: [
                      if (targetEpisode != null && targetEpisode['id'] != null)
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryPurple,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: () => _openEpisodePlayer(
                              targetEpisode!,
                              seasonNumber: (targetEpisode['season_number'] as num?)?.toInt() ?? 1,
                            ),
                            icon: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 24),
                            label: Text(
                              ctaMode == 'continue'
                                  ? 'Continue S${targetEpisode['season_number'] ?? 1} E${targetEpisode['episode_number'] ?? 1}'
                                  : ctaMode == 'up_next'
                                      ? 'Play Next • S${targetEpisode['season_number'] ?? 1} E${targetEpisode['episode_number'] ?? 1}'
                                      : 'Start Watching S${targetEpisode['season_number'] ?? 1} E${targetEpisode['episode_number'] ?? 1}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        )
                      else ...[
                        if (trailerUrl.isNotEmpty) ...[
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryPurple,
                                padding: const EdgeInsets.symmetric(vertical: 15),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              onPressed: () => _launchTrailer(trailerUrl),
                              icon: const Icon(Icons.play_circle_outline_rounded, color: Colors.white),
                              label: const Text(
                                'Watch Trailer',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: _isNotified ? Colors.amber : Colors.white38),
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: _toggleNotify,
                            icon: Icon(
                              _isNotified ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
                              color: _isNotified ? Colors.amber : Colors.white,
                            ),
                            label: Text(
                              _isNotified ? 'Notifying You' : 'Notify Me',
                              style: TextStyle(
                                color: _isNotified ? Colors.amber : Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),

                  const SizedBox(height: 16),

                  // 8-Item User Action Matrix Card (Consistent with MovieDetailScreen)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _buildMiniAction(
                              icon: _isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              label: 'Favorite',
                              color: _isFavorite ? Colors.redAccent : Colors.white70,
                              onTap: _handleToggleFavorite,
                            ),
                            _buildMiniAction(
                              icon: _isWatchLater ? Icons.watch_later_rounded : Icons.watch_later_outlined,
                              label: 'Watch Later',
                              color: _isWatchLater ? primaryPurpleLight : Colors.white70,
                              onTap: _handleToggleWatchLater,
                            ),
                            _buildMiniAction(
                              icon: Icons.download_rounded,
                              label: 'Download',
                              onTap: () => _showSeasonDownloadSheet(activeSeason),
                            ),
                            _buildMiniAction(
                              icon: _userRating > 0 ? Icons.star_rounded : Icons.star_border_rounded,
                              label: _userRating > 0 ? 'Rated $_userRating/10' : 'Rate',
                              color: _userRating > 0 ? accentGold : Colors.white70,
                              onTap: _showRateDialog,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _buildMiniAction(
                              icon: Icons.emoji_events_rounded,
                              label: 'Quiz & Rewards',
                              color: accentGold,
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const GamificationDashboard()),
                                );
                              },
                            ),
                            _buildMiniAction(
                              icon: Icons.auto_awesome_rounded,
                              label: 'Vies AI Deep Dive',
                              color: primaryPurpleLight,
                              onTap: () {
                                final activeSnNum = (activeSeason?['season_number'] as num?)?.toInt();
                                ContextualViesAiSheet.show(
                                  context,
                                  title: sr['title']?.toString() ?? 'Series',
                                  contentId: _effectiveId.toString(),
                                  contextType: 'series',
                                  seasonNumber: activeSnNum,
                                );
                              },
                            ),
                            _buildMiniAction(
                              icon: Icons.share_rounded,
                              label: 'Share',
                              onTap: () {
                                Share.share('Watch "${sr['title']}" on ViesMFlix!');
                              },
                            ),
                            _buildMiniAction(
                              icon: Icons.flag_outlined,
                              label: 'Report',
                              onTap: _showReportDialog,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),

          // Sticky TabBar
          SliverPersistentHeader(
            pinned: true,
            delegate: _SliverTabBarDelegate(
              TabBar(
                controller: _tabController,
                isScrollable: true,
                indicatorColor: primaryPurpleLight,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white54,
                labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                tabs: const [
                  Tab(text: 'Episodes'),
                  Tab(text: 'Overview'),
                  Tab(text: 'Cast & Crew'),
                  Tab(text: 'Trailers'),
                  Tab(text: 'More Like This'),
                ],
              ),
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabController,
          children: [
            _buildEpisodesTab(seasons, activeSeason, episodes, allSeasonEpisodes.length),
            _buildOverviewTab(sr),
            _buildCastTab(sr),
            _buildTrailersTab(sr),
            _buildMoreLikeThisTab(sr),
          ],
        ),
      ),
    );
  }

  Widget _buildEpisodesTab(
    List<Map<String, dynamic>> seasons,
    Map<String, dynamic>? activeSeason,
    List<Map<String, dynamic>> episodes,
    int totalSeasonEpisodes,
  ) {
    final activeSnNum = (activeSeason?['season_number'] as num?)?.toInt() ?? (_selectedSeasonIdx + 1);
    final activeSeasonId = (activeSeason?['id'] as num?)?.toInt();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        // Season Picker Trigger + Quick Horizontal Chips + Episode Filter
        if (seasons.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              InkWell(
                onTap: () => _openSeasonPickerModal(seasons),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A1A2B),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: primaryPurpleLight.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.layers_rounded, color: primaryPurpleLight, size: 16),
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: Text(
                          activeSeason?['title']?.toString() ?? 'Season $activeSnNum',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '($totalSeasonEpisodes)',
                        style: const TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white70, size: 18),
                    ],
                  ),
                ),
              ),
              // Filter pills (horizontally scrollable or wrapped so narrow screens never overflow)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final f in [
                      ('all', 'All'),
                      ('playable', 'Playable'),
                      ('unwatched', 'Unwatched'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          label: Text(f.$2),
                          selected: _episodeFilter == f.$1,
                          selectedColor: primaryPurple,
                          backgroundColor: const Color(0xFF171726),
                          labelStyle: TextStyle(
                            color: _episodeFilter == f.$1 ? Colors.white : Colors.white60,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                          onSelected: (_) => setState(() => _episodeFilter = f.$1),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),

          if (seasons.length > 1) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: seasons.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (ctx, i) {
                  final sn = seasons[i];
                  final selected = i == _selectedSeasonIdx;
                  final snNum = (sn['season_number'] as num?)?.toInt() ?? (i + 1);
                  final label = snNum == 0 ? 'Specials' : (sn['title']?.toString() ?? 'Season $snNum');
                  return ChoiceChip(
                    label: Text(label),
                    selected: selected,
                    selectedColor: primaryPurple,
                    backgroundColor: const Color(0xFF181826),
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.white70,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                    onSelected: (_) {
                      setState(() => _selectedSeasonIdx = i);
                      _ensureSeasonEpisodesLoaded(i);
                    },
                  );
                },
              ),
            ),
          ],

          // Season Overview Summary Card
          if ((activeSeason?['description']?.toString() ?? '').isNotEmpty || activeSeasonId != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      (activeSeason?['description']?.toString().isNotEmpty == true)
                          ? activeSeason!['description'].toString()
                          : '${activeSeason?['title'] ?? 'Season $activeSnNum'} • $totalSeasonEpisodes Episodes',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ),
                  if (activeSeasonId != null)
                    TextButton.icon(
                      onPressed: () async {
                        await _api.markSeasonWatched(activeSeasonId, watched: true).catchError((_) => null);
                        _load();
                      },
                      icon: const Icon(Icons.done_all_rounded, size: 15, color: primaryPurpleLight),
                      label: const Text(
                        'Mark Season Watched',
                        style: TextStyle(color: primaryPurpleLight, fontSize: 11),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
        ],

        if (_loadingSeasonEps)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (episodes.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFF151522),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              _episodeFilter != 'all'
                  ? 'No episodes match the "$_episodeFilter" filter in this season.'
                  : 'No episodes listed for this season yet.',
              style: const TextStyle(color: Colors.white60),
              textAlign: TextAlign.center,
            ),
          )
        else
          ...episodes.map((ep) => _buildEpisodeCard(ep, activeSnNum)),
      ],
    );
  }

  Widget _buildEpisodeCard(Map<String, dynamic> ep, int seasonNumber) {
    final epId = (ep['id'] as num?)?.toInt();
    final epNum = (ep['episode_number'] as num?)?.toInt() ?? 1;
    final prog = (ep['progress_seconds'] as num?)?.toInt() ?? 0;
    final total = (ep['total_seconds'] as num?)?.toInt() ?? (ep['duration'] as num?)?.toInt() ?? 0;
    final ratio = total > 0 ? (prog / total).clamp(0.0, 1.0) : 0.0;
    final isCompleted = ep['completed'] == true;
    final isEpPlayable = ep['is_playable'] == true && epId != null;
    final thumb = (ep['still_url']?.toString().isNotEmpty == true)
        ? ep['still_url'].toString()
        : ((ep['thumbnail_url']?.toString().isNotEmpty == true)
            ? ep['thumbnail_url'].toString()
            : (_series?['background_url']?.toString() ?? ''));
    final availState = ep['availability_state']?.toString() ?? 'metadata_only';
    final availLabel = ep['availability_label']?.toString() ??
        (isEpPlayable ? 'Playable' : 'Not Yet Available');
    final durationLabel = _formatDuration(ep['duration'] ?? ep['runtime_minutes']);

    Color statusColor = Colors.blueGrey.shade700;
    if (isEpPlayable) {
      statusColor = Colors.green.shade700;
    } else if (availState == 'upcoming') {
      statusColor = Colors.cyan.shade700;
    } else if (availState == 'coming_soon') {
      statusColor = Colors.amber.shade800;
    }

    return InkWell(
      onTap: () => _openEpisodeDetailSheet(ep, seasonNumber),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF151522),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isEpPlayable ? Colors.white12 : Colors.white.withValues(alpha: 0.05),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 16:9 Episode Thumbnail
                  GestureDetector(
                    onTap: isEpPlayable
                        ? () => _openEpisodePlayer(ep, seasonNumber: seasonNumber)
                        : () => _openEpisodeDetailSheet(ep, seasonNumber),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 132,
                        height: 78,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (thumb.isNotEmpty)
                              CachedNetworkImage(imageUrl: thumb, fit: BoxFit.cover)
                            else
                              Container(color: Colors.white10),
                            Container(color: Colors.black26),
                            Center(
                              child: Icon(
                                isEpPlayable ? Icons.play_circle_fill_rounded : Icons.info_outline_rounded,
                                color: isEpPlayable ? Colors.white : Colors.white70,
                                size: 34,
                              ),
                            ),
                            Positioned(
                              top: 6,
                              left: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.black87,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'E${epNum.toString().padLeft(2, '0')}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                            if (durationLabel.isNotEmpty)
                              Positioned(
                                bottom: 6,
                                right: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: Colors.black87,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    durationLabel,
                                    style: const TextStyle(color: Colors.white70, fontSize: 9),
                                  ),
                                ),
                              ),
                            if (ratio > 0 || isCompleted)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: LinearProgressIndicator(
                                  value: isCompleted ? 1.0 : ratio,
                                  minHeight: 3.5,
                                  backgroundColor: Colors.white24,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    isCompleted ? Colors.greenAccent : primaryPurpleLight,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Title, Air Date & Availability Badge
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${epNum.toString().padLeft(2, '0')}. ${ep['title'] ?? 'Episode'}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            if (isCompleted)
                              const Padding(
                                padding: EdgeInsets.only(left: 4),
                                child: Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 17),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(color: statusColor, width: 0.7),
                              ),
                              child: Text(
                                availLabel,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if ((ep['air_date']?.toString() ?? '').isNotEmpty)
                              Text(
                                ep['air_date'].toString(),
                                style: const TextStyle(color: Colors.white54, fontSize: 11),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Episode Action Buttons
                  if (isEpPlayable)
                    IconButton(
                      tooltip: 'Play Episode',
                      icon: const Icon(Icons.play_arrow_rounded, color: primaryPurpleLight),
                      onPressed: () => _openEpisodePlayer(ep, seasonNumber: seasonNumber),
                    )
                  else
                    IconButton(
                      tooltip: 'Notify Me',
                      icon: const Icon(Icons.notifications_none_rounded, color: Colors.amber, size: 20),
                      onPressed: () => _toggleNotify(
                        mediaType: 'episode',
                        contentId: epId ?? (seasonNumber * 1000 + epNum),
                        title: '${_series?['title'] ?? 'Series'} S${seasonNumber}E$epNum',
                      ),
                    ),
                ],
              ),
              if ((ep['description']?.toString() ?? '').isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  ep['description'].toString(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white60, fontSize: 12, height: 1.35),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewTab(Map<String, dynamic> sr) {
    final createdBy = List<Map<String, dynamic>>.from(sr['created_by'] ?? []);
    final networks = List<Map<String, dynamic>>.from(sr['networks'] ?? []);
    final companies = List<Map<String, dynamic>>.from(sr['production_companies'] ?? []);
    final nextEp = sr['next_episode_to_air'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(sr['next_episode_to_air'])
        : null;
    final extIds = sr['external_ids'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(sr['external_ids'])
        : <String, dynamic>{};

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Synopsis',
          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          (sr['description']?.toString().isNotEmpty == true)
              ? sr['description'].toString()
              : 'No series overview available.',
          style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.55),
        ),

        if (nextEp != null) ...[
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.cyan.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.cyan.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.event_available_rounded, color: Colors.cyanAccent),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Next Episode Airing • ${nextEp['air_date'] ?? 'TBA'}',
                        style: const TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'S${nextEp['season_number'] ?? 1}E${nextEp['episode_number'] ?? 1}: ${nextEp['title'] ?? 'Upcoming Episode'}',
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF151522),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildDetailRow('Classification', _formatCanonicalContentType(sr['content_type']?.toString())),
              _buildDetailRow('Status', sr['status']?.toString() ?? 'Returning Series'),
              if ((sr['first_air_date']?.toString() ?? '').isNotEmpty)
                _buildDetailRow('First Air Date', sr['first_air_date'].toString()),
              if ((sr['last_air_date']?.toString() ?? '').isNotEmpty)
                _buildDetailRow('Last Air Date', sr['last_air_date'].toString()),
              _buildDetailRow('Parental Rating', sr['content_rating']?.toString() ?? 'TV-14'),
              _buildDetailRow('Country of Origin', sr['country']?.toString() ?? 'US'),
              if ((sr['languages'] as List?)?.isNotEmpty == true)
                _buildDetailRow('Languages', (sr['languages'] as List).join(', ')),
              if (createdBy.isNotEmpty)
                _buildDetailRow('Created By', createdBy.map((c) => c['name']).join(', ')),
              if (networks.isNotEmpty)
                _buildDetailRow('Networks', networks.map((n) => n['name']).join(', ')),
              if (companies.isNotEmpty)
                _buildDetailRow('Production', companies.map((p) => p['name']).join(', ')),
              if ((extIds['imdb_id']?.toString() ?? '').isNotEmpty)
                _buildDetailRow('IMDb ID', extIds['imdb_id'].toString()),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCastTab(Map<String, dynamic> sr) {
    final castCrew = List<Map<String, dynamic>>.from(sr['cast_crew'] ?? sr['cast'] ?? []);
    if (castCrew.isEmpty) {
      return const Center(
        child: Text('No cast & crew information available.', style: TextStyle(color: Colors.white54)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: castCrew.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) {
        final person = castCrew[i];
        final profileUrl = person['profile_url']?.toString() ?? '';
        final epCount = person['episode_count'];
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF151522),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: Colors.white10,
                backgroundImage: profileUrl.isNotEmpty ? CachedNetworkImageProvider(profileUrl) : null,
                child: profileUrl.isEmpty ? const Icon(Icons.person, color: Colors.white54) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      person['name']?.toString() ?? 'Cast Member',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${person['role'] ?? 'Cast'}${epCount != null ? ' • $epCount episodes' : ''}',
                      style: const TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTrailersTab(Map<String, dynamic> sr) {
    final videos = List<Map<String, dynamic>>.from(sr['videos'] ?? []);
    final trailerUrl = sr['trailer_url']?.toString() ?? '';
    if (videos.isEmpty && trailerUrl.isEmpty) {
      return const Center(
        child: Text('No trailers or promotional videos available.', style: TextStyle(color: Colors.white54)),
      );
    }
    final allVideos = videos.isNotEmpty
        ? videos
        : [
            {
              'name': 'Official Series Trailer',
              'type': 'Trailer',
              'site': 'YouTube',
              'url': trailerUrl,
            }
          ];

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: allVideos.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) {
        final v = allVideos[i];
        final url = v['url']?.toString() ??
            (v['key'] != null ? 'https://www.youtube.com/watch?v=${v['key']}' : trailerUrl);
        return ListTile(
          tileColor: const Color(0xFF151522),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          leading: const CircleAvatar(
            backgroundColor: primaryPurple,
            child: Icon(Icons.play_arrow_rounded, color: Colors.white),
          ),
          title: Text(
            v['name']?.toString() ?? 'Trailer',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
          ),
          subtitle: Text(
            '${v['type'] ?? 'Trailer'} • ${v['site'] ?? 'YouTube'}',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          trailing: const Icon(Icons.open_in_new_rounded, color: Colors.white54, size: 18),
          onTap: () => _launchTrailer(url),
        );
      },
    );
  }

  Widget _buildMoreLikeThisTab(Map<String, dynamic> sr) {
    final recs = List<Map<String, dynamic>>.from(sr['recommendations'] ?? []);
    final similar = List<Map<String, dynamic>>.from(sr['similar'] ?? []);
    final combined = <Map<String, dynamic>>[...recs, ...similar];
    final seen = <dynamic>{};
    final items = combined.where((x) {
      final k = x['tmdb_id'] ?? x['id'];
      if (k == null || seen.contains(k)) return false;
      seen.add(k);
      return true;
    }).toList();

    if (items.isEmpty) {
      return const Center(
        child: Text('No related television series found.', style: TextStyle(color: Colors.white54)),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 0.58,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: items.length,
      itemBuilder: (ctx, i) {
        final item = items[i];
        final poster = item['poster_url']?.toString() ?? '';
        final title = (item['title'] ?? item['name'] ?? 'Series').toString();
        final tmdbId = (item['tmdb_id'] ?? item['id']) as num?;
        return GestureDetector(
          onTap: () {
            if (tmdbId == null) return;
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SeriesDetailScreen(
                  tmdbId: tmdbId.toInt(),
                  initialTitle: title,
                ),
              ),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: poster.isNotEmpty
                      ? CachedNetworkImage(imageUrl: poster, fit: BoxFit.cover, width: double.infinity)
                      : Container(
                          color: Colors.white10,
                          child: const Center(child: Icon(Icons.tv, color: Colors.white38)),
                        ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  _SliverTabBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: const Color(0xFF0B0B12),
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(_SliverTabBarDelegate oldDelegate) => false;
}

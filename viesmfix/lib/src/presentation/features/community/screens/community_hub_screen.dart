import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../services/community_api_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/widgets/auth_prompt_sheet.dart';

class CommunityHubScreen extends ConsumerStatefulWidget {
  const CommunityHubScreen({super.key});

  @override
  ConsumerState<CommunityHubScreen> createState() => _CommunityHubScreenState();
}

class _CommunityHubScreenState extends ConsumerState<CommunityHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _api = CommunityApiService.instance;

  bool _loading = true;
  String _selectedCategory = 'all';
  List<Map<String, dynamic>> _collections = [];
  List<Map<String, dynamic>> _discussions = [];
  List<Map<String, dynamic>> _recommendations = [];
  List<Map<String, dynamic>> _members = [];
  final Set<String> _revealedSpoilers = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _errMsg(Object e) {
    if (e is DioException) {
      final d = e.response?.data;
      if (d is Map) {
        final msg = (d['error'] ?? d['detail'] ?? d['message'])?.toString();
        if (msg != null && msg.trim().isNotEmpty) return msg;
      }
    }
    return e.toString().replaceFirst('Exception: ', '');
  }

  bool _requireAuth() {
    final authed = ref.read(authStateProvider).isAuthenticated;
    if (!authed) {
      AuthPromptSheet.show(context);
      return false;
    }
    return true;
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _api.getCollections(category: _selectedCategory),
        _api.getDiscussions(),
        _api.getCommunityRecommendations(),
        _api.getMembers(),
      ]);
      if (!mounted) return;
      setState(() {
        _collections = results[0];
        _discussions = results[1];
        _recommendations = results[2];
        _members = results[3];
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.redAccent : const Color(0xFF10B981),
      ),
    );
  }

  Future<void> _openReportDialog({
    required String targetType,
    required String targetId,
    String? targetUserId,
  }) async {
    if (!_requireAuth()) return;
    String category = 'spam';
    final detailsCtrl = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: const Color(0xFF161422),
          title: const Text('Report Community Content', style: TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: category,
                dropdownColor: const Color(0xFF1E1B2E),
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Reason'),
                items: const [
                  DropdownMenuItem(value: 'spam', child: Text('Spam or Self-Promotion')),
                  DropdownMenuItem(value: 'harassment', child: Text('Harassment or Bullying')),
                  DropdownMenuItem(value: 'hate_speech', child: Text('Hate Speech or Abuse')),
                  DropdownMenuItem(value: 'spoilers', child: Text('Unmarked Spoilers')),
                  DropdownMenuItem(value: 'explicit', child: Text('Explicit / Inappropriate')),
                  DropdownMenuItem(value: 'other', child: Text('Other')),
                ],
                onChanged: (v) => setDlg(() => category = v ?? 'spam'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: detailsCtrl,
                maxLines: 3,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Additional details (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              child: const Text('Submit Report'),
            ),
          ],
        ),
      ),
    );
    if (submitted == true) {
      try {
        await _api.reportAbuse(
          targetType: targetType,
          targetId: targetId,
          targetUserId: targetUserId,
          category: category,
          details: detailsCtrl.text.trim(),
        );
        _showSnack('Report submitted. Thank you for keeping ViesMFlix safe.');
      } catch (e) {
        _showSnack(_errMsg(e), isError: true);
      }
    }
    detailsCtrl.dispose();
  }

  Future<void> _openCreateCollectionSheet() async {
    if (!_requireAuth()) return;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String category = 'african_cinema';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151320),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Create Public Movie Collection',
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: titleCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Collection Title (e.g. Best African Movies)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: category,
                dropdownColor: const Color(0xFF1E1B2E),
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'african_cinema', child: Text('African Cinema')),
                  DropdownMenuItem(value: 'thriller', child: Text('Psychological Thrillers')),
                  DropdownMenuItem(value: 'history', child: Text('Historical Movies')),
                  DropdownMenuItem(value: 'sports', child: Text('Football & Sports Docs')),
                  DropdownMenuItem(value: 'curated', child: Text('General Curated')),
                ],
                onChanged: (v) => setSheet(() => category = v ?? 'curated'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Description',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF7C3AED)),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Publish Public Collection'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true && titleCtrl.text.trim().length >= 3) {
      try {
        final res = await _api.createCollection(
          title: titleCtrl.text.trim(),
          description: descCtrl.text.trim(),
          category: category,
        );
        _showSnack(
          res['moderation_notice']?.toString() ?? 'Public collection created!',
        );
        await _loadAll();
      } catch (e) {
        _showSnack(_errMsg(e), isError: true);
      }
    }
    titleCtrl.dispose();
    descCtrl.dispose();
  }

  Future<void> _openCreateDiscussionSheet() async {
    if (!_requireAuth()) return;
    final titleCtrl = TextEditingController();
    final contentTitleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    String contentType = 'movie';
    bool spoilers = false;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151320),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Start Movie / Series Discussion',
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: contentType,
                  dropdownColor: const Color(0xFF1E1B2E),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Topic Type', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'movie', child: Text('Movie Discussion')),
                    DropdownMenuItem(value: 'series', child: Text('TV Series Discussion')),
                    DropdownMenuItem(value: 'general', child: Text('General Cinema')),
                  ],
                  onChanged: (v) => setSheet(() => contentType = v ?? 'movie'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: contentTitleCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Movie or Series Name (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Discussion Title',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyCtrl,
                  maxLines: 4,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Share your thoughts, theories, or analysis...',
                    border: OutlineInputBorder(),
                  ),
                ),
                CheckboxListTile(
                  value: spoilers,
                  onChanged: (v) => setSheet(() => spoilers = v ?? false),
                  title: const Text('Contains Spoilers', style: TextStyle(color: Colors.amberAccent, fontSize: 13)),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF7C3AED)),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Post Discussion'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true && titleCtrl.text.trim().length >= 4 && bodyCtrl.text.trim().length >= 8) {
      try {
        final res = await _api.createDiscussion(
          title: titleCtrl.text.trim(),
          body: bodyCtrl.text.trim(),
          contentType: contentType,
          contentTitle: contentTitleCtrl.text.trim(),
          containsSpoilers: spoilers,
        );
        _showSnack(res['moderation_notice']?.toString() ?? 'Discussion posted!');
        await _loadAll();
      } catch (e) {
        _showSnack(_errMsg(e), isError: true);
      }
    }
    titleCtrl.dispose();
    contentTitleCtrl.dispose();
    bodyCtrl.dispose();
  }

  Future<void> _openCreateRecommendationSheet() async {
    if (!_requireAuth()) return;
    final sourceCtrl = TextEditingController();
    final recTitleCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151320),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Share a Community Recommendation',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: sourceCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'If you loved... (optional, e.g. Interstellar)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: recTitleCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Watch this title next *',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Why do you recommend it? *',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Post Recommendation'),
              ),
            ),
          ],
        ),
      ),
    );
    if (ok == true && recTitleCtrl.text.trim().isNotEmpty && reasonCtrl.text.trim().length >= 8) {
      try {
        await _api.createRecommendation(
          sourceTitle: sourceCtrl.text.trim(),
          recommendedContentId: recTitleCtrl.text.trim().hashCode.abs() % 900000 + 1,
          recommendedTitle: recTitleCtrl.text.trim(),
          reason: reasonCtrl.text.trim(),
        );
        _showSnack('Recommendation shared with the community!');
        await _loadAll();
      } catch (e) {
        _showSnack(_errMsg(e), isError: true);
      }
    }
    sourceCtrl.dispose();
    recTitleCtrl.dispose();
    reasonCtrl.dispose();
  }

  Future<void> _openPublicProfileSheet(String userId) async {
    try {
      final data = await _api.getPublicProfile(userId);
      if (!mounted) return;
      final profile = Map<String, dynamic>.from(data['profile'] as Map);
      final cols = (data['collections'] as List? ?? []);
      final revs = (data['recent_reviews'] as List? ?? []);
      bool isFollowing = profile['is_following'] == true;

      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: const Color(0xFF151320),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSheet) => DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.72,
            maxChildSize: 0.92,
            builder: (_, scrollCtrl) => ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(20),
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: const Color(0xFF7C3AED),
                      child: Text(
                        (profile['username']?.toString() ?? 'V')[0].toUpperCase(),
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile['username']?.toString() ?? 'Viewer',
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            '${profile['badge'] ?? 'Member'} · ${profile['followers_count'] ?? 0} followers · ${profile['following_count'] ?? 0} following',
                            style: const TextStyle(color: Colors.white60, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    if (profile['is_self'] != true)
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isFollowing ? Colors.white12 : const Color(0xFF7C3AED),
                        ),
                        onPressed: () async {
                          if (!_requireAuth()) return;
                          final next = await _api.toggleFollow(userId, currentlyFollowing: isFollowing);
                          setSheet(() => isFollowing = next);
                          _loadAll();
                        },
                        child: Text(isFollowing ? 'Following' : 'Follow'),
                      ),
                  ],
                ),
                if ((profile['bio']?.toString() ?? '').isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(profile['bio'].toString(), style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ],
                const SizedBox(height: 18),
                Text(
                  'Public Collections (${cols.length})',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 8),
                if (cols.isEmpty)
                  const Text('No public collections yet.', style: TextStyle(color: Colors.white54, fontSize: 12))
                else
                  ...cols.map((c) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.collections_bookmark, color: Color(0xFF8B5CF6)),
                        title: Text(c['title']?.toString() ?? '', style: const TextStyle(color: Colors.white)),
                        subtitle: Text(
                          '${c['items_count'] ?? 0} titles · ${c['likes_count'] ?? 0} likes',
                          style: const TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                      )),
                const SizedBox(height: 14),
                Text(
                  'Recent Reviews (${revs.length})',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 8),
                if (revs.isEmpty)
                  const Text('No reviews yet.', style: TextStyle(color: Colors.white54, fontSize: 12))
                else
                  ...revs.map((r) => Card(
                        color: Colors.white.withValues(alpha: 0.05),
                        child: ListTile(
                          title: Text(r['movie_title']?.toString() ?? '', style: const TextStyle(color: Colors.white, fontSize: 14)),
                          subtitle: Text(r['content']?.toString() ?? '', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          trailing: r['rating'] != null
                              ? Text('★ ${r['rating']}', style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold))
                              : null,
                        ),
                      )),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      _showSnack(_errMsg(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0A10),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0A10),
        title: const Text('Entertainment Community', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadAll),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: const Color(0xFF8B5CF6),
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white54,
          tabs: const [
            Tab(icon: Icon(Icons.collections_bookmark_outlined, size: 18), text: 'Collections'),
            Tab(icon: Icon(Icons.forum_outlined, size: 18), text: 'Discussions'),
            Tab(icon: Icon(Icons.recommend_outlined, size: 18), text: 'Picks'),
            Tab(icon: Icon(Icons.people_outline, size: 18), text: 'Members'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF7C3AED),
        icon: const Icon(Icons.add),
        label: const Text('Create'),
        onPressed: () {
          switch (_tabController.index) {
            case 0:
              _openCreateCollectionSheet();
              break;
            case 1:
              _openCreateDiscussionSheet();
              break;
            default:
              _openCreateRecommendationSheet();
              break;
          }
        },
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildCollectionsTab(),
                _buildDiscussionsTab(),
                _buildRecommendationsTab(),
                _buildMembersTab(),
              ],
            ),
    );
  }

  Widget _buildCollectionsTab() {
    const categories = [
      ('all', 'All'),
      ('african_cinema', 'African Cinema'),
      ('thriller', 'Thrillers'),
      ('history', 'Historical'),
      ('sports', 'Football Docs'),
    ];
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: categories.map((cat) {
                final selected = _selectedCategory == cat.$1;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(cat.$2),
                    selected: selected,
                    onSelected: (_) {
                      setState(() => _selectedCategory = cat.$1);
                      _loadAll();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),
          ..._collections.map((c) {
            final colId = c['id'].toString();
            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF151320),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: c['is_featured'] == true
                      ? const Color(0xFF8B5CF6).withValues(alpha: 0.6)
                      : Colors.white12,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (c['is_featured'] == true)
                        Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF7C3AED).withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'FEATURED',
                            style: TextStyle(color: Color(0xFFC4B5FD), fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      Expanded(
                        child: Text(
                          c['title']?.toString() ?? '',
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.flag_outlined, size: 18, color: Colors.white38),
                        onPressed: () => _openReportDialog(
                          targetType: 'collection',
                          targetId: colId,
                          targetUserId: c['user_id']?.toString(),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Curated by ${c['curator_name'] ?? 'Community'} · ${c['items_count'] ?? 0} titles',
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  if ((c['description']?.toString() ?? '').isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(c['description'].toString(), style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      TextButton.icon(
                        icon: const Icon(Icons.favorite_border, size: 16, color: Colors.pinkAccent),
                        label: Text('${c['likes_count'] ?? 0}', style: const TextStyle(color: Colors.white70)),
                        onPressed: () async {
                          if (!_requireAuth()) return;
                          try {
                            await _api.toggleReaction(targetType: 'collection', targetId: colId, reactionType: 'like');
                            await _loadAll();
                          } catch (e) {
                            _showSnack(_errMsg(e), isError: true);
                          }
                        },
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.local_fire_department_outlined, size: 16, color: Colors.orangeAccent),
                        label: const Text('Fire', style: TextStyle(color: Colors.white70, fontSize: 12)),
                        onPressed: () async {
                          if (!_requireAuth()) return;
                          try {
                            await _api.toggleReaction(targetType: 'collection', targetId: colId, reactionType: 'fire');
                            _showSnack('Reaction saved!');
                          } catch (e) {
                            _showSnack(_errMsg(e), isError: true);
                          }
                        },
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.share_outlined, size: 18, color: Colors.white70),
                        onPressed: () => Share.share(
                          'Check out "${c['title']}" on ViesMFlix Community! ${c['description'] ?? ''}',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDiscussionsTab() {
    if (_discussions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.forum_outlined, size: 48, color: Colors.white24),
              const SizedBox(height: 12),
              const Text('No discussions yet', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              const Text(
                'Start a movie or TV series discussion thread to share theories and reviews!',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 13),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _openCreateDiscussionSheet,
                icon: const Icon(Icons.add),
                label: const Text('Start First Discussion'),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _discussions.length,
        itemBuilder: (_, idx) {
          final d = _discussions[idx];
          final did = d['id'].toString();
          final hasSpoiler = d['contains_spoilers'] == true && !_revealedSpoilers.contains(did);
          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF151320),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if ((d['content_title']?.toString() ?? '').isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          d['content_title'].toString(),
                          style: const TextStyle(color: Color(0xFF34D399), fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.flag_outlined, size: 17, color: Colors.white38),
                      onPressed: () => _openReportDialog(
                        targetType: 'discussion',
                        targetId: did,
                        targetUserId: d['user_id']?.toString(),
                      ),
                    ),
                  ],
                ),
                Text(
                  d['title']?.toString() ?? '',
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  'By ${d['author_name'] ?? 'Viewer'} · ${d['replies_count'] ?? 0} replies',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
                const SizedBox(height: 10),
                if (hasSpoiler)
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _revealedSpoilers.add(did)),
                    icon: const Icon(Icons.visibility_off, size: 16, color: Colors.amberAccent),
                    label: const Text('Spoiler Warning — Tap to Reveal', style: TextStyle(color: Colors.amberAccent)),
                  )
                else
                  Text(d['body']?.toString() ?? '', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.thumb_up_alt_outlined, size: 16, color: Color(0xFF8B5CF6)),
                      label: Text('${d['likes_count'] ?? 0}', style: const TextStyle(color: Colors.white70)),
                      onPressed: () async {
                        if (!_requireAuth()) return;
                        await _api.toggleReaction(targetType: 'discussion', targetId: did, reactionType: 'like');
                        await _loadAll();
                      },
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () async {
                        if (!_requireAuth()) return;
                        final replyCtrl = TextEditingController();
                        final sent = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: const Color(0xFF161422),
                            title: const Text('Reply to Discussion', style: TextStyle(color: Colors.white)),
                            content: TextField(
                              controller: replyCtrl,
                              maxLines: 3,
                              style: const TextStyle(color: Colors.white),
                              decoration: const InputDecoration(hintText: 'Write a respectful reply...', border: OutlineInputBorder()),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                              ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reply')),
                            ],
                          ),
                        );
                        if (sent == true && replyCtrl.text.trim().length >= 2) {
                          try {
                            await _api.replyToDiscussion(discussionId: did, body: replyCtrl.text.trim());
                            _showSnack('Reply posted!');
                            await _loadAll();
                          } catch (e) {
                            _showSnack(_errMsg(e), isError: true);
                          }
                        }
                        replyCtrl.dispose();
                      },
                      child: const Text('Reply'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildRecommendationsTab() {
    if (_recommendations.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.recommend_outlined, size: 48, color: Colors.white24),
              const SizedBox(height: 12),
              const Text('No community picks yet', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              const Text(
                'Recommend a great film or series to fellow ViesMFlix viewers.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 13),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _openCreateRecommendationSheet,
                icon: const Icon(Icons.add),
                label: const Text('Share Recommendation'),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _recommendations.length,
        itemBuilder: (_, idx) {
          final r = _recommendations[idx];
          final rid = r['id'].toString();
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF151320),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ((r['source_title']?.toString() ?? '').isNotEmpty)
                  Text(
                    'If you loved ${r['source_title']} -> watch:',
                    style: const TextStyle(color: Color(0xFFC4B5FD), fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                const SizedBox(height: 4),
                Text(
                  r['recommended_title']?.toString() ?? '',
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(r['reason']?.toString() ?? '', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text('Recommended by ${r['author_name'] ?? 'Viewer'}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                    const Spacer(),
                    TextButton.icon(
                      icon: const Icon(Icons.arrow_upward, size: 16, color: Color(0xFF10B981)),
                      label: Text('${r['upvotes_count'] ?? 0}', style: const TextStyle(color: Color(0xFF34D399))),
                      onPressed: () async {
                        if (!_requireAuth()) return;
                        await _api.toggleReaction(targetType: 'recommendation', targetId: rid, reactionType: 'upvote');
                        await _loadAll();
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.flag_outlined, size: 17, color: Colors.white38),
                      onPressed: () => _openReportDialog(
                        targetType: 'recommendation',
                        targetId: rid,
                        targetUserId: r['user_id']?.toString(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildMembersTab() {
    if (_members.isEmpty) {
      return const Center(
        child: Text('No public profiles discovered yet.', style: TextStyle(color: Colors.white54)),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _members.length,
        itemBuilder: (_, idx) {
          final m = _members[idx];
          final uid = m['user_id'].toString();
          final isFollowing = m['is_following'] == true;
          final isSelf = m['is_self'] == true;
          return Card(
            color: const Color(0xFF151320),
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              onTap: () => _openPublicProfileSheet(uid),
              leading: CircleAvatar(
                backgroundColor: const Color(0xFF7C3AED),
                child: Text(
                  (m['username']?.toString() ?? 'V')[0].toUpperCase(),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
              title: Text(m['username']?.toString() ?? 'Viewer', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              subtitle: Text(
                '${m['followers_count'] ?? 0} followers · ${m['collections_count'] ?? 0} lists · ${m['reviews_count'] ?? 0} reviews',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              trailing: isSelf
                  ? const Chip(label: Text('You', style: TextStyle(fontSize: 11)))
                  : ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isFollowing ? Colors.white12 : const Color(0xFF7C3AED),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      onPressed: () async {
                        if (!_requireAuth()) return;
                        try {
                          await _api.toggleFollow(uid, currentlyFollowing: isFollowing);
                          await _loadAll();
                        } catch (e) {
                          _showSnack(_errMsg(e), isError: true);
                        }
                      },
                      child: Text(isFollowing ? 'Following' : 'Follow', style: const TextStyle(fontSize: 12)),
                    ),
            ),
          );
        },
      ),
    );
  }
}

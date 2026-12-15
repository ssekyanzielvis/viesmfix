import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import 'dart:ui';
import '../../../../core/navigation/content_navigator.dart';
import '../../../../core/utils/image_utils.dart';
import '../../../../data/mappers/movie_mapper.dart';
import '../../../../domain/entities/movie_entity.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../../../services/api/tmdb_service.dart';
import '../../../../services/engagement_tracker.dart';
import '../../../providers/movie_providers.dart';
import '../../../widgets/movie_card.dart';
import '../../../../core/themes/colors.dart';
import '../../../../core/constants/environment.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/widgets/auth_prompt_sheet.dart';
import '../../gamification/screens/gamification_dashboard.dart';
import '../../movie_dna/widgets/contextual_vies_ai_sheet.dart';
import '../../series/screens/series_detail_screen.dart';
import 'movie_player_screen.dart';

class MovieDetailScreen extends ConsumerStatefulWidget {
  final int movieId;
  const MovieDetailScreen({super.key, required this.movieId});

  @override
  ConsumerState<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends ConsumerState<MovieDetailScreen> {
  final BackendApiService _api = BackendApiService.instance;

  bool _isFavorite = false;
  bool _isWatchLater = false;
  int _userRating = 0;
  bool _isPlayable = true;
  bool _isNotified = false;

  final TextEditingController _commentController = TextEditingController();
  List<Map<String, dynamic>> _comments = [];
  List<Map<String, dynamic>> _reviews = [];
  List<Map<String, dynamic>> _subtitles = [];
  List<MovieEntity> _relatedMovies = [];
  Map<String, dynamic>? _personalizedSummary;
  bool _summaryRequested = false;
  int? _replyToCommentId;
  String? _replyToUsername;
  bool _isPostingComment = false;
  String? _currentMovieTitle;
  bool _redirectedToSeries = false;

  @override
  void initState() {
    super.initState();
    EngagementTracker.instance.track('content_detail_opened', movieId: widget.movieId);
    _loadEngagement();
  }

  Future<void> _loadEngagement() async {
    final results = await Future.wait<dynamic>([
      _api.getEngagementState(widget.movieId).catchError((_) => null),
      _api.fetchComments(widget.movieId).catchError((_) => <Map<String, dynamic>>[]),
      _api.getUnifiedMovieDetail(widget.movieId).catchError((_) => null),
      _api.fetchReviews(widget.movieId).catchError((_) => <Map<String, dynamic>>[]),
      _api.fetchMovieSubtitles(widget.movieId).catchError((_) => <Map<String, dynamic>>[]),
      TMDBService()
          .getMovieRecommendations(widget.movieId)
          .then((r) => MovieMapper.fromTMDBModelList(r.results.take(12).toList()))
          .catchError((_) => <MovieEntity>[]),
    ]);
    final state = results[0] as Map<String, dynamic>?;
    final comments = results[1] as List<Map<String, dynamic>>;
    final avail = results[2] as Map<String, dynamic>?;
    final reviews = results[3] as List<Map<String, dynamic>>;
    final subtitles = results[4] as List<Map<String, dynamic>>;
    final related = results[5] as List<MovieEntity>;
    if (!mounted) return;
    setState(() {
      if (state != null) {
        _isFavorite = state['favorite'] == true;
        _isWatchLater = state['watch_later'] == true;
        _userRating = (state['rating'] as num?)?.toInt() ?? 0;
      }
      if (avail != null) {
        _isPlayable = avail['is_playable'] == true;
        _isNotified = avail['is_notified'] == true;
      }
      _reviews = reviews;
      _subtitles = subtitles;
      _relatedMovies = related;
      _comments = comments
          .map((c) {
            final rawUser = (c['username'] ?? c['user'] ?? '').toString().trim();
            return {
              'id': c['id'],
              'user_id': c['user_id']?.toString(),
              'parent_id': c['parent_id'],
              'user': rawUser.isNotEmpty ? rawUser : 'Viewer',
              'content': c['content'] ?? '',
              'created_at': c['created_at']?.toString() ?? '',
              'likes': (c['likes'] as num?)?.toInt() ?? 0,
              'loves': (c['loves'] as num?)?.toInt() ?? 0,
              'laughs': (c['laughs'] as num?)?.toInt() ?? 0,
              'dislikes': (c['dislikes'] as num?)?.toInt() ?? 0,
              'user_reaction': c['user_reaction']?.toString(),
            };
          })
          .toList();
    });
  }
  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _toggleFavorite() async {
    if (!ref.read(authStateProvider).isAuthenticated) {
      AuthPromptSheet.show(context);
      return;
    }
    final next = !_isFavorite;
    setState(() => _isFavorite = next);
    final ok = await _api.setFavorite(widget.movieId, next);
    if (!mounted) return;
    if (!ok) {
      setState(() => _isFavorite = !next);
    } else {
      EngagementTracker.instance.track(
        next ? 'favorite_added' : 'favorite_removed',
        movieId: widget.movieId,
      );
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          !ok
              ? 'Could not update Favorites. Please try again.'
              : (next ? 'Added to Favorites' : 'Removed from Favorites'),
        ),
      ),
    );
  }

  Future<void> _toggleWatchLater() async {
    final next = !_isWatchLater;
    setState(() => _isWatchLater = next);
    final ok = await _api.setWatchLater(widget.movieId, next);
    if (!mounted) return;
    if (!ok) {
      setState(() => _isWatchLater = !next);
    } else {
      EngagementTracker.instance.track(
        next ? 'watchlist_added' : 'watchlist_removed',
        movieId: widget.movieId,
      );
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          !ok
              ? 'Could not update Watch Later. Please try again.'
              : (next ? 'Added to Watch Later' : 'Removed from Watch Later'),
        ),
      ),
    );
  }

  void _shareMovie(String title) {
    Share.share(
      'Check out this amazing movie: $title!\n\nWatch it now on ViesMFix.',
    );
  }

  void _showRatingDialog() {
    showDialog(
      context: context,
      builder: (context) {
        int tempRating = _userRating;
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              backgroundColor: darkSurface,
              title: const Text(
                'Rate this Movie',
                style: TextStyle(color: Colors.white),
              ),
              content: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (index) {
                  return IconButton(
                    icon: Icon(
                      index < tempRating ? Icons.star : Icons.star_border,
                      color: accentGold,
                      size: 36,
                    ),
                    onPressed: () =>
                        setStateDialog(() => tempRating = index + 1),
                  );
                }),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryPurple,
                  ),
                  onPressed: () {
                    setState(() => _userRating = tempRating);
                    _api.rateMovie(widget.movieId, tempRating);
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Rating saved!')),
                    );
                  },
                  child: const Text(
                    'Submit',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showReportDialog() {
    String reason = 'spam';
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              backgroundColor: darkSurface,
              title: const Text(
                'Report Content',
                style: TextStyle(color: Colors.white),
              ),
              content: DropdownButtonFormField<String>(
                initialValue: reason,
                dropdownColor: darkSurfaceVariant,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  filled: true,
                  fillColor: darkSurfaceVariant,
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'spam',
                    child: Text('Spam or misleading'),
                  ),
                  DropdownMenuItem(
                    value: 'inappropriate',
                    child: Text('Inappropriate content'),
                  ),
                  DropdownMenuItem(
                    value: 'copyright',
                    child: Text('Copyright violation'),
                  ),
                  DropdownMenuItem(
                    value: 'playback',
                    child: Text('Playback issues'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setStateDialog(() => reason = v);
                },
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: errorRed),
                  onPressed: () {
                    _api.reportContent(widget.movieId, reason);
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Report submitted. Our team will review this.',
                        ),
                      ),
                    );
                  },
                  child: const Text(
                    'Report',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _postComment() async {
    if (!ref.read(authStateProvider).isAuthenticated) {
      AuthPromptSheet.show(context);
      return;
    }
    if (_isPostingComment) return;
    final content = _commentController.text.trim();
    if (content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a comment before sending.'),
        ),
      );
      return;
    }

    setState(() => _isPostingComment = true);
    final ok = await _api.submitComment(
      widget.movieId,
      content,
      movieTitle: _currentMovieTitle,
      parentId: _replyToCommentId,
    );
    if (!mounted) return;
    setState(() => _isPostingComment = false);
    FocusScope.of(context).unfocus();
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not post your comment. Please try again.'),
        ),
      );
      return;
    }
    _commentController.clear();
    final replyParent = _replyToCommentId;
    setState(() {
      _replyToCommentId = null;
      _replyToUsername = null;
    });
    final currentUser = Supabase.instance.client.auth.currentUser;
    final metaUser = currentUser?.userMetadata?['username']?.toString().trim();
    final emailPrefix = currentUser?.email?.split('@').first.trim();
    final displayUser = (metaUser != null && metaUser.isNotEmpty)
        ? metaUser
        : ((emailPrefix != null && emailPrefix.isNotEmpty) ? emailPrefix : 'You');
    setState(() {
      _comments = [
        {
          'id': DateTime.now().millisecondsSinceEpoch,
          'user_id': currentUser?.id,
          'parent_id': replyParent,
          'user': displayUser,
          'content': content,
          'created_at': DateTime.now().toIso8601String(),
          'likes': 0,
          'loves': 0,
          'laughs': 0,
          'dislikes': 0,
          'user_reaction': null,
        },
        ..._comments,
      ];
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(replyParent != null ? 'Reply posted!' : 'Comment posted!'),
        backgroundColor: Colors.green,
      ),
    );
    EngagementTracker.instance.track('comment_submitted', movieId: widget.movieId);
    await _loadEngagement();
  }

  Future<void> _reactToComment(int index, String reactionType) async {
    if (!ref.read(authStateProvider).isAuthenticated) {
      AuthPromptSheet.show(context);
      return;
    }
    final comment = _comments[index];
    final prevReaction = comment['user_reaction']?.toString();
    final isUndo = prevReaction == reactionType;

    // Optimistic toggle/switch
    setState(() {
      if (prevReaction != null) {
        final prevKey = '${prevReaction}s';
        comment[prevKey] = ((comment[prevKey] as int? ?? 1) - 1).clamp(0, 999999);
      }
      if (isUndo) {
        comment['user_reaction'] = null;
      } else {
        final nextKey = '${reactionType}s';
        comment[nextKey] = (comment[nextKey] as int? ?? 0) + 1;
        comment['user_reaction'] = reactionType;
      }
    });

    final serverCounts = await _api.reactToComment(comment['id'], reactionType);
    if (!mounted || serverCounts == null) return;
    setState(() {
      comment['likes'] = (serverCounts['likes'] as num?)?.toInt() ?? comment['likes'];
      comment['loves'] = (serverCounts['loves'] as num?)?.toInt() ?? comment['loves'];
      comment['laughs'] = (serverCounts['laughs'] as num?)?.toInt() ?? comment['laughs'];
      comment['dislikes'] = (serverCounts['dislikes'] as num?)?.toInt() ?? comment['dislikes'];
      comment['user_reaction'] = serverCounts['user_reaction']?.toString();
    });
  }

  Future<void> _editCommentDialog(int index) async {
    final comment = _comments[index];
    final ctrl = TextEditingController(text: comment['content']?.toString() ?? '');
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: darkSurface,
        title: const Text('Edit Comment', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Update your comment...',
            hintStyle: TextStyle(color: Colors.white38),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: primaryPurple),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (updated == null || updated.isEmpty) return;
    final ok = await _api.editComment(comment['id'], updated);
    if (!mounted) return;
    if (ok) {
      setState(() => _comments[index]['content'] = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Comment updated'), backgroundColor: Colors.green),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update comment.')),
      );
    }
  }

  Future<void> _deleteOwnComment(int index) async {
    final comment = _comments[index];
    final ok = await _api.deleteComment(comment['id']);
    if (!mounted) return;
    if (ok) {
      setState(() => _comments.removeAt(index));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Comment deleted')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not delete comment.')),
      );
    }
  }

  void _showWriteReviewModal() {
    if (!ref.read(authStateProvider).isAuthenticated) {
      AuthPromptSheet.show(context);
      return;
    }
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    double rating = _userRating > 0 ? _userRating.toDouble() : 4.0;
    bool containsSpoilers = false;
    bool submitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Write a Review${_currentMovieTitle != null ? ' • $_currentMovieTitle' : ''}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text('Your Rating:', style: TextStyle(color: Colors.white70)),
                    const SizedBox(width: 8),
                    for (int s = 1; s <= 5; s++)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setModalState(() => rating = s.toDouble()),
                        icon: Icon(
                          s <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
                          color: Colors.amber,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: titleCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Headline (optional)',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: darkSurfaceVariant,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyCtrl,
                  maxLines: 4,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Share what you loved, performances, pacing, or themes...',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: darkSurfaceVariant,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: containsSpoilers,
                  activeThumbColor: primaryPurple,
                  onChanged: (v) => setModalState(() => containsSpoilers = v),
                  title: const Text(
                    'Contains Spoilers',
                    style: TextStyle(color: Colors.white70, fontSize: 13.5),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryPurple,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: submitting
                        ? null
                        : () async {
                            if (bodyCtrl.text.trim().length < 5) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text('Please write at least a short sentence.'),
                                ),
                              );
                              return;
                            }
                            setModalState(() => submitting = true);
                            final res = await _api.submitReview(
                              movieId: widget.movieId,
                              content: bodyCtrl.text.trim(),
                              rating: rating,
                              title: titleCtrl.text.trim(),
                              containsSpoilers: containsSpoilers,
                              movieTitle: _currentMovieTitle,
                            );
                            if (!ctx.mounted) return;
                            setModalState(() => submitting = false);
                            if (res?['success'] == true) {
                              Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Review published!'),
                                    backgroundColor: Colors.green,
                                  ),
                                );
                                await _loadEngagement();
                              }
                            } else {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    res?['error']?.toString() ??
                                        'Could not publish review.',
                                  ),
                                ),
                              );
                            }
                          },
                    child: submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Publish Review',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      titleCtrl.dispose();
      bodyCtrl.dispose();
    });
  }

  void _showDownloadOptions() {
    final isAuthenticated = ref.read(authStateProvider).isAuthenticated;
    if (!isAuthenticated) {
      AuthPromptSheet.show(context);
      return;
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(24.0),
                child: Text(
                  'Select Download Quality',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              _buildDownloadTile(
                Icons.sd,
                '480p (Standard)',
                '~800 MB',
                '480p',
              ),
              _buildDownloadTile(Icons.hd, '720p (High)', '~1.5 GB', '720p'),
              _buildDownloadTile(
                Icons.four_k,
                '1080p (FHD)',
                '~3.2 GB',
                '1080p',
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDownloadTile(
    IconData icon,
    String title,
    String subtitle,
    String quality,
  ) {
    return ListTile(
      leading: Icon(icon, color: primaryPurpleLight),
      title: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(subtitle, style: const TextStyle(color: Colors.white54)),
      trailing: const Icon(Icons.download, color: Colors.white38),
      onTap: () {
        _api.startDownload(widget.movieId, quality);
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Downloading $quality...')));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final movieDetail = ref.watch(movieDetailsProvider(widget.movieId));

    return Scaffold(
      body: movieDetail.when(
        data: (movie) {
          if (movie.isSeries) {
            // Episodic content must never use the standalone movie layout.
            if (!_redirectedToSeries) {
              _redirectedToSeries = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                    builder: (_) => SeriesDetailScreen(
                      tmdbId: movie.id,
                      initialTitle: movie.title,
                    ),
                  ),
                );
              });
            }
            return const Center(child: CircularProgressIndicator());
          }
          _currentMovieTitle = movie.title;
          final backdropUrl = ImageUtils.getBackdropUrl(
            movie.backdropPath,
            highQuality: true,
          );
          final posterUrl = ImageUtils.getPosterUrl(movie.posterPath);

          return CustomScrollView(
            slivers: [
              SliverAppBar(
                expandedHeight: 450,
                pinned: true,
                backgroundColor: darkBackground,
                elevation: 0,
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (backdropUrl.isNotEmpty)
                        CachedNetworkImage(
                          imageUrl: backdropUrl,
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                        )
                      else
                        Container(color: darkSurfaceVariant),

                      // Dark gradient overlay
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              darkBackground.withValues(alpha: 0.5),
                              darkBackground,
                            ],
                            stops: const [0.3, 0.7, 1.0],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Responsive poster and metadata header
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final compact = constraints.maxWidth < 600;
                          return Flex(
                            direction: compact
                                ? Axis.vertical
                                : Axis.horizontal,
                            crossAxisAlignment: compact
                                ? CrossAxisAlignment.stretch
                                : CrossAxisAlignment.start,
                            children: [
                              if (posterUrl.isNotEmpty)
                                Align(
                                  alignment: compact
                                      ? Alignment.center
                                      : Alignment.topLeft,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.5,
                                          ),
                                          blurRadius: 16,
                                          offset: const Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(16),
                                      child: CachedNetworkImage(
                                        imageUrl: posterUrl,
                                        width: 140,
                                        height: 210,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                ),
                              SizedBox(
                                width: compact ? 0 : 24,
                                height: compact ? 24 : 0,
                              ),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: compact
                                      ? double.infinity
                                      : constraints.maxWidth - 184,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      movie.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: -0.5,
                                          ),
                                    ),
                                    const SizedBox(height: 12),

                                    // Ratings & Badges
                                    Wrap(
                                      spacing: 10,
                                      runSpacing: 8,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        if (movie.voteAverage != null) ...[
                                          const Icon(
                                            Icons.star,
                                            color: accentGold,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            (movie.voteAverage ?? 0)
                                                .toStringAsFixed(1),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 16,
                                            ),
                                          ),
                                        ],
                                        _buildBadge(movie.isSeries ? 'TV SERIES' : 'MOVIE'),
                                        _buildBadge(
                                          movie.computedAgeRating == '18+'
                                              ? '18+ ADULTS ONLY'
                                              : movie.computedAgeRating == 'PG' || movie.computedAgeRating == 'PG-13'
                                                  ? '${movie.computedAgeRating} • Parental Guidance'
                                                  : movie.computedAgeRating,
                                        ),
                                        _buildBadge('Origin: ${movie.countryBadge}'),
                                        if ((movie.runtime ?? 0) > 0)
                                          _buildBadge('${movie.runtime! ~/ 60 > 0 ? '${movie.runtime! ~/ 60}h ' : ''}${movie.runtime! % 60}m'),
                                        if ((movie.releaseDate ?? '').length >= 4)
                                          _buildBadge(movie.releaseDate!.substring(0, 4)),
                                      ],
                                    ),
                                    const SizedBox(height: 16),

                                    // Genres
                                    if (movie.genres.isNotEmpty)
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: movie.genres
                                            .map(
                                              (genre) => Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 4,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: primaryPurple
                                                      .withValues(alpha: 0.15),
                                                  border: Border.all(
                                                    color: primaryPurple
                                                        .withValues(alpha: 0.3),
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                ),
                                                child: Text(
                                                  genre.name,
                                                  style: const TextStyle(
                                                    color: primaryPurpleLight,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 32),

                      // Actions: Watch Now or Not Available + Notify Me
                      Row(
                        children: [
                          if (_isPlayable)
                            Expanded(
                              child: InkWell(
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (context) => MoviePlayerScreen(
                                        movieId: movie.id,
                                        title: movie.title,
                                      ),
                                    ),
                                  );
                                },
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [primaryPurple, primaryPurpleLight],
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                    boxShadow: [
                                      BoxShadow(
                                        color: primaryPurple.withValues(
                                          alpha: 0.3,
                                        ),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 32,
                                      ),
                                      SizedBox(width: 8),
                                      Text(
                                        'Watch Now',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          else ...[
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: Colors.amber.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.schedule_rounded,
                                      color: Colors.amberAccent,
                                      size: 22,
                                    ),
                                    SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        'NOT AVAILABLE TO WATCH',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.amberAccent,
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _isNotified ? Colors.green.shade700 : primaryPurple,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              ),
                              icon: Icon(_isNotified ? Icons.notifications_active : Icons.notifications_none),
                              label: Text(_isNotified ? 'Notified' : 'Notify Me'),
                              onPressed: () async {
                                if (_isNotified) {
                                  await _api.unsubscribeNotifyMe(mediaType: 'movie', contentId: movie.id);
                                  if (mounted) setState(() => _isNotified = false);
                                } else {
                                  await _api.subscribeNotifyMe(
                                    mediaType: 'movie',
                                    contentId: movie.id,
                                    title: movie.title,
                                    tmdbId: movie.id,
                                  );
                                  if (mounted) setState(() => _isNotified = true);
                                }
                              },
                            ),
                          ],
                        ],
                      ),
                      // Embedded Official Trailer Button when YouTube trailer exists
                      Builder(
                        builder: (context) {
                          final ytTrailer = movie.videos
                              .where((v) => v.site.toLowerCase() == 'youtube')
                              .fold<Video?>(null, (best, v) {
                            if (best == null) return v;
                            if (v.type.toLowerCase() == 'trailer' &&
                                best.type.toLowerCase() != 'trailer') {
                              return v;
                            }
                            return best;
                          });
                          if (ytTrailer == null) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: BorderSide(
                                    color: primaryPurpleLight.withValues(alpha: 0.6),
                                  ),
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: () => _openTrailerModal(
                                  ytTrailer.key,
                                  '${movie.title} — ${ytTrailer.name}',
                                ),
                                icon: const Icon(
                                  Icons.ondemand_video_rounded,
                                  color: primaryPurpleLight,
                                ),
                                label: Text(
                                  'Watch Official Trailer (${ytTrailer.type})',
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 24),

                      // Glassmorphic Action Bar
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.05),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.1),
                              ),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.spaceEvenly,
                              runAlignment: WrapAlignment.center,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _buildActionBtn(
                                  Icons.favorite,
                                  _isFavorite ? errorRed : Colors.white,
                                  _isFavorite ? 'Favorited' : 'Favorite',
                                  _toggleFavorite,
                                ),
                                _buildActionBtn(
                                  Icons.watch_later,
                                  _isWatchLater
                                      ? primaryPurpleLight
                                      : Colors.white,
                                  _isWatchLater ? 'Saved' : 'Watch Later',
                                  _toggleWatchLater,
                                ),
                                _buildActionBtn(
                                  Icons.download,
                                  Colors.white,
                                  'Download',
                                  _showDownloadOptions,
                                ),
                                _buildActionBtn(
                                  Icons.star,
                                  _userRating > 0 ? accentGold : Colors.white,
                                  'Rate',
                                  _showRatingDialog,
                                ),
                                _buildActionBtn(
                                  Icons.emoji_events,
                                  accentGold,
                                  'Quiz & Rewards',
                                  () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (context) => const GamificationDashboard(),
                                      ),
                                    );
                                  },
                                ),
                                _buildActionBtn(
                                  Icons.auto_awesome,
                                  const Color(0xFF818CF8),
                                  'Vies AI Deep Dive',
                                  () {
                                    ContextualViesAiSheet.show(
                                      context,
                                      contextType: movie.isSeries ? 'series' : 'movie',
                                      contentId: movie.id.toString(),
                                      title: movie.title,
                                      subtitleOrOverview: movie.overview,
                                      initialTab: 'deep_dive',
                                    );
                                  },
                                ),
                                _buildActionBtn(
                                  Icons.share,
                                  Colors.white,
                                  'Share',
                                  () => _shareMovie(movie.title),
                                ),
                                _buildActionBtn(
                                  Icons.flag_outlined,
                                  Colors.white70,
                                  'Report',
                                  _showReportDialog,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),

                      // Personalized Vies AI Summary Card (tailored to user's taste profile)
                      Builder(
                        builder: (context) {
                          if (!_summaryRequested) {
                            _summaryRequested = true;
                            WidgetsBinding.instance.addPostFrameCallback((_) async {
                              final sum = await _api.getPersonalizedMovieSummary(
                                title: movie.title,
                                overview: movie.overview ?? '',
                                genres: movie.genres.map((g) => g.name).toList(),
                                releaseYear: (movie.releaseDate ?? '').length >= 4
                                    ? movie.releaseDate!.substring(0, 4)
                                    : null,
                                runtimeMinutes: movie.runtime,
                                originalLanguage: movie.originalLanguage,
                              );
                              if (mounted && sum != null) {
                                setState(() => _personalizedSummary = sum);
                              }
                            });
                          }
                          final summaryText =
                              _personalizedSummary?['personalized_summary']?.toString() ?? '';
                          if (summaryText.isEmpty) return const SizedBox.shrink();
                          return Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 24),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  primaryPurple.withValues(alpha: 0.18),
                                  const Color(0xFF141824),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: primaryPurpleLight.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.auto_awesome, color: primaryPurpleLight, size: 16),
                                    SizedBox(width: 6),
                                    Text(
                                      'Vies AI Personalized Summary',
                                      style: TextStyle(
                                        color: primaryPurpleLight,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  summaryText,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),

                      // Overview
                      if ((movie.overview ?? '').isNotEmpty) ...[
                        const Text(
                          'Overview',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          movie.overview ?? '',
                          style: const TextStyle(
                            fontSize: 15,
                            height: 1.6,
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 32),
                      ],

                      // Cast
                      if (movie.cast.isNotEmpty) ...[
                        const Text(
                          'Cast',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 140,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: movie.cast.take(10).length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(width: 16),
                            itemBuilder: (context, index) {
                              final castMember = movie.cast[index];
                              final profilePath = castMember.profilePath;
                              final profileUrl = (profilePath != null &&
                                      profilePath.isNotEmpty)
                                  ? (profilePath.startsWith('http')
                                        ? profilePath
                                        : 'https://image.tmdb.org/t/p/${Environment.imageSizes['profile'] ?? 'w185'}$profilePath')
                                  : '';
                              return SizedBox(
                                width: 90,
                                child: Column(
                                  children: [
                                    Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: 0.3,
                                            ),
                                            blurRadius: 8,
                                          ),
                                        ],
                                      ),
                                      child: CircleAvatar(
                                        radius: 42,
                                        backgroundImage: profileUrl.isNotEmpty
                                            ? CachedNetworkImageProvider(
                                                profileUrl,
                                              )
                                            : null,
                                        backgroundColor: darkSurfaceVariant,
                                        child: profileUrl.isEmpty
                                            ? const Icon(
                                                Icons.person,
                                                size: 40,
                                                color: Colors.white54,
                                              )
                                            : null,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      castMember.name,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 2,
                                      textAlign: TextAlign.center,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Director, Crew, Languages & Subtitles Metadata Panel
                      _buildCinematicMetadataPanel(movie),
                      const SizedBox(height: 28),

                      // Related Movies (TMDB Recommendations)
                      if (_relatedMovies.isNotEmpty) ...[
                        const Text(
                          'Related Movies',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 220,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _relatedMovies.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 12),
                            itemBuilder: (context, idx) {
                              final rel = _relatedMovies[idx];
                              return SizedBox(
                                width: 144,
                                child: MovieCard(
                                  movie: rel,
                                  onTap: () => ContentNavigator.openEntity(context, rel),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 28),
                      ],

                      // Similar Recommendations
                      if (movie.similar.isNotEmpty) ...[
                        const Text(
                          'Similar Recommendations',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 220,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: movie.similar.take(12).length,
                            separatorBuilder: (_, _) => const SizedBox(width: 12),
                            itemBuilder: (context, idx) {
                              final sim = movie.similar[idx];
                              return SizedBox(
                                width: 144,
                                child: MovieCard(
                                  movie: sim,
                                  onTap: () => ContentNavigator.openEntity(context, sim),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 28),
                      ],

                      // Community Reviews
                      Row(
                        children: [
                          const Text(
                            'Community Reviews',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Spacer(),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: primaryPurpleLight,
                              side: const BorderSide(color: primaryPurple),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: _showWriteReviewModal,
                            icon: const Icon(Icons.rate_review_outlined, size: 16),
                            label: const Text('Write Review'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_reviews.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: darkSurface,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Text(
                            'No reviews yet. Be the first to share your thoughts!',
                            style: TextStyle(color: Colors.white60, fontSize: 13),
                          ),
                        )
                      else
                        Column(
                          children: _reviews.take(5).map((rev) {
                            final rawText = rev['content']?.toString() ?? '';
                            final isSpoiler = rawText.startsWith('[SPOILER]');
                            final cleanText = isSpoiler
                                ? rawText.replaceFirst('[SPOILER]', '').trim()
                                : rawText;
                            final rRating = (rev['rating'] as num?)?.toDouble();
                            return Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: darkSurface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.white10),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        rev['username']?.toString() ?? 'Viewer',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      if (rRating != null && rRating > 0) ...[
                                        const SizedBox(width: 8),
                                        const Icon(Icons.star_rounded, color: Colors.amber, size: 15),
                                        const SizedBox(width: 2),
                                        Text(
                                          rRating.toStringAsFixed(1),
                                          style: const TextStyle(
                                            color: Colors.amber,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                      if (isSpoiler) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.orange.withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: const Text(
                                            'SPOILER',
                                            style: TextStyle(
                                              color: Colors.orangeAccent,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    cleanText,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 13,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      const SizedBox(height: 28),

                      // Comments
                      const Text(
                        'Comments',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (_replyToUsername != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              'Replying to $_replyToUsername',
                              style: const TextStyle(
                                color: primaryPurpleLight,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: () => setState(() {
                                _replyToCommentId = null;
                                _replyToUsername = null;
                              }),
                              child: const Icon(Icons.close, size: 16, color: Colors.white54),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const CircleAvatar(
                            backgroundColor: primaryPurple,
                            child: Icon(Icons.person, color: Colors.white),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: TextField(
                              controller: _commentController,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _postComment(),
                              style: const TextStyle(color: Colors.white),
                              decoration: InputDecoration(
                                hintText: 'Add a comment...',
                                hintStyle: const TextStyle(
                                  color: Colors.white54,
                                ),
                                filled: true,
                                fillColor: darkSurface,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(24),
                                  borderSide: BorderSide.none,
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 14,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          InkWell(
                            onTap: _isPostingComment ? null : _postComment,
                            borderRadius: BorderRadius.circular(24),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: primaryPurple,
                              ),
                              child: _isPostingComment
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.send,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 32),

                      ListView.separated(
                        physics: const NeverScrollableScrollPhysics(),
                        shrinkWrap: true,
                        itemCount: _comments.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 24),
                        itemBuilder: (context, index) {
                          final comment = _comments[index];
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                backgroundColor: darkSurfaceVariant,
                                child: Text(
                                  (comment['user']?.toString().trim().isNotEmpty ?? false)
                                      ? comment['user'].toString().trim()[0].toUpperCase()
                                      : 'V',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      comment['user'],
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      comment['content'],
                                      style: const TextStyle(
                                        color: Colors.white,
                                        height: 1.4,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        _buildReactionBtn(
                                          index,
                                          'like',
                                          '👍',
                                          comment['likes'],
                                          isActive: comment['user_reaction'] == 'like',
                                        ),
                                        const SizedBox(width: 8),
                                        _buildReactionBtn(
                                          index,
                                          'love',
                                          '❤️',
                                          comment['loves'],
                                          isActive: comment['user_reaction'] == 'love',
                                        ),
                                        const SizedBox(width: 8),
                                        TextButton(
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(horizontal: 8),
                                            minimumSize: const Size(0, 28),
                                          ),
                                          onPressed: () {
                                            final cid = comment['id'];
                                            setState(() {
                                              _replyToCommentId = cid is int ? cid : int.tryParse('$cid');
                                              _replyToUsername = comment['user']?.toString();
                                            });
                                          },
                                          child: const Text(
                                            'Reply',
                                            style: TextStyle(color: Colors.white60, fontSize: 12),
                                          ),
                                        ),
                                        if (comment['user_id'] != null &&
                                            comment['user_id'] ==
                                                Supabase.instance.client.auth.currentUser?.id) ...[
                                          IconButton(
                                            tooltip: 'Edit',
                                            visualDensity: VisualDensity.compact,
                                            icon: const Icon(Icons.edit_outlined, size: 16, color: Colors.white54),
                                            onPressed: () => _editCommentDialog(index),
                                          ),
                                          IconButton(
                                            tooltip: 'Delete',
                                            visualDensity: VisualDensity.compact,
                                            icon: const Icon(Icons.delete_outline, size: 16, color: Colors.redAccent),
                                            onPressed: () => _deleteOwnComment(index),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 48),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
        loading: () => const Center(
          child: CircularProgressIndicator(color: primaryPurple),
        ),
        error: (error, stack) => Center(
          child: Text(
            error.toString(),
            style: const TextStyle(color: errorRed),
          ),
        ),
      ),
    );
  }

  String _languageName(String? code) {
    const names = {
      'en': 'English',
      'ko': 'Korean',
      'lg': 'Luganda',
      'sw': 'Swahili',
      'fr': 'French',
      'hi': 'Hindi',
      'ja': 'Japanese',
      'es': 'Spanish',
      'ar': 'Arabic',
      'zh': 'Chinese',
      'de': 'German',
      'it': 'Italian',
      'pt': 'Portuguese',
      'ru': 'Russian',
      'tr': 'Turkish',
      'yo': 'Yoruba',
      'ig': 'Igbo',
      'ha': 'Hausa',
    };
    final c = (code ?? 'en').toLowerCase();
    return names[c] ?? c.toUpperCase();
  }

  Widget _buildCinematicMetadataPanel(MovieDetailEntity movie) {
    final directors = movie.crew
        .where((c) => (c.job ?? '').toLowerCase() == 'director')
        .map((c) => c.name)
        .toSet()
        .toList();
    final keyCrew = movie.crew
        .where((c) {
          final j = (c.job ?? '').toLowerCase();
          return j == 'screenplay' ||
              j == 'writer' ||
              j == 'producer' ||
              j == 'director of photography' ||
              j == 'original music composer';
        })
        .take(5)
        .toList();
    final subLabels = _subtitles
        .map((s) => (s['label'] ?? s['language_label'] ?? s['language'] ?? '').toString())
        .where((s) => s.isNotEmpty)
        .toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: darkSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Credits, Languages & Audio',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          if (directors.isNotEmpty) ...[
            _metaInfoRow(Icons.movie_creation_outlined, 'Director', directors.join(', ')),
            const SizedBox(height: 8),
          ],
          if (keyCrew.isNotEmpty) ...[
            _metaInfoRow(
              Icons.groups_2_outlined,
              'Key Crew',
              keyCrew.map((c) => '${c.name} (${c.job})').join(' • '),
            ),
            const SizedBox(height: 8),
          ],
          _metaInfoRow(
            Icons.translate_rounded,
            'Audio Language',
            _languageName(movie.originalLanguage),
          ),
          const SizedBox(height: 8),
          _metaInfoRow(
            Icons.subtitles_outlined,
            'Subtitles',
            subLabels.isNotEmpty
                ? subLabels.join(', ')
                : 'Available in player when subtitle tracks are provided',
          ),
          if ((movie.runtime ?? 0) > 0 || (movie.releaseDate ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            _metaInfoRow(
              Icons.schedule_rounded,
              'Release & Runtime',
              '${(movie.releaseDate ?? '').isNotEmpty ? movie.releaseDate : 'TBA'}${(movie.runtime ?? 0) > 0 ? ' • ${movie.runtime} min' : ''}',
            ),
          ],
        ],
      ),
    );
  }

  Widget _metaInfoRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: primaryPurpleLight, size: 17),
        const SizedBox(width: 8),
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.35),
          ),
        ),
      ],
    );
  }

  void _openTrailerModal(String youtubeKey, String title) {
    final ytCtrl = YoutubePlayerController.fromVideoId(
      videoId: youtubeKey,
      autoPlay: true,
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: true,
        enableCaption: true,
        strictRelatedVideos: true,
      ),
    );
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF10101A),
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
              child: Row(
                children: [
                  const Icon(Icons.ondemand_video_rounded, color: primaryPurpleLight, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: YoutubePlayer(controller: ytCtrl),
              ),
            ),
          ],
        ),
      ),
    ).whenComplete(() => ytCtrl.close());
  }

  Widget _buildBadge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white30),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: Colors.white70,
        ),
      ),
    );
  }

  Widget _buildActionBtn(
    IconData icon,
    Color color,
    String label,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReactionBtn(
    int index,
    String type,
    String emoji,
    int count, {
    bool isActive = false,
  }) {
    return InkWell(
      onTap: () => _reactToComment(index, type),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? primaryPurple.withValues(alpha: 0.28) : darkSurface,
          borderRadius: BorderRadius.circular(16),
          border: isActive ? Border.all(color: primaryPurpleLight) : null,
        ),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 14)),
            if (count > 0) ...[
              const SizedBox(width: 6),
              Text(
                count.toString(),
                style: TextStyle(
                  color: isActive ? Colors.white : Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:ui';
import '../../../../domain/entities/movie_entity.dart';
import '../../../../core/utils/image_utils.dart';
import '../../../../services/api/tmdb_service.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../../providers/movie_providers.dart';
import '../../../utils/responsive.dart';
import '../../../../core/themes/colors.dart';
import '../../../../core/constants/environment.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/widgets/auth_prompt_sheet.dart';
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
  
  final TextEditingController _commentController = TextEditingController();
  final List<Map<String, dynamic>> _mockComments = [
    {
      'id': 1, 'user': 'John Doe', 'content': 'This movie was absolutely mind-blowing!', 'likes': 12, 'loves': 5, 'laughs': 0, 'dislikes': 0,
    },
    {
      'id': 2, 'user': 'Jane Smith', 'content': 'The cinematography was great, but the pacing felt a bit slow in the second act.', 'likes': 8, 'loves': 1, 'laughs': 0, 'dislikes': 2,
    }
  ];

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  void _toggleFavorite() {
    setState(() => _isFavorite = !_isFavorite);
    _api.toggleFavorite(widget.movieId);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_isFavorite ? 'Added to Favorites' : 'Removed from Favorites')));
  }

  void _toggleWatchLater() {
    setState(() => _isWatchLater = !_isWatchLater);
    _api.toggleWatchLater(widget.movieId);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_isWatchLater ? 'Added to Watch Later' : 'Removed from Watch Later')));
  }

  void _shareMovie(String title) {
    Share.share('Check out this amazing movie: $title!\n\nWatch it now on ViesMFix.');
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
              title: const Text('Rate this Movie', style: TextStyle(color: Colors.white)),
              content: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (index) {
                  return IconButton(
                    icon: Icon(
                      index < tempRating ? Icons.star : Icons.star_border,
                      color: accentGold,
                      size: 36,
                    ),
                    onPressed: () => setStateDialog(() => tempRating = index + 1),
                  );
                }),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: primaryPurple),
                  onPressed: () {
                    setState(() => _userRating = tempRating);
                    _api.rateMovie(widget.movieId, tempRating);
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Rating saved!')));
                  },
                  child: const Text('Submit', style: TextStyle(color: Colors.white)),
                )
              ],
            );
          }
        );
      }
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
              title: const Text('Report Content', style: TextStyle(color: Colors.white)),
              content: DropdownButtonFormField<String>(
                value: reason,
                dropdownColor: darkSurfaceVariant,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(filled: true, fillColor: darkSurfaceVariant),
                items: const [
                  DropdownMenuItem(value: 'spam', child: Text('Spam or misleading')),
                  DropdownMenuItem(value: 'inappropriate', child: Text('Inappropriate content')),
                  DropdownMenuItem(value: 'copyright', child: Text('Copyright violation')),
                  DropdownMenuItem(value: 'playback', child: Text('Playback issues')),
                ],
                onChanged: (v) => setStateDialog(() => reason = v!),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: errorRed),
                  onPressed: () {
                    _api.reportContent(widget.movieId, reason);
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report submitted. Our team will review this.')));
                  },
                  child: const Text('Report', style: TextStyle(color: Colors.white)),
                )
              ],
            );
          }
        );
      }
    );
  }

  void _postComment() {
    if (_commentController.text.trim().isEmpty) return;
    
    final content = _commentController.text.trim();
    _api.postComment(widget.movieId, content);
    
    setState(() {
      _mockComments.insert(0, {
        'id': DateTime.now().millisecondsSinceEpoch,
        'user': 'You',
        'content': content,
        'likes': 0, 'loves': 0, 'laughs': 0, 'dislikes': 0,
      });
      _commentController.clear();
    });
    FocusScope.of(context).unfocus();
  }

  void _reactToComment(int index, String reactionType) {
    final comment = _mockComments[index];
    _api.reactToComment(comment['id'], reactionType);
    
    setState(() {
      String key = '${reactionType}s';
      comment[key] = (comment[key] as int) + 1;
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
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(24.0),
                child: Text('Select Download Quality', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              _buildDownloadTile(Icons.sd, '480p (Standard)', '~800 MB', '480p'),
              _buildDownloadTile(Icons.hd, '720p (High)', '~1.5 GB', '720p'),
              _buildDownloadTile(Icons.four_k, '1080p (FHD)', '~3.2 GB', '1080p'),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDownloadTile(IconData icon, String title, String subtitle, String quality) {
    return ListTile(
      leading: Icon(icon, color: primaryPurpleLight),
      title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: const TextStyle(color: Colors.white54)),
      trailing: const Icon(Icons.download, color: Colors.white38),
      onTap: () {
        _api.startDownload(widget.movieId, quality);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Downloading $quality...')));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final movieDetail = ref.watch(movieDetailsProvider(widget.movieId));

    return Scaffold(
      body: movieDetail.when(
        data: (movie) {
          final backdropUrl = ImageUtils.getBackdropUrl(movie.backdropPath, highQuality: true);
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
                        CachedNetworkImage(imageUrl: backdropUrl, fit: BoxFit.cover, alignment: Alignment.topCenter)
                      else
                        Container(color: darkSurfaceVariant),
                      
                      // Dark gradient overlay
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter, end: Alignment.bottomCenter,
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
                      // Header Row
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (posterUrl.isNotEmpty)
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 16, offset: const Offset(0, 8))],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: CachedNetworkImage(imageUrl: posterUrl, width: 140, height: 210, fit: BoxFit.cover),
                              ),
                            ),
                          const SizedBox(width: 24),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  movie.title, 
                                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                
                                // Ratings & Badges
                                Row(
                                  children: [
                                    if (movie.voteAverage != null) ...[
                                      const Icon(Icons.star, color: accentGold, size: 20),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${movie.voteAverage!.toStringAsFixed(1)}', 
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                      ),
                                    ],
                                    const SizedBox(width: 16),
                                    _buildBadge('4K Ultra HD'),
                                    const SizedBox(width: 8),
                                    _buildBadge('Dolby Atmos'),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                
                                // Genres
                                if (movie.genres.isNotEmpty)
                                  Wrap(
                                    spacing: 8, runSpacing: 8,
                                    children: movie.genres.map((genre) => Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: primaryPurple.withValues(alpha: 0.15),
                                        border: Border.all(color: primaryPurple.withValues(alpha: 0.3)),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(genre.name, style: const TextStyle(color: primaryPurpleLight, fontSize: 12, fontWeight: FontWeight.bold)),
                                    )).toList(),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 32),

                      // Actions: Watch Now
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                final isAuthenticated = ref.read(authStateProvider).isAuthenticated;
                                if (!isAuthenticated) {
                                  AuthPromptSheet.show(context);
                                  return;
                                }
                                Navigator.of(context).push(
                                  MaterialPageRoute(builder: (context) => MoviePlayerScreen(movieId: movie.id, title: movie.title)),
                                );
                              },
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(colors: [primaryPurple, primaryPurpleLight]),
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [BoxShadow(color: primaryPurple.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4))],
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.play_arrow_rounded, color: Colors.white, size: 32),
                                    SizedBox(width: 8),
                                    Text('Watch Now', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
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
                              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _buildActionBtn(Icons.favorite, _isFavorite ? errorRed : Colors.white, _isFavorite ? 'Favorited' : 'Favorite', _toggleFavorite),
                                _buildActionBtn(Icons.watch_later, _isWatchLater ? primaryPurpleLight : Colors.white, _isWatchLater ? 'Saved' : 'Watch Later', _toggleWatchLater),
                                _buildActionBtn(Icons.download, Colors.white, 'Download', _showDownloadOptions),
                                _buildActionBtn(Icons.star, _userRating > 0 ? accentGold : Colors.white, 'Rate', _showRatingDialog),
                                _buildActionBtn(Icons.share, Colors.white, 'Share', () => _shareMovie(movie.title)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),

                      // Overview
                      if (movie.overview != null && movie.overview!.isNotEmpty) ...[
                        const Text('Overview', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 12),
                        Text(
                          movie.overview!, 
                          style: const TextStyle(fontSize: 15, height: 1.6, color: Colors.white70),
                        ),
                        const SizedBox(height: 32),
                      ],

                      // Cast
                      if (movie.cast.isNotEmpty) ...[
                        const Text('Cast', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 140,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: movie.cast.take(10).length,
                            separatorBuilder: (context, index) => const SizedBox(width: 16),
                            itemBuilder: (context, index) {
                              final castMember = movie.cast[index];
                              final profileUrl = TMDBService().getImageUrl(castMember.profilePath, size: Environment.imageSizes['profile']!);
                              return SizedBox(
                                width: 90,
                                child: Column(
                                  children: [
                                    Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 8)],
                                      ),
                                      child: CircleAvatar(
                                        radius: 42,
                                        backgroundImage: profileUrl.isNotEmpty ? CachedNetworkImageProvider(profileUrl) : null,
                                        backgroundColor: darkSurfaceVariant,
                                        child: profileUrl.isEmpty ? const Icon(Icons.person, size: 40, color: Colors.white54) : null,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      castMember.name, 
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600), 
                                      maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 32),
                      ],
                      
                      // Comments
                      const Text('Comments', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const CircleAvatar(backgroundColor: primaryPurple, child: Icon(Icons.person, color: Colors.white)),
                          const SizedBox(width: 16),
                          Expanded(
                            child: TextField(
                              controller: _commentController,
                              style: const TextStyle(color: Colors.white),
                              decoration: InputDecoration(
                                hintText: 'Add a comment...',
                                hintStyle: const TextStyle(color: Colors.white54),
                                filled: true,
                                fillColor: darkSurface,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          InkWell(
                            onTap: _postComment,
                            borderRadius: BorderRadius.circular(24),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: const BoxDecoration(shape: BoxShape.circle, color: primaryPurple),
                              child: const Icon(Icons.send, color: Colors.white, size: 20),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 32),

                      ListView.separated(
                        physics: const NeverScrollableScrollPhysics(),
                        shrinkWrap: true,
                        itemCount: _mockComments.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 24),
                        itemBuilder: (context, index) {
                          final comment = _mockComments[index];
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(backgroundColor: darkSurfaceVariant, child: Text(comment['user'][0], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(comment['user'], style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 14)),
                                    const SizedBox(height: 6),
                                    Text(comment['content'], style: const TextStyle(color: Colors.white, height: 1.4)),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        _buildReactionBtn(index, 'like', '👍', comment['likes']),
                                        const SizedBox(width: 8),
                                        _buildReactionBtn(index, 'love', '❤️', comment['loves']),
                                      ],
                                    ),
                                  ],
                                ),
                              )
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
        loading: () => const Center(child: CircularProgressIndicator(color: primaryPurple)),
        error: (error, stack) => Center(child: Text(error.toString(), style: const TextStyle(color: errorRed))),
      ),
    );
  }

  Widget _buildBadge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white30),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(text, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white70)),
    );
  }

  Widget _buildActionBtn(IconData icon, Color color, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 6),
            Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _buildReactionBtn(int index, String type, String emoji, int count) {
    return InkWell(
      onTap: () => _reactToComment(index, type),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: darkSurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 14)),
            if (count > 0) ...[
              const SizedBox(width: 6),
              Text(count.toString(), style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
            ]
          ],
        ),
      ),
    );
  }
}

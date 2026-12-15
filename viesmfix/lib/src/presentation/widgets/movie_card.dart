import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../core/utils/image_utils.dart';
import '../../domain/entities/movie_entity.dart';
import '../../core/themes/colors.dart';

class MovieCard extends StatefulWidget {
  final MovieEntity movie;
  final VoidCallback? onTap;

  const MovieCard({
    super.key,
    required this.movie,
    this.onTap,
  });

  @override
  State<MovieCard> createState() => _MovieCardState();
}

class _MovieCardState extends State<MovieCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final imageUrl = ImageUtils.getPosterUrl(widget.movie.posterPath);

    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(0, _isHovered ? -8 : 0, 0),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cardBody = Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      if (_isHovered)
                        BoxShadow(
                          color: primaryPurple.withValues(alpha: 0.3),
                          blurRadius: 16,
                          offset: const Offset(0, 8),
                        )
                      else
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.5),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Poster Image (constrained decode resolution for smooth 60fps mobile scrolling)
                        if (imageUrl.isNotEmpty)
                          CachedNetworkImage(
                            imageUrl: imageUrl,
                            fit: BoxFit.cover,
                            memCacheWidth: 260,
                            fadeInDuration: const Duration(milliseconds: 120),
                            fadeOutDuration: Duration.zero,
                            placeholder: (context, url) => const ColoredBox(
                              color: darkSurfaceVariant,
                              child: Center(
                                child: Icon(
                                  Icons.movie_outlined,
                                  size: 28,
                                  color: Colors.white12,
                                ),
                              ),
                            ),
                            errorWidget: (context, url, error) => const ColoredBox(
                              color: darkSurfaceVariant,
                              child: Icon(
                                Icons.movie,
                                size: 40,
                                color: Colors.grey,
                              ),
                            ),
                          )
                        else
                          const ColoredBox(
                            color: darkSurfaceVariant,
                            child: Icon(
                              Icons.movie,
                              size: 40,
                              color: Colors.grey,
                            ),
                          ),

                      // Hover Overlay with Play Button
                      if (_isHovered)
                        Container(
                          color: Colors.black.withValues(alpha: 0.4),
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: primaryPurple.withValues(alpha: 0.9),
                              ),
                              child: const Icon(
                                Icons.play_arrow,
                                color: Colors.white,
                                size: 32,
                              ),
                            ),
                          ),
                        ),

                      // Gradient overlay for title
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.9),
                                Colors.black.withValues(alpha: 0.6),
                                Colors.transparent,
                              ],
                            ),
                          ),
                          padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.movie.title,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium
                                    ?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              // Metadata Row
                              Row(
                                children: [
                                  if ((widget.movie.releaseDate ?? '').length >= 4)
                                    Text(
                                      widget.movie.releaseDate!.substring(0, 4),
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  const Spacer(),
                                  if (widget.movie.voteAverage != null &&
                                      widget.movie.voteAverage! > 0) ...[
                                    const Icon(
                                      Icons.star,
                                      size: 10,
                                      color: accentGold,
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      widget.movie.voteAverage!
                                          .toStringAsFixed(1),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Top left format & country badges
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: widget.movie.isSeries
                                    ? const Color(0xFF0EA5E9)
                                        .withValues(alpha: 0.9)
                                    : Colors.black.withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: widget.movie.isSeries
                                      ? const Color(0xFF38BDF8)
                                      : Colors.white30,
                                ),
                              ),
                              child: Text(
                                widget.movie.isSeries ? 'SERIES' : 'MOVIE',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Text(
                                widget.movie.countryBadge,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Top right Age Rating / Parental Guidance badge
                      Positioned(
                        top: 8,
                        right: 8,
                        child: _buildAgeRatingBadge(
                          widget.movie.computedAgeRating,
                        ),
                      ),
                    ],
                  ),
                ),
              );

              if (!constraints.hasBoundedWidth) {
                final h = constraints.hasBoundedHeight
                    ? constraints.maxHeight
                    : 225.0;
                return SizedBox(
                  width: h * (2 / 3),
                  height: h,
                  child: cardBody,
                );
              }
              return AspectRatio(
                aspectRatio: 2 / 3,
                child: cardBody,
              );
            },
          ),
        ),
      ),
    ),
  );
}

  Widget _buildAgeRatingBadge(String rating) {
    Color bgColor;
    Color borderColor;
    if (rating == '18+') {
      bgColor = const Color(0xFFDC2626).withValues(alpha: 0.92);
      borderColor = const Color(0xFFF87171);
    } else if (rating == '16+') {
      bgColor = const Color(0xFFEA580C).withValues(alpha: 0.9);
      borderColor = const Color(0xFFFB923C);
    } else if (rating == 'PG-13' || rating == 'PG') {
      bgColor = const Color(0xFFD97706).withValues(alpha: 0.88);
      borderColor = const Color(0xFFFBBF24);
    } else {
      bgColor = const Color(0xFF16A34A).withValues(alpha: 0.88);
      borderColor = const Color(0xFF4ADE80);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: borderColor, width: 0.8),
      ),
      child: Text(
        rating,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

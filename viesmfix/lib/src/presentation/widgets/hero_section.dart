import 'package:flutter/material.dart';
import 'dart:math';
import '../../core/extensions/context_extensions.dart';
import '../../core/utils/image_utils.dart';
import '../../core/themes/colors.dart';

class HeroSection extends StatefulWidget {
  final dynamic movie; // MovieEntity
  final VoidCallback? onPlayPressed;
  final VoidCallback? onInfoPressed;

  const HeroSection({
    super.key,
    required this.movie,
    this.onPlayPressed,
    this.onInfoPressed,
  });

  @override
  State<HeroSection> createState() => _HeroSectionState();
}

class _HeroSectionState extends State<HeroSection>
    with SingleTickerProviderStateMixin {
  late AnimationController _gradientAnimController;
  final int _aiMatch = 85 + Random().nextInt(14); // Simulate 85-98% match

  @override
  void initState() {
    super.initState();
    _gradientAnimController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _gradientAnimController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 600,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildBackgroundImage(context),
          _buildAnimatedGradientOverlay(context),
          _buildContent(context),
        ],
      ),
    );
  }

  Widget _buildBackgroundImage(BuildContext context) {
    final imageUrl = ImageUtils.getBackdropUrl(
      widget.movie.backdropPath ?? widget.movie.posterPath,
      highQuality: true,
    );
    return Image.network(
      imageUrl.isNotEmpty ? imageUrl : '',
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
      errorBuilder: (context, error, stackTrace) {
        return Container(
          color: darkSurface,
          child: const Center(
            child: Icon(Icons.movie, size: 100, color: darkSurfaceVariant),
          ),
        );
      },
    );
  }

  Widget _buildAnimatedGradientOverlay(BuildContext context) {
    return AnimatedBuilder(
      animation: _gradientAnimController,
      builder: (context, child) {
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                darkBackground.withValues(alpha: 0.1),
                darkBackground.withValues(
                  alpha: 0.4 + (_gradientAnimController.value * 0.1),
                ),
                darkBackground.withValues(alpha: 0.8),
                darkBackground,
              ],
              stops: const [0.0, 0.4, 0.75, 1.0],
            ),
          ),
        );
      },
    );
  }

  Widget _buildContent(BuildContext context) {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildMetadataRow(),
            const SizedBox(height: 12),
            Text(
              widget.movie.title,
              style: context.textTheme.displaySmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                shadows: [
                  Shadow(
                    offset: const Offset(0, 4),
                    blurRadius: 16,
                    color: Colors.black.withValues(alpha: 0.8),
                  ),
                ],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
            if ((widget.movie.overview ?? '').toString().isNotEmpty)
              SizedBox(
                width: 600, // Constrain width on desktop
                child: Text(
                  widget.movie.overview.toString(),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 15,
                    height: 1.5,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            const SizedBox(height: 24),
            _buildActionButtons(),
          ],
        ),
      ),
    );
  }

  String? _extractReleaseYear(dynamic releaseDate) {
    if (releaseDate == null) return null;
    if (releaseDate is DateTime) return releaseDate.year.toString();
    final str = releaseDate.toString().trim();
    if (str.length >= 4) return str.substring(0, 4);
    return str.isEmpty ? null : str;
  }

  Widget _buildMetadataRow() {
    final releaseYear = _extractReleaseYear(widget.movie.releaseDate);
    return Row(
      children: [
        // AI Match
        Text(
          '$_aiMatch% Match',
          style: const TextStyle(
            color: successGreen,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        const SizedBox(width: 16),
        // Year
        if (releaseYear != null) ...[
          Text(
            releaseYear,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 16),
        ],
        // Rating Badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(4),
          ),
          child: const Text(
            'TV-MA',
            style: TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 16),
        // Quality Badges
        _buildQualityBadge('4K'),
        const SizedBox(width: 8),
        _buildQualityBadge('HDR'),
      ],
    );
  }

  Widget _buildQualityBadge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    final playButton = InkWell(
      onTap: widget.onPlayPressed,
      borderRadius: BorderRadius.circular(30),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [primaryPurple, primaryPurpleLight],
          ),
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: primaryPurple.withValues(alpha: 0.4),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: const Row(
          children: [
            Icon(Icons.play_arrow_rounded, color: Colors.white, size: 28),
            SizedBox(width: 8),
            Text(
              'Play Now',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
    final infoButton = InkWell(
      onTap: widget.onInfoPressed,
      borderRadius: BorderRadius.circular(30),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
        ),
        child: const Row(
          children: [
            Icon(Icons.info_outline_rounded, color: Colors.white, size: 28),
            SizedBox(width: 8),
            Text(
              'More Info',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 420) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [playButton, const SizedBox(height: 12), infoButton],
          );
        }
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [playButton, infoButton],
        );
      },
    );
  }
}

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/router/app_router.dart';
import '../../../../domain/entities/movie_entity.dart';
import '../../../providers/movie_providers.dart';

/// Cinematic VMF launch screen matching the native Android splash (#08080F).
///
/// Renders a single, centered VMF vector emblem + ambient purple glow using
/// Flutter's built-in animation framework, respects reduced-motion accessibility
/// settings, pre-warms initial catalog discovery non-blockingly, and navigates
/// cleanly to [AppRoutes.home] without blocking on slow network requests.
class VmfSplashScreen extends ConsumerStatefulWidget {
  const VmfSplashScreen({super.key});

  @override
  ConsumerState<VmfSplashScreen> createState() => _VmfSplashScreenState();
}

class _VmfSplashScreenState extends ConsumerState<VmfSplashScreen>
    with SingleTickerProviderStateMixin {
  static const Color _bgColor = Color(0xFF08080F);
  static const Color _primaryAccent = Color(0xFF7C3AED);
  static const Color _secondaryAccent = Color(0xFFA855F7);

  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _glowAnimation;

  Timer? _navTimer;
  Timer? _safetyTimer;
  bool _hasStarted = false;
  bool _didNavigate = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.72, curve: Curves.easeOut),
    );

    _scaleAnimation = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.82, curve: Curves.easeOutCubic),
      ),
    );

    _glowAnimation = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.25, 1.0, curve: Curves.easeInOut),
    );

    // Pre-warm initial trending row in background without blocking navigation.
    _prewarmCatalog();

    // Hard upper-bound safeguard so splash never hangs indefinitely.
    _safetyTimer = Timer(const Duration(milliseconds: 1600), _navigateHome);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted) return;
    _hasStarted = true;

    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _controller.value = 1.0;
      _navTimer = Timer(const Duration(milliseconds: 250), _navigateHome);
      return;
    }

    _controller.forward().whenComplete(() {
      if (!mounted) return;
      _navTimer = Timer(const Duration(milliseconds: 120), _navigateHome);
    });
  }

  void _prewarmCatalog() {
    try {
      const req = HomeRowRequest(categoryId: 'trending');
      ref
          .read(homeCategoryRowProvider(req).future)
          .catchError((_) => const <MovieEntity>[]);
    } catch (_) {
      // Non-fatal: HomeScreen handles async loading, empty states, and retries.
    }
  }

  void _navigateHome() {
    if (_didNavigate || !mounted) return;
    _didNavigate = true;
    context.go(AppRoutes.home);
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _safetyTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double shortest = math.min(
              constraints.maxWidth,
              constraints.maxHeight,
            );
            final double emblemSize = (shortest * 0.28).clamp(96.0, 148.0);
            final double glowSize = (emblemSize * 2.5).clamp(220.0, 380.0);

            return Center(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  return Opacity(
                    opacity: _fadeAnimation.value.clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: _scaleAnimation.value,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: emblemSize,
                              height: emblemSize,
                              child: Stack(
                                clipBehavior: Clip.none,
                                alignment: Alignment.center,
                                children: [
                                  // Subtle ambient purple backdrop glow without pushing layout bounds
                                  OverflowBox(
                                    maxWidth: glowSize,
                                    maxHeight: glowSize,
                                    child: Opacity(
                                      opacity: (0.45 * _glowAnimation.value)
                                          .clamp(0.0, 1.0),
                                      child: Container(
                                        width: glowSize,
                                        height: glowSize,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: RadialGradient(
                                            colors: [
                                              _primaryAccent.withValues(
                                                alpha: 0.42,
                                              ),
                                              _secondaryAccent.withValues(
                                                alpha: 0.14,
                                              ),
                                              _bgColor.withValues(alpha: 0.0),
                                            ],
                                            stops: const [0.0, 0.48, 1.0],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Single centered vector VMF emblem
                                  SizedBox.expand(
                                    child: CustomPaint(
                                      painter: _VmfLogoPainter(
                                        primaryAccent: _primaryAccent,
                                        secondaryAccent: _secondaryAccent,
                                        glowProgress: _glowAnimation.value,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              'CINEMA • SERIES • LIVE',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 3.2,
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
        ),
      ),
    );
  }
}

class _VmfLogoPainter extends CustomPainter {
  final Color primaryAccent;
  final Color secondaryAccent;
  final double glowProgress;

  const _VmfLogoPainter({
    required this.primaryAccent,
    required this.secondaryAccent,
    required this.glowProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double scale = size.width / 108.0;
    canvas.save();
    canvas.scale(scale, scale);

    final Offset center = const Offset(54, 54);

    // Subtle outer halo matching splash_logo.xml
    final Paint haloPaint = Paint()
      ..color = primaryAccent.withValues(alpha: 0.14 * glowProgress)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 40, haloPaint);

    // Core obsidian disc
    final Paint corePaint = Paint()
      ..color = const Color(0xFF0F0D1D)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 34, corePaint);

    // Crisp purple ring border
    final Paint ringPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [primaryAccent, secondaryAccent],
      ).createShader(Rect.fromCircle(center: center, radius: 34))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    canvas.drawCircle(center, 34, ringPaint);

    final Paint whitePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final Paint purplePaint = Paint()
      ..color = secondaryAccent
      ..style = PaintingStyle.fill;

    // Geometric "V"
    final Path vPath = Path()
      ..moveTo(31.5, 43.0)
      ..lineTo(35.0, 43.0)
      ..lineTo(37.5, 57.5)
      ..lineTo(40.0, 43.0)
      ..lineTo(43.5, 43.0)
      ..lineTo(39.1, 63.0)
      ..lineTo(35.9, 63.0)
      ..close();
    canvas.drawPath(vPath, whitePaint);

    // Geometric "M"
    final Path mPath = Path()
      ..moveTo(46.5, 63.0)
      ..lineTo(46.5, 43.0)
      ..lineTo(50.1, 43.0)
      ..lineTo(54.0, 52.2)
      ..lineTo(57.9, 43.0)
      ..lineTo(61.5, 43.0)
      ..lineTo(61.5, 63.0)
      ..lineTo(58.3, 63.0)
      ..lineTo(58.3, 49.8)
      ..lineTo(55.4, 56.5)
      ..lineTo(52.6, 56.5)
      ..lineTo(49.7, 49.8)
      ..lineTo(49.7, 63.0)
      ..close();
    canvas.drawPath(mPath, whitePaint);

    // Geometric "F"
    final Path fPath = Path()
      ..moveTo(65.0, 63.0)
      ..lineTo(65.0, 43.0)
      ..lineTo(76.5, 43.0)
      ..lineTo(76.5, 46.4)
      ..lineTo(68.5, 46.4)
      ..lineTo(68.5, 51.3)
      ..lineTo(75.0, 51.3)
      ..lineTo(75.0, 54.6)
      ..lineTo(68.5, 54.6)
      ..lineTo(68.5, 63.0)
      ..close();
    canvas.drawPath(fPath, purplePaint);

    // Subtle bottom accent bar
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(43.0, 68.5, 65.0, 71.0),
        const Radius.circular(1.25),
      ),
      purplePaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _VmfLogoPainter oldDelegate) {
    return oldDelegate.glowProgress != glowProgress ||
        oldDelegate.primaryAccent != primaryAccent ||
        oldDelegate.secondaryAccent != secondaryAccent;
  }
}

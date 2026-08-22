import 'package:flutter/material.dart';
import '../../core/widgets/responsive_builder.dart';
import '../../core/themes/colors.dart';

class MovieSection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final VoidCallback? onSeeAll;

  const MovieSection({
    super.key,
    required this.title,
    required this.children,
    this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    return ResponsiveBuilder(
      mobile: (context, constraints) => _buildSection(context, 220),
      tablet: (context, constraints) => _buildSection(context, 260),
      desktop: (context, constraints) => _buildSection(context, 300), // Slightly taller for desktop to accommodate hover scale
    );
  }

  Widget _buildSection(BuildContext context, double height) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.5,
                  shadows: [
                    Shadow(offset: const Offset(0, 2), blurRadius: 4, color: Colors.black.withValues(alpha: 0.5)),
                  ]
                ),
              ),
              if (onSeeAll != null)
                TextButton(
                  onPressed: onSeeAll, 
                  child: const Text('See All', style: TextStyle(color: primaryPurpleLight, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
        ),
        SizedBox(
          height: height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            itemCount: children.length,
            separatorBuilder: (context, index) => const SizedBox(width: 16),
            itemBuilder: (context, index) => children[index],
          ),
        ),
      ],
    );
  }
}
